package si.goat.mobile.ui.features.inbox

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import si.goat.mobile.core.CoreActionResult
import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.core.InboxBucket
import si.goat.mobile.core.InboxItem

class InboxViewModel(
    private val coreClient: GoatCoreClient,
    private val scope: CoroutineScope,
    private val biometricAuthorizer: InboxBiometricAuthorizer = FailClosedInboxBiometricAuthorizer(),
) {
    private data class LocalInboxState(
        val selectedBucketFilter: InboxBucket? = null,
        val inFlightItemIds: Set<String> = emptySet(),
        val isMarkingAllRead: Boolean = false,
        val draftAnswers: Map<String, String> = emptyMap(),
        val feedbackMessage: String? = null,
    )

    private val local = MutableStateFlow(LocalInboxState())
    private val inFlightLock = Any()

    val uiState: StateFlow<InboxUiState> = combine(
        coreClient.workspace,
        local,
    ) { workspace, localState ->
        val items = workspace.inboxItems
        val sections = buildInboxSections(items, localState.selectedBucketFilter)
        InboxUiState(
            connectionState = workspace.connectionState,
            isLoading = workspace.isLoading,
            selectedBucketFilter = localState.selectedBucketFilter,
            allItems = items,
            sections = sections,
            needsYouCount = items.count { it.bucket == InboxBucket.NEEDS_YOU },
            runningCount = items.count { it.bucket == InboxBucket.RUNNING },
            unreadDoneCount = items.count { it.bucket == InboxBucket.UNREAD_DONE && !it.isRead },
            snoozedCount = items.count { it.bucket == InboxBucket.SNOOZED },
            inFlightItemIds = localState.inFlightItemIds,
            isMarkingAllRead = localState.isMarkingAllRead,
            draftAnswers = localState.draftAnswers,
            feedbackMessage = localState.feedbackMessage,
        )
    }.stateIn(
        scope = scope,
        started = SharingStarted.Eagerly,
        initialValue = InboxUiState(
            connectionState = coreClient.workspace.value.connectionState,
            isLoading = coreClient.workspace.value.isLoading,
            allItems = coreClient.workspace.value.inboxItems,
        ),
    )

    fun selectBucketFilter(bucket: InboxBucket?) {
        local.update { it.copy(selectedBucketFilter = bucket) }
    }

    fun updateDraftAnswer(itemId: String, text: String) {
        local.update { current ->
            current.copy(draftAnswers = current.draftAnswers + (itemId to text))
        }
    }

    /**
     * Resolves an approval decision using full [InboxItem] metadata.
     *
     * Security invariants (Audit-N1 P0-5, mirroring iOS `InboxViewModel.swift:50-82`):
     * - Enforces an atomic `inFlightItemIds` double-tap guard per item.
     * - Protected approvals (`approve == true && item.requiresBiometricProtection()`) require
     *   verified biometric authorization via [biometricAuthorizer] (fail-closed by default).
     * - After biometric verification, refreshes and revalidates live `workspace.inboxItems` so a
     *   concurrent denial, mutation, or removal cannot be overwritten with Approved.
     */
    fun respondApproval(item: InboxItem, approve: Boolean) {
        performItemAction(item.id) {
            if (!item.requiresAction) {
                local.update { it.copy(feedbackMessage = "Inbox item already resolved.") }
                return@performItemAction
            }

            if (approve && item.requiresBiometricProtection()) {
                val authOutcome = biometricAuthorizer.authorizeApproval(
                    reason = "Authenticate to approve: ${item.title}",
                )
                when (authOutcome) {
                    InboxBiometricOutcome.Authorized -> Unit
                    InboxBiometricOutcome.Cancelled -> {
                        local.update { it.copy(feedbackMessage = "Biometric approval cancelled.") }
                        return@performItemAction
                    }
                    is InboxBiometricOutcome.Denied -> {
                        local.update { it.copy(feedbackMessage = authOutcome.detail) }
                        return@performItemAction
                    }
                    is InboxBiometricOutcome.Unavailable -> {
                        local.update { it.copy(feedbackMessage = authOutcome.detail) }
                        return@performItemAction
                    }
                }

                // Revalidate against live workspace snapshot after biometric prompt so a
                // concurrent denial, edit, or resolution cannot be overwritten with Approved.
                when (val refreshResult = coreClient.refreshWorkspace()) {
                    CoreActionResult.Accepted -> Unit
                    is CoreActionResult.QueuedOffline -> {
                        local.update {
                            it.copy(
                                feedbackMessage = "Unable to verify live decision state before approval: ${refreshResult.message}",
                            )
                        }
                        return@performItemAction
                    }
                    is CoreActionResult.Unavailable -> {
                        local.update {
                            it.copy(
                                feedbackMessage = "Unable to verify live decision state before approval: ${refreshResult.reason}",
                            )
                        }
                        return@performItemAction
                    }
                    is CoreActionResult.Rejected -> {
                        local.update {
                            it.copy(
                                feedbackMessage = "Unable to verify live decision state before approval: ${refreshResult.message}",
                            )
                        }
                        return@performItemAction
                    }
                }

                val latest = coreClient.workspace.value.inboxItems.find { it.id == item.id }
                if (latest == null || latest != item || !latest.requiresAction) {
                    local.update {
                        it.copy(
                            feedbackMessage = "Decision ${item.id} changed or was already resolved before approval completed.",
                        )
                    }
                    return@performItemAction
                }
            }

            handleResult(coreClient.respondToInboxItem(item.id, approve))
        }
    }

    /**
     * Convenience overload that resolves the live [InboxItem] from [coreClient.workspace] and
     * delegates to [respondApproval] so bare-ID callers still enforce full biometric + live
     * revalidation invariants.
     */
    fun respondApproval(itemId: String, approve: Boolean) {
        val snapshotItem = coreClient.workspace.value.inboxItems.find { it.id == itemId }
        if (snapshotItem == null) {
            local.update { it.copy(feedbackMessage = "Inbox item not found.") }
            return
        }
        respondApproval(snapshotItem, approve)
    }

    fun submitAnswer(itemId: String, explicitAnswer: String? = null) {
        val answer = (explicitAnswer ?: local.value.draftAnswers[itemId].orEmpty()).trim()
        if (answer.isEmpty()) {
            local.update { it.copy(feedbackMessage = "Enter or select an answer first.") }
            return
        }
        performItemAction(itemId) {
            val result = coreClient.answerInboxQuestion(itemId, answer)
            if (result is CoreActionResult.Accepted) {
                local.update { current ->
                    current.copy(
                        draftAnswers = current.draftAnswers - itemId,
                        feedbackMessage = null,
                    )
                }
            } else {
                handleResult(result)
            }
        }
    }

    fun snooze(itemId: String, durationLabel: String = "1h") {
        performItemAction(itemId) {
            handleResult(coreClient.snoozeInboxItem(itemId, durationLabel))
        }
    }

    fun unsnooze(itemId: String) {
        performItemAction(itemId) {
            handleResult(coreClient.unsnoozeInboxItem(itemId))
        }
    }

    fun markRead(itemId: String) {
        performItemAction(itemId) {
            handleResult(coreClient.markInboxItemRead(itemId))
        }
    }

    fun markAllRead() {
        val acquired = synchronized(inFlightLock) {
            if (local.value.isMarkingAllRead) {
                false
            } else {
                local.update { it.copy(isMarkingAllRead = true, feedbackMessage = null) }
                true
            }
        }
        if (!acquired) return
        scope.launch {
            try {
                handleResult(coreClient.markAllInboxRead())
            } finally {
                synchronized(inFlightLock) {
                    local.update { it.copy(isMarkingAllRead = false) }
                }
            }
        }
    }

    fun refresh() {
        scope.launch {
            handleResult(coreClient.refreshWorkspace())
        }
    }

    fun dismissFeedback() {
        local.update { it.copy(feedbackMessage = null) }
    }

    private fun performItemAction(itemId: String, operation: suspend () -> Unit) {
        val acquired = synchronized(inFlightLock) {
            if (itemId in local.value.inFlightItemIds) {
                false
            } else {
                local.update { current ->
                    current.copy(
                        inFlightItemIds = current.inFlightItemIds + itemId,
                        feedbackMessage = null,
                    )
                }
                true
            }
        }
        if (!acquired) return

        scope.launch {
            try {
                operation()
            } finally {
                synchronized(inFlightLock) {
                    local.update { current ->
                        current.copy(inFlightItemIds = current.inFlightItemIds - itemId)
                    }
                }
            }
        }
    }

    private fun handleResult(result: CoreActionResult) {
        when (result) {
            CoreActionResult.Accepted -> local.update { it.copy(feedbackMessage = null) }
            is CoreActionResult.QueuedOffline -> local.update { it.copy(feedbackMessage = result.message) }
            is CoreActionResult.Unavailable -> local.update { it.copy(feedbackMessage = result.reason) }
            is CoreActionResult.Rejected -> local.update { it.copy(feedbackMessage = result.message) }
        }
    }
}
