package si.goat.mobile.ui.features.thread

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import si.goat.mobile.core.AttachmentKind
import si.goat.mobile.core.ComposerAttachment
import si.goat.mobile.core.ComposerSelection
import si.goat.mobile.core.ComposerSuggestion
import si.goat.mobile.core.CoreActionResult
import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.core.InlineApprovalPayload

class ThreadViewModel(
    private val threadId: String,
    private val coreClient: GoatCoreClient,
    private val scope: CoroutineScope,
    draftStore: ThreadDraftStore? = null,
    private val biometricGate: ThreadApprovalBiometricGate = FailClosedThreadApprovalBiometricGate(),
    private val biometricPolicy: (InlineApprovalPayload) -> Boolean = ::approvalRequiresBiometric,
) {
    private val store: ThreadDraftStore = draftStore ?: ThreadDraftStore()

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
        store.observe(threadId),
        chrome,
    ) { snapshot, draft, chromeState ->
        val trigger = detectActiveComposerTrigger(draft.draftText)
        val suggestions = filterComposerSuggestions(
            suggestions = snapshot?.suggestions.orEmpty(),
            activeTrigger = trigger,
        )
        val feedLoadState = when {
            snapshot != null -> ThreadFeedLoadState.Ready
            chromeState.isRetryingLoad -> ThreadFeedLoadState.Loading
            chromeState.loadErrorMessage != null -> ThreadFeedLoadState.Error(chromeState.loadErrorMessage)
            else -> ThreadFeedLoadState.Loading
        }
        ThreadUiState(
            threadId = threadId,
            title = snapshot?.title ?: "Thread",
            environmentName = snapshot?.environmentName.orEmpty(),
            modelLabel = snapshot?.modelLabel.orEmpty(),
            isStreaming = snapshot?.isStreaming ?: false,
            isOffline = snapshot?.isOffline ?: false,
            isSending = draft.isSending,
            items = snapshot?.items.orEmpty(),
            unreadBelowCount = snapshot?.unreadBelowCount ?: 0,
            outbox = snapshot?.outbox.orEmpty(),
            draftText = draft.draftText,
            attachments = draft.attachments,
            composerSelection = snapshot?.composerSelection ?: ComposerSelection(),
            availableModels = snapshot?.availableModels.orEmpty(),
            activeTrigger = trigger,
            autocompleteSuggestions = suggestions,
            expandedToolCallIds = draft.expandedToolCallIds,
            draftAskAnswers = draft.draftAskAnswers,
            showModelPickerSheet = chromeState.showModelPickerSheet,
            showAttachPickerSheet = chromeState.showAttachPickerSheet,
            feedbackMessage = chromeState.feedbackMessage,
            hasSnapshot = snapshot != null,
            inFlightActionIds = draft.inFlightActionIds,
            actionErrors = draft.actionErrors,
            feedLoadState = feedLoadState,
        )
    }.stateIn(
        scope = scope,
        started = SharingStarted.Eagerly,
        initialValue = run {
            val initialDraft = store.get(threadId)
            ThreadUiState(
                threadId = threadId,
                isSending = initialDraft.isSending,
                draftText = initialDraft.draftText,
                attachments = initialDraft.attachments,
                expandedToolCallIds = initialDraft.expandedToolCallIds,
                draftAskAnswers = initialDraft.draftAskAnswers,
                inFlightActionIds = initialDraft.inFlightActionIds,
                actionErrors = initialDraft.actionErrors,
                feedLoadState = ThreadFeedLoadState.Loading,
            )
        },
    )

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
            current.copy(
                draftAskAnswers = current.draftAskAnswers + (askId to text),
                actionErrors = current.actionErrors - askId,
            )
        }
    }

    /**
     * Submits an inline approval decision with:
     * - Atomic [ThreadUiState.inFlightActionIds] double-submit protection.
     * - Fail-closed biometric gate for protected approvals when approving (`approve == true`).
     * - Fail-closed error preservation (never clears or resets loaded feed items).
     */
    fun respondToApproval(approvalId: String, approve: Boolean) {
        if (!store.tryReserveAction(threadId, approvalId)) return
        store.mutate(threadId) { current ->
            current.copy(lastApprovalDecisions = current.lastApprovalDecisions + (approvalId to approve))
        }
        val approval = uiState.value.items.firstOrNull { it.approval?.approvalId == approvalId }?.approval
        chrome.update { it.copy(feedbackMessage = null) }

        scope.launch {
            var actionError: String? = null
            try {
                if (approve && approval != null && biometricPolicy(approval)) {
                    val outcome = try {
                        biometricGate.authorize(approval)
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Throwable) {
                        val category = error::class.simpleName ?: "BiometricError"
                        ApprovalBiometricOutcome.Unavailable("Could not verify biometrics ($category).")
                    }
                    when (outcome) {
                        ApprovalBiometricOutcome.Authorized -> Unit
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
    }

    /**
     * Submits an inline ask response with atomic [ThreadUiState.inFlightActionIds] double-submit
     * protection while preserving both the user's draft answer and loaded feed on failure.
     */
    fun submitAskAnswer(askId: String, explicitAnswer: String? = null) {
        val answer = (explicitAnswer ?: store.get(threadId).draftAskAnswers[askId].orEmpty()).trim()
        if (answer.isEmpty()) {
            val message = "Select or type an answer first."
            store.setActionError(threadId, askId, message)
            chrome.update { it.copy(feedbackMessage = message) }
            return
        }
        if (!store.tryReserveAction(threadId, askId)) return
        store.mutate(threadId) { current ->
            current.copy(lastAskSubmissions = current.lastAskSubmissions + (askId to answer))
        }
        chrome.update { it.copy(feedbackMessage = null) }

        scope.launch {
            var actionError: String? = null
            try {
                when (val result = coreClient.answerInlineAsk(threadId, askId, answer)) {
                    CoreActionResult.Accepted -> {
                        store.mutate(threadId) { current ->
                            current.copy(
                                draftAskAnswers = current.draftAskAnswers - askId,
                                lastAskSubmissions = current.lastAskSubmissions - askId,
                            )
                        }
                        chrome.update { it.copy(feedbackMessage = null) }
                    }
                    is CoreActionResult.QueuedOffline -> {
                        store.mutate(threadId) { current ->
                            current.copy(
                                draftAskAnswers = current.draftAskAnswers - askId,
                                lastAskSubmissions = current.lastAskSubmissions - askId,
                            )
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
                actionError = "Could not submit answer ($category)."
                chrome.update { it.copy(feedbackMessage = actionError) }
            } finally {
                store.finishAction(
                    threadId = threadId,
                    actionId = askId,
                    errorMessage = actionError,
                )
            }
        }
    }

    /**
     * Retries loading/syncing the thread snapshot without clearing any already-rendered feed items.
     */
    fun retryLoad() {
        if (!store.tryReserveAction(threadId, RETRY_LOAD_ACTION_ID)) return
        chrome.update { it.copy(isRetryingLoad = true, loadErrorMessage = null, feedbackMessage = null) }

        scope.launch {
            var loadError: String? = null
            try {
                when (val result = coreClient.refreshWorkspace()) {
                    CoreActionResult.Accepted -> {
                        loadError = null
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
        val reservation = store.tryReserveSend(threadId) ?: return
        val selection = uiState.value.composerSelection
        chrome.update { it.copy(feedbackMessage = null) }

        scope.launch {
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
    }

    fun stopRun() {
        launchGuarded("Could not stop active run.") {
            handleActionResult(coreClient.stopThreadRun(threadId))
        }
    }

    fun retryOutbox(outboxId: String) {
        if (!store.tryReserveAction(threadId, outboxId)) return
        scope.launch {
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
    }

    fun cancelOutbox(outboxId: String) {
        if (!store.tryReserveAction(threadId, outboxId)) return
        scope.launch {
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
