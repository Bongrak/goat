package si.goat.mobile.ui.features.thread

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import si.goat.mobile.core.AttachmentKind
import si.goat.mobile.core.ComposerAttachment
import si.goat.mobile.core.ComposerSelection
import si.goat.mobile.core.ComposerSuggestion
import si.goat.mobile.core.CoreActionResult
import si.goat.mobile.core.CoreConnectionState
import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.core.InlineApprovalPayload
import si.goat.mobile.core.InlineDecisionState
import si.goat.mobile.core.ThreadDetailSnapshot
import java.util.concurrent.ConcurrentHashMap

class ThreadViewModel(
    private val threadId: String,
    private val coreClient: GoatCoreClient,
    private val scope: CoroutineScope,
    draftStore: ThreadDraftStore? = null,
    private val biometricGate: ThreadApprovalBiometricGate = FailClosedThreadApprovalBiometricGate(),
    private val biometricPolicy: (InlineApprovalPayload) -> Boolean = ::approvalRequiresBiometric,
) {
    private val store: ThreadDraftStore = draftStore ?: ThreadDraftStore()
    private val bridgeOwner = Any()
    private val actionLiveFlows = ConcurrentHashMap<String, MutableStateFlow<ThreadActionLiveState>>()

    /**
     * Last successfully observed snapshot for [threadId]. Retained across transient disconnects
     * so loaded feed items are never wiped when an inline action fails or the host drops briefly.
     */
    private val cachedSnapshot = MutableStateFlow<ThreadDetailSnapshot?>(null)

    private data class EphemeralChromeState(
        val showModelPickerSheet: Boolean = false,
        val showAttachPickerSheet: Boolean = false,
        val feedbackMessage: String? = null,
        val isRetryingLoad: Boolean = false,
        val loadErrorMessage: String? = null,
    )

    private val chrome = MutableStateFlow(EphemeralChromeState())

    val streamingDelta: StateFlow<String> = coreClient.observeStreamingDelta(threadId)

    val uiState: StateFlow<ThreadUiState> = combine(
        coreClient.observeThread(threadId),
        coreClient.workspace,
        store.observe(threadId),
        chrome,
    ) { liveSnapshot, workspaceSnapshot, draft, chromeState ->
        if (liveSnapshot != null) {
            cachedSnapshot.value = liveSnapshot
        }
        val effectiveSnapshot = liveSnapshot ?: cachedSnapshot.value
        val trigger = detectActiveComposerTrigger(draft.draftText)
        val suggestions = filterComposerSuggestions(
            suggestions = effectiveSnapshot?.suggestions.orEmpty(),
            activeTrigger = trigger,
        )
        val feedLoadState = resolveFeedLoadState(
            effectiveSnapshot = effectiveSnapshot,
            connectionState = workspaceSnapshot.connectionState,
            isRetryingLoad = chromeState.isRetryingLoad,
            explicitLoadError = chromeState.loadErrorMessage,
        )
        publishActionLiveStates(effectiveSnapshot, draft)

        ThreadUiState(
            threadId = threadId,
            title = effectiveSnapshot?.title ?: "Thread",
            environmentName = effectiveSnapshot?.environmentName.orEmpty(),
            modelLabel = effectiveSnapshot?.modelLabel.orEmpty(),
            isStreaming = liveSnapshot?.isStreaming ?: false,
            isOffline = liveSnapshot?.isOffline ?: (effectiveSnapshot != null),
            isSending = draft.isSending,
            items = effectiveSnapshot?.items.orEmpty(),
            unreadBelowCount = effectiveSnapshot?.unreadBelowCount ?: 0,
            outbox = effectiveSnapshot?.outbox.orEmpty(),
            draftText = draft.draftText,
            attachments = draft.attachments,
            composerSelection = effectiveSnapshot?.composerSelection ?: ComposerSelection(),
            availableModels = effectiveSnapshot?.availableModels.orEmpty(),
            activeTrigger = trigger,
            autocompleteSuggestions = suggestions,
            expandedToolCallIds = draft.expandedToolCallIds,
            draftAskAnswers = draft.draftAskAnswers,
            showModelPickerSheet = chromeState.showModelPickerSheet,
            showAttachPickerSheet = chromeState.showAttachPickerSheet,
            feedbackMessage = chromeState.feedbackMessage,
            hasSnapshot = effectiveSnapshot != null,
            inFlightActionIds = draft.inFlightActionIds,
            actionErrors = draft.actionErrors,
            feedLoadState = feedLoadState,
        )
    }.stateIn(
        scope = scope,
        started = SharingStarted.Eagerly,
        initialValue = run {
            val initialDraft = store.get(threadId)
            val initialLoadState = resolveFeedLoadState(
                effectiveSnapshot = null,
                connectionState = coreClient.workspace.value.connectionState,
                isRetryingLoad = false,
                explicitLoadError = null,
            )
            ThreadUiState(
                threadId = threadId,
                isSending = initialDraft.isSending,
                draftText = initialDraft.draftText,
                attachments = initialDraft.attachments,
                expandedToolCallIds = initialDraft.expandedToolCallIds,
                draftAskAnswers = initialDraft.draftAskAnswers,
                inFlightActionIds = initialDraft.inFlightActionIds,
                actionErrors = initialDraft.actionErrors,
                feedLoadState = initialLoadState,
            )
        },
    )

    init {
        scope.coroutineContext[Job]?.invokeOnCompletion {
            ThreadActionBridge.unregisterAll(bridgeOwner)
            actionLiveFlows.clear()
        }
    }

    /** Explicitly clears the retained snapshot (for confirmed thread deletion or host switch). */
    fun invalidateCachedSnapshot() {
        cachedSnapshot.value = null
    }

    fun updateDraftText(value: String) {
        chrome.update { it.copy(feedbackMessage = null) }
        store.mutate(threadId) { current ->
            current.copy(
                draftText = value,
                draftRevision = current.draftRevision + 1L,
            )
        }
    }

    fun applySuggestion(suggestion: ComposerSuggestion) {
        chrome.update { it.copy(feedbackMessage = null) }
        store.mutate(threadId) { current ->
            val trigger = detectActiveComposerTrigger(current.draftText)
            val nextDraft = if (trigger != null) {
                current.draftText.substring(0, trigger.startIndex) + suggestion.insertText
            } else {
                current.draftText + suggestion.insertText
            }
            current.copy(
                draftText = nextDraft,
                draftRevision = current.draftRevision + 1L,
            )
        }
    }

    fun openModelPicker() {
        if (!uiState.value.hasSnapshot || uiState.value.availableModels.isEmpty()) return
        chrome.update { it.copy(showModelPickerSheet = true) }
    }

    fun dismissModelPicker() {
        chrome.update { it.copy(showModelPickerSheet = false) }
    }

    fun openAttachPicker() {
        if (!uiState.value.hasSnapshot) return
        chrome.update { it.copy(showAttachPickerSheet = true) }
    }

    fun dismissAttachPicker() {
        chrome.update { it.copy(showAttachPickerSheet = false) }
    }

    fun addAttachment(name: String, kind: AttachmentKind, sizeLabel: String) {
        if (!uiState.value.hasSnapshot) return
        chrome.update { it.copy(showAttachPickerSheet = false) }
        store.mutate(threadId) { current ->
            val seq = current.nextAttachmentSeq
            current.copy(
                attachments = current.attachments + ComposerAttachment(
                    id = "att-$seq",
                    name = name,
                    kind = kind,
                    sizeLabel = sizeLabel,
                ),
                nextAttachmentSeq = seq + 1,
                draftRevision = current.draftRevision + 1L,
            )
        }
    }

    fun removeAttachment(attachmentId: String) {
        store.mutate(threadId) { current ->
            current.copy(
                attachments = current.attachments.filterNot { it.id == attachmentId },
                draftRevision = current.draftRevision + 1L,
            )
        }
    }

    fun updateComposerSelection(selection: ComposerSelection) {
        launchGuarded("Could not update model selection.") {
            val result = coreClient.updateComposerSelection(threadId, selection)
            chrome.update { it.copy(showModelPickerSheet = false) }
            handleActionResult(result)
        }
    }

    fun toggleToolCallExpanded(itemId: String) {
        store.mutate(threadId) { current ->
            val next = if (itemId in current.expandedToolCallIds) {
                current.expandedToolCallIds - itemId
            } else {
                current.expandedToolCallIds + itemId
            }
            current.copy(expandedToolCallIds = next)
        }
    }

    fun updateAskDraft(askId: String, text: String) {
        store.mutate(threadId) { current ->
            val nextRevision = (current.draftAskRevisions[askId] ?: 0L) + 1L
            current.copy(
                draftAskAnswers = current.draftAskAnswers + (askId to text),
                draftAskRevisions = current.draftAskRevisions + (askId to nextRevision),
                actionErrors = current.actionErrors - askId,
            )
        }
    }

    /**
     * Submits an inline approval decision with:
     * - Atomic [ThreadUiState.inFlightActionIds] double-submit protection (leak-safe on cancel).
     * - Strict fail-closed biometric gate for affirmative decisions: requires a live, pending
     *   approval snapshot before and after biometric authorization (never fails open).
     * - Fail-closed error preservation (retains loaded feed items across transient failures).
     */
    fun respondToApproval(approvalId: String, approve: Boolean) {
        if (!scope.isActive) return
        if (!store.tryReserveAction(threadId, approvalId)) return
        store.mutate(threadId) { current ->
            current.copy(lastApprovalDecisions = current.lastApprovalDecisions + (approvalId to approve))
        }
        chrome.update { it.copy(feedbackMessage = null) }

        val job = scope.launch {
            var actionError: String? = null
            try {
                if (approve) {
                    val currentApproval = findLivePendingApproval(approvalId)
                    if (currentApproval == null) {
                        actionError = "Approval metadata is missing or no longer pending."
                        chrome.update { it.copy(feedbackMessage = actionError) }
                        return@launch
                    }

                    if (biometricPolicy(currentApproval)) {
                        val outcome = try {
                            biometricGate.authorize(currentApproval)
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (error: Throwable) {
                            val category = error::class.simpleName ?: "BiometricError"
                            ApprovalBiometricOutcome.Unavailable("Could not verify biometrics ($category).")
                        }
                        when (outcome) {
                            ApprovalBiometricOutcome.Authorized -> {
                                // Revalidate after biometric prompt returns so a stale/resolved
                                // approval can never be submitted late.
                                if (findLivePendingApproval(approvalId) == null) {
                                    actionError = "Approval is no longer pending."
                                    chrome.update { it.copy(feedbackMessage = actionError) }
                                    return@launch
                                }
                            }
                            ApprovalBiometricOutcome.Cancelled -> {
                                actionError = "Biometric verification cancelled; approval unchanged."
                                chrome.update { it.copy(feedbackMessage = actionError) }
                                return@launch
                            }
                            is ApprovalBiometricOutcome.Denied -> {
                                actionError = "Biometric verification denied: ${outcome.reason}"
                                chrome.update { it.copy(feedbackMessage = actionError) }
                                return@launch
                            }
                            is ApprovalBiometricOutcome.Unavailable -> {
                                actionError = outcome.reason
                                chrome.update { it.copy(feedbackMessage = actionError) }
                                return@launch
                            }
                        }
                    }
                }

                when (val result = coreClient.respondToInlineApproval(threadId, approvalId, approve)) {
                    CoreActionResult.Accepted -> {
                        store.mutate(threadId) { current ->
                            current.copy(lastApprovalDecisions = current.lastApprovalDecisions - approvalId)
                        }
                        chrome.update { it.copy(feedbackMessage = null) }
                    }
                    is CoreActionResult.QueuedOffline -> {
                        store.mutate(threadId) { current ->
                            current.copy(lastApprovalDecisions = current.lastApprovalDecisions - approvalId)
                        }
                        chrome.update { it.copy(feedbackMessage = result.message) }
                    }
                    is CoreActionResult.Unavailable -> {
                        actionError = result.reason
                        chrome.update { it.copy(feedbackMessage = result.reason) }
                    }
                    is CoreActionResult.Rejected -> {
                        actionError = result.message
                        chrome.update { it.copy(feedbackMessage = result.message) }
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val category = error::class.simpleName ?: "ActionError"
                actionError = "Could not submit approval decision ($category)."
                chrome.update { it.copy(feedbackMessage = actionError) }
            } finally {
                store.finishAction(
                    threadId = threadId,
                    actionId = approvalId,
                    errorMessage = actionError,
                )
            }
        }
        job.invokeOnCompletion { cause ->
            if (cause != null) {
                store.releaseInFlightAction(threadId, approvalId)
            }
        }
    }

    /**
     * Submits an inline ask response with atomic [ThreadUiState.inFlightActionIds] double-submit
     * protection and draft-revision tracking: only clears the exact submitted draft revision on
     * acceptance, preserving any newer text typed while the request was in flight.
     */
    fun submitAskAnswer(askId: String, explicitAnswer: String? = null) {
        if (!scope.isActive) return
        val trimmedCandidate = (explicitAnswer ?: store.get(threadId).draftAskAnswers[askId].orEmpty()).trim()
        if (trimmedCandidate.isEmpty()) {
            val message = "Select or type an answer first."
            store.setActionError(threadId, askId, message)
            chrome.update { it.copy(feedbackMessage = message) }
            return
        }
        val reservation = store.tryReserveAskSubmission(threadId, askId, explicitAnswer) ?: return
        chrome.update { it.copy(feedbackMessage = null) }

        val job = scope.launch {
            var accepted = false
            var actionError: String? = null
            try {
                when (val result = coreClient.answerInlineAsk(threadId, askId, reservation.answer)) {
                    CoreActionResult.Accepted -> {
                        accepted = true
                        chrome.update { it.copy(feedbackMessage = null) }
                    }
                    is CoreActionResult.QueuedOffline -> {
                        accepted = true
                        chrome.update { it.copy(feedbackMessage = result.message) }
                    }
                    is CoreActionResult.Unavailable -> {
                        actionError = result.reason
                        chrome.update { it.copy(feedbackMessage = result.reason) }
                    }
                    is CoreActionResult.Rejected -> {
                        actionError = result.message
                        chrome.update { it.copy(feedbackMessage = result.message) }
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val category = error::class.simpleName ?: "ActionError"
                actionError = "Could not submit answer ($category)."
                chrome.update { it.copy(feedbackMessage = actionError) }
            } finally {
                store.finishAskSubmission(
                    threadId = threadId,
                    askId = askId,
                    reservation = reservation,
                    accepted = accepted,
                    errorMessage = actionError,
                )
            }
        }
        job.invokeOnCompletion { cause ->
            if (cause != null) {
                store.releaseInFlightAction(threadId, askId)
            }
        }
    }

    /**
     * Retries loading/syncing the thread snapshot without clearing any already-rendered feed items.
     * If refresh succeeds yet the snapshot remains unavailable, transitions explicitly to Error.
     */
    fun retryLoad() {
        if (!scope.isActive) return
        if (!store.tryReserveAction(threadId, RETRY_LOAD_ACTION_ID)) return
        chrome.update { it.copy(isRetryingLoad = true, loadErrorMessage = null, feedbackMessage = null) }

        val job = scope.launch {
            var loadError: String? = null
            try {
                when (val result = coreClient.refreshWorkspace()) {
                    CoreActionResult.Accepted -> {
                        val live = coreClient.observeThread(threadId).value
                        loadError = if (live == null && cachedSnapshot.value == null) {
                            "Thread snapshot is unavailable."
                        } else {
                            null
                        }
                    }
                    is CoreActionResult.QueuedOffline -> {
                        loadError = result.message
                    }
                    is CoreActionResult.Unavailable -> {
                        loadError = result.reason
                    }
                    is CoreActionResult.Rejected -> {
                        loadError = result.message
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val category = error::class.simpleName ?: "LoadError"
                loadError = "Could not load thread ($category)."
            } finally {
                chrome.update {
                    it.copy(
                        isRetryingLoad = false,
                        loadErrorMessage = loadError,
                        feedbackMessage = loadError ?: it.feedbackMessage,
                    )
                }
                store.finishAction(threadId, RETRY_LOAD_ACTION_ID)
            }
        }
        job.invokeOnCompletion { cause ->
            if (cause != null) {
                chrome.update { it.copy(isRetryingLoad = false) }
                store.releaseInFlightAction(threadId, RETRY_LOAD_ACTION_ID)
            }
        }
    }

    fun retryApproval(approvalId: String) {
        val lastDecision = store.get(threadId).lastApprovalDecisions[approvalId] ?: return
        respondToApproval(approvalId, approve = lastDecision)
    }

    fun retryAskAnswer(askId: String) {
        val lastAnswer = store.get(threadId).lastAskSubmissions[askId]
        submitAskAnswer(askId, explicitAnswer = lastAnswer)
    }

    fun clearActionError(actionId: String) {
        store.setActionError(threadId, actionId, null)
    }

    /**
     * Atomically reserves one shared per-thread send slot in [ThreadDraftStore] tagged with the
     * current `draftRevision`. Survives A -> B -> A switches, clears ONLY the exact submitted
     * revision, catches recoverable send exceptions without crashing the main thread, and always
     * releases the reservation in `finally`.
     */
    fun sendMessage() {
        if (!scope.isActive) return
        val reservation = store.tryReserveSend(threadId) ?: return
        val selection = uiState.value.composerSelection
        chrome.update { it.copy(feedbackMessage = null) }

        val job = scope.launch {
            var shouldClearDraft = false
            try {
                when (
                    val result = coreClient.sendMessageWithOptions(
                        threadId = threadId,
                        text = reservation.draftText,
                        selection = selection,
                        attachments = reservation.attachments,
                    )
                ) {
                    CoreActionResult.Accepted -> {
                        shouldClearDraft = true
                        chrome.update { it.copy(feedbackMessage = null) }
                    }
                    is CoreActionResult.QueuedOffline -> {
                        shouldClearDraft = true
                        chrome.update { it.copy(feedbackMessage = result.message) }
                    }
                    is CoreActionResult.Unavailable -> {
                        chrome.update { it.copy(feedbackMessage = result.reason) }
                    }
                    is CoreActionResult.Rejected -> {
                        chrome.update { it.copy(feedbackMessage = result.message) }
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val category = error::class.simpleName ?: "SendError"
                chrome.update {
                    it.copy(feedbackMessage = "Could not send message ($category). Draft preserved.")
                }
            } finally {
                store.finishSend(
                    threadId = threadId,
                    reservation = reservation,
                    clearDraftIfUnchanged = shouldClearDraft,
                )
            }
        }
        job.invokeOnCompletion { cause ->
            if (cause != null) {
                store.finishSend(
                    threadId = threadId,
                    reservation = reservation,
                    clearDraftIfUnchanged = false,
                )
            }
        }
    }

    fun stopRun() {
        launchGuarded("Could not stop active run.") {
            handleActionResult(coreClient.stopThreadRun(threadId))
        }
    }

    fun retryOutbox(outboxId: String) {
        if (!scope.isActive) return
        if (!store.tryReserveAction(threadId, outboxId)) return
        val job = scope.launch {
            var actionError: String? = null
            try {
                val result = coreClient.retryOutboxItem(threadId, outboxId)
                actionError = when (result) {
                    CoreActionResult.Accepted, is CoreActionResult.QueuedOffline -> null
                    is CoreActionResult.Unavailable -> result.reason
                    is CoreActionResult.Rejected -> result.message
                }
                handleActionResult(result)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val category = error::class.simpleName ?: "ActionError"
                actionError = "Could not retry queued message ($category)"
                chrome.update { it.copy(feedbackMessage = actionError) }
            } finally {
                store.finishAction(threadId, outboxId, actionError)
            }
        }
        job.invokeOnCompletion { cause ->
            if (cause != null) {
                store.releaseInFlightAction(threadId, outboxId)
            }
        }
    }

    fun cancelOutbox(outboxId: String) {
        if (!scope.isActive) return
        if (!store.tryReserveAction(threadId, outboxId)) return
        val job = scope.launch {
            try {
                handleActionResult(coreClient.cancelOutboxItem(threadId, outboxId))
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val category = error::class.simpleName ?: "ActionError"
                chrome.update { it.copy(feedbackMessage = "Could not cancel queued message ($category)") }
            } finally {
                store.finishAction(threadId, outboxId)
            }
        }
        job.invokeOnCompletion { cause ->
            if (cause != null) {
                store.releaseInFlightAction(threadId, outboxId)
            }
        }
    }

    fun markScrolledToBottom() {
        if (uiState.value.unreadBelowCount > 0) {
            launchGuarded("Could not clear unread count.") {
                coreClient.clearThreadUnreadBelow(threadId)
            }
        }
    }

    fun dismissFeedback() {
        chrome.update { it.copy(feedbackMessage = null) }
    }

    private fun findLivePendingApproval(approvalId: String): InlineApprovalPayload? {
        val liveSnapshot = coreClient.observeThread(threadId).value ?: return null
        val approval = liveSnapshot.items.firstOrNull { it.approval?.approvalId == approvalId }?.approval
            ?: return null
        return approval.takeIf { it.decisionState == InlineDecisionState.PENDING }
    }

    private fun publishActionLiveStates(
        snapshot: ThreadDetailSnapshot?,
        draft: ThreadDraftEntry,
    ) {
        val approvalIds = snapshot?.items?.mapNotNull { it.approval?.approvalId }.orEmpty()
        val askIds = snapshot?.items?.mapNotNull { it.ask?.askId }.orEmpty()

        approvalIds.forEach { approvalId ->
            val flow = actionLiveFlows.computeIfAbsent(approvalId) {
                MutableStateFlow(ThreadActionLiveState())
            }
            val retryCallback: (() -> Unit)? = if (approvalId in draft.lastApprovalDecisions) {
                { retryApproval(approvalId) }
            } else {
                null
            }
            flow.value = ThreadActionLiveState(
                isSubmitting = approvalId in draft.inFlightActionIds,
                errorMessage = draft.actionErrors[approvalId],
                onRetry = retryCallback,
            )
            ThreadActionBridge.register(approvalId, bridgeOwner, flow)
        }

        askIds.forEach { askId ->
            val flow = actionLiveFlows.computeIfAbsent(askId) {
                MutableStateFlow(ThreadActionLiveState())
            }
            val retryCallback: (() -> Unit)? = if (askId in draft.lastAskSubmissions || draft.draftAskAnswers[askId]?.isNotBlank() == true) {
                { retryAskAnswer(askId) }
            } else {
                null
            }
            flow.value = ThreadActionLiveState(
                isSubmitting = askId in draft.inFlightActionIds,
                errorMessage = draft.actionErrors[askId],
                onRetry = retryCallback,
            )
            ThreadActionBridge.register(askId, bridgeOwner, flow)
        }
    }

    private fun resolveFeedLoadState(
        effectiveSnapshot: ThreadDetailSnapshot?,
        connectionState: CoreConnectionState,
        isRetryingLoad: Boolean,
        explicitLoadError: String?,
    ): ThreadFeedLoadState = when {
        effectiveSnapshot != null -> ThreadFeedLoadState.Ready
        isRetryingLoad -> ThreadFeedLoadState.Loading
        explicitLoadError != null -> ThreadFeedLoadState.Error(explicitLoadError)
        else -> when (connectionState) {
            is CoreConnectionState.Connecting,
            is CoreConnectionState.Reconnecting,
            is CoreConnectionState.Connected,
            -> ThreadFeedLoadState.Loading
            is CoreConnectionState.Unbound -> ThreadFeedLoadState.Error(connectionState.reason)
            CoreConnectionState.Disconnected -> ThreadFeedLoadState.Error(
                "Host disconnected. Retry once the connection is restored.",
            )
            is CoreConnectionState.AuthExpired -> ThreadFeedLoadState.Error(connectionState.message)
            is CoreConnectionState.Error -> ThreadFeedLoadState.Error(connectionState.message)
        }
    }

    private fun launchGuarded(fallbackMessage: String, block: suspend () -> Unit) {
        scope.launch {
            try {
                block()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val category = error::class.simpleName ?: "ActionError"
                chrome.update { it.copy(feedbackMessage = "$fallbackMessage ($category)") }
            }
        }
    }

    private fun handleActionResult(result: CoreActionResult) {
        when (result) {
            CoreActionResult.Accepted -> chrome.update { it.copy(feedbackMessage = null) }
            is CoreActionResult.QueuedOffline -> chrome.update { it.copy(feedbackMessage = result.message) }
            is CoreActionResult.Unavailable -> chrome.update { it.copy(feedbackMessage = result.reason) }
            is CoreActionResult.Rejected -> chrome.update { it.copy(feedbackMessage = result.message) }
        }
    }

    private companion object {
        const val RETRY_LOAD_ACTION_ID = "__thread_retry_load__"
    }
}
