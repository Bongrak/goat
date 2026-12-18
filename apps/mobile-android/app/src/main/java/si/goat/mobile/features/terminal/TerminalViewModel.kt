package si.goat.mobile.features.terminal

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import si.goat.mobile.core.CoreValueResult
import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.core.TerminalSessionItem
import si.goat.mobile.core.TerminalSnapshot

class TerminalViewModel(
    private val threadId: String? = null,
    coreClient: GoatCoreClient,
    private val scope: CoroutineScope? = null,
) : ViewModel() {

    private data class PendingTerminalInput(
        val sessionId: String,
        val payload: String,
        val restoreDraftOnFailure: String? = null,
        val sessionMutationGen: Long,
    )

    @Volatile
    private var activeClient: GoatCoreClient = coreClient

    private val activeScope: CoroutineScope
        get() = scope ?: viewModelScope

    private val _uiState = MutableStateFlow(TerminalUiState())
    val uiState: StateFlow<TerminalUiState> = _uiState.asStateFlow()

    private var loadGeneration = 0L
    private val sessionMutationGens = mutableMapOf<String, Long>()
    private val inputQueue = ArrayDeque<PendingTerminalInput>()
    private val pausedFailedBySession = mutableMapOf<String, MutableList<PendingTerminalInput>>()
    private var inputDrainJob: Job? = null

    internal fun attachClient(client: GoatCoreClient) {
        activeClient = client
    }

    private fun currentSessionGen(sessionId: String): Long = sessionMutationGens[sessionId] ?: 0L

    private fun bumpSessionGen(sessionId: String): Long {
        val next = currentSessionGen(sessionId) + 1L
        sessionMutationGens[sessionId] = next
        return next
    }

    fun load() {
        val gen = ++loadGeneration
        _uiState.update { it.copy(loadState = TerminalLoadState.Loading, bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val res = activeClient.loadTerminalSnapshot(threadId)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(loadState = TerminalLoadState.Failed(res.message)) }
                }
                is CoreValueResult.Success -> {
                    if (gen != loadGeneration) return@launch
                    val clamped = clampedSnapshot(res.value)
                    _uiState.update { current ->
                        val activeId = clamped.activeSessionId ?: clamped.sessions.firstOrNull()?.sessionId
                        val restoredDraft = activeId?.let { current.draftsBySession[it] } ?: current.commandInput
                        current.copy(
                            loadState = TerminalLoadState.Loaded(clamped),
                            commandInput = restoredDraft,
                        )
                    }
                }
            }
        }
    }

    fun selectSession(sessionId: String) {
        val gen = ++loadGeneration
        _uiState.update { current ->
            val prevId = current.activeSession?.sessionId
            val updatedDrafts = if (prevId != null) {
                current.draftsBySession + (prevId to current.commandInput)
            } else {
                current.draftsBySession
            }
            current.copy(
                draftsBySession = updatedDrafts,
                bannerMessage = null,
                bannerIsError = false,
                ctrlModifierActive = false,
            )
        }
        activeScope.launch {
            when (val res = activeClient.selectTerminalSession(sessionId)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(bannerMessage = res.message, bannerIsError = true) }
                }
                is CoreValueResult.Success -> {
                    if (gen != loadGeneration) return@launch
                    val clamped = clampedSnapshot(res.value)
                    _uiState.update { current ->
                        val nextActiveId = clamped.activeSessionId ?: clamped.sessions.firstOrNull()?.sessionId
                        val nextDraft = nextActiveId?.let { current.draftsBySession[it] }.orEmpty()
                        current.copy(
                            loadState = TerminalLoadState.Loaded(clamped),
                            commandInput = nextDraft,
                        )
                    }
                }
            }
        }
    }

    fun createSession(cwd: String? = null, title: String? = null) {
        val gen = ++loadGeneration
        _uiState.update { current ->
            val prevId = current.activeSession?.sessionId
            val updatedDrafts = if (prevId != null) {
                current.draftsBySession + (prevId to current.commandInput)
            } else {
                current.draftsBySession
            }
            current.copy(
                draftsBySession = updatedDrafts,
                bannerMessage = null,
                bannerIsError = false,
            )
        }
        activeScope.launch {
            when (val created = activeClient.createTerminalSession(threadId, cwd, title)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(bannerMessage = created.message, bannerIsError = true) }
                }
                is CoreValueResult.Success -> {
                    when (val snap = activeClient.loadTerminalSnapshot(threadId)) {
                        is CoreValueResult.Failure -> {
                            if (gen != loadGeneration) return@launch
                            _uiState.update { it.copy(bannerMessage = snap.message, bannerIsError = true) }
                        }
                        is CoreValueResult.Success -> {
                            if (gen != loadGeneration) return@launch
                            val clamped = clampedSnapshot(snap.value)
                            _uiState.update { current ->
                                val nextActiveId = clamped.activeSessionId ?: clamped.sessions.firstOrNull()?.sessionId
                                current.copy(
                                    loadState = TerminalLoadState.Loaded(clamped),
                                    commandInput = nextActiveId?.let { current.draftsBySession[it] }.orEmpty(),
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    fun toggleCtrlModifier() {
        _uiState.update { it.copy(ctrlModifierActive = !it.ctrlModifierActive) }
    }

    fun toggleSoftWrap() {
        _uiState.update { it.copy(softWrapEnabled = !it.softWrapEnabled) }
    }

    fun consumeScrollToBottom() {
        _uiState.update { it.copy(pendingScrollToBottomSessionId = null) }
    }

    fun dismissBanner() {
        _uiState.update { it.copy(bannerMessage = null, bannerIsError = false) }
    }

    fun updateCommandInput(text: String) {
        val state = _uiState.value
        val activeId = state.activeSession?.sessionId
        if (state.ctrlModifierActive && state.commandInput.isEmpty() && text.length == 1) {
            val encoded = TerminalControlSequence.encodeCtrl(text[0])
            val session = state.activeSession
            if (encoded != null && session != null && session.status.isInteractive) {
                _uiState.update { current ->
                    current.copy(
                        commandInput = "",
                        draftsBySession = current.draftsBySession + (session.sessionId to ""),
                        ctrlModifierActive = false,
                        pendingScrollToBottomSessionId = session.sessionId,
                    )
                }
                enqueueInput(session.sessionId, encoded)
                return
            }
            _uiState.update { current ->
                current.copy(
                    ctrlModifierActive = false,
                    commandInput = text,
                    draftsBySession = if (activeId != null) current.draftsBySession + (activeId to text) else current.draftsBySession,
                )
            }
            return
        }
        _uiState.update { current ->
            current.copy(
                commandInput = text,
                draftsBySession = if (activeId != null) current.draftsBySession + (activeId to text) else current.draftsBySession,
            )
        }
    }

    fun submitCommand() {
        val state = _uiState.value
        val session = state.activeSession ?: return
        if (!session.status.isInteractive) return

        val raw = state.commandInput
        val trimmed = raw.trim()
        val payload = when {
            state.ctrlModifierActive && trimmed.length == 1 -> {
                TerminalControlSequence.encodeCtrl(trimmed[0]) ?: trimmed
            }
            trimmed.isEmpty() -> "\r"
            else -> trimmed
        }
        val restoreDraft = if (trimmed.isEmpty()) null else raw

        _uiState.update { current ->
            current.copy(
                commandInput = "",
                draftsBySession = current.draftsBySession + (session.sessionId to ""),
                ctrlModifierActive = false,
                bannerMessage = null,
                bannerIsError = false,
                pendingScrollToBottomSessionId = session.sessionId,
            )
        }
        enqueueInput(session.sessionId, payload, restoreDraftOnFailure = restoreDraft)
    }

    fun sendQuickKey(key: TerminalQuickKey) {
        val session = _uiState.value.activeSession ?: return
        if (!session.status.isInteractive) return
        _uiState.update {
            it.copy(
                ctrlModifierActive = false,
                bannerMessage = null,
                bannerIsError = false,
                pendingScrollToBottomSessionId = session.sessionId,
            )
        }
        enqueueInput(session.sessionId, key.sequence)
    }

    /**
     * Re-enqueues all preserved failed/paused inputs for the active session in exact FIFO order.
     */
    fun retryFailedInputs() {
        val session = _uiState.value.activeSession ?: return
        val paused = pausedFailedBySession.remove(session.sessionId) ?: return
        if (paused.isEmpty()) return
        val freshGen = currentSessionGen(session.sessionId)
        for (item in paused) {
            inputQueue.addLast(item.copy(sessionMutationGen = freshGen))
        }
        _uiState.update { current ->
            current.copy(
                failedQueuedInputsBySession = current.failedQueuedInputsBySession - session.sessionId,
                bannerMessage = null,
                bannerIsError = false,
                pendingScrollToBottomSessionId = session.sessionId,
            )
        }
        ensureDrainRunning()
    }

    /**
     * Explicitly discards preserved failed/paused inputs for the active session.
     */
    fun discardFailedInputs() {
        val session = _uiState.value.activeSession ?: return
        pausedFailedBySession.remove(session.sessionId)
        _uiState.update { current ->
            current.copy(
                failedQueuedInputsBySession = current.failedQueuedInputsBySession - session.sessionId,
                bannerMessage = null,
                bannerIsError = false,
            )
        }
    }

    fun copyActiveSessionOutput(): String? {
        val session = _uiState.value.activeSession ?: return null
        val plain = session.outputLines.joinToString("\n") { TerminalAnsiParser.stripAnsi(it.text) }
        _uiState.update {
            it.copy(
                bannerMessage = "Copied ${session.outputLines.size} line(s) from ${session.metadata.title}.",
                bannerIsError = false,
            )
        }
        return plain
    }

    private fun enqueueInput(
        sessionId: String,
        payload: String,
        restoreDraftOnFailure: String? = null,
    ) {
        val item = PendingTerminalInput(
            sessionId = sessionId,
            payload = payload,
            restoreDraftOnFailure = restoreDraftOnFailure,
            sessionMutationGen = currentSessionGen(sessionId),
        )
        // If this session already has paused failed items waiting on retry/discard, preserve strict FIFO order.
        val existingPaused = pausedFailedBySession[sessionId]
        if (existingPaused != null && existingPaused.isNotEmpty()) {
            existingPaused.add(item)
            _uiState.update { current ->
                current.copy(
                    failedQueuedInputsBySession = current.failedQueuedInputsBySession + (sessionId to existingPaused.size),
                    bannerMessage = "Previous send failed (${existingPaused.size} input(s) queued). Retry or discard.",
                    bannerIsError = true,
                )
            }
            return
        }
        inputQueue.addLast(item)
        ensureDrainRunning()
    }

    private fun ensureDrainRunning() {
        if (inputDrainJob?.isActive == true) return
        if (inputQueue.isEmpty()) {
            _uiState.update { it.copy(isSendingInput = false) }
            return
        }
        _uiState.update { it.copy(isSendingInput = true) }
        inputDrainJob = activeScope.launch {
            try {
                while (inputQueue.isNotEmpty()) {
                    val item = inputQueue.removeFirst()
                    val result = try {
                        activeClient.sendTerminalInput(item.sessionId, item.payload)
                    } catch (cancel: CancellationException) {
                        if (!activeScope.isActive) {
                            throw cancel
                        }
                        CoreValueResult.Failure(cancel.message ?: "Terminal input cancelled.")
                    }

                    when (result) {
                        is CoreValueResult.Failure -> {
                            handleSendFailure(item, result.message)
                        }
                        is CoreValueResult.Success -> {
                            if (item.sessionMutationGen == currentSessionGen(item.sessionId)) {
                                replaceSession(result.value)
                            }
                        }
                    }
                }
            } finally {
                inputDrainJob = null
                _uiState.update { it.copy(isSendingInput = false) }
            }
        }
    }

    private fun handleSendFailure(failedItem: PendingTerminalInput, errorMessage: String) {
        val remainingForSession = mutableListOf(failedItem)
        val iter = inputQueue.iterator()
        while (iter.hasNext()) {
            val next = iter.next()
            if (next.sessionId == failedItem.sessionId) {
                remainingForSession.add(next)
                iter.remove()
            }
        }

        val singleDraftFailure = remainingForSession.size == 1 && failedItem.restoreDraftOnFailure != null
        if (singleDraftFailure) {
            val draft = failedItem.restoreDraftOnFailure!!
            _uiState.update { current ->
                val existingDraft = current.draftsBySession[failedItem.sessionId].orEmpty()
                val restoredDraft = existingDraft.ifEmpty { draft }
                val isStillActive = current.activeSession?.sessionId == failedItem.sessionId
                current.copy(
                    draftsBySession = current.draftsBySession + (failedItem.sessionId to restoredDraft),
                    commandInput = if (isStillActive) current.commandInput.ifEmpty { draft } else current.commandInput,
                    bannerMessage = errorMessage,
                    bannerIsError = true,
                )
            }
        } else {
            // Preserve every unsent item for this session in exact FIFO order for explicit retry or discard.
            val bucket = pausedFailedBySession.getOrPut(failedItem.sessionId) { mutableListOf() }
            bucket.addAll(remainingForSession)
            val count = bucket.size
            _uiState.update { current ->
                current.copy(
                    failedQueuedInputsBySession = current.failedQueuedInputsBySession + (failedItem.sessionId to count),
                    bannerMessage = "$errorMessage ($count queued input(s) preserved).",
                    bannerIsError = true,
                )
            }
        }
    }

    fun clearScrollback() {
        val session = _uiState.value.activeSession ?: return
        val sessionId = session.sessionId
        val sessionGen = bumpSessionGen(sessionId)
        _uiState.update { it.copy(bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val res = activeClient.clearTerminalScrollback(sessionId)) {
                is CoreValueResult.Failure -> {
                    if (sessionGen != currentSessionGen(sessionId)) return@launch
                    _uiState.update { it.copy(bannerMessage = res.message, bannerIsError = true) }
                }
                is CoreValueResult.Success -> {
                    if (sessionGen != currentSessionGen(sessionId)) return@launch
                    replaceSession(res.value)
                    _uiState.update {
                        it.copy(
                            bannerMessage = "Cleared scrollback for ${res.value.metadata.title}.",
                            bannerIsError = false,
                        )
                    }
                }
            }
        }
    }

    fun reconnectActiveSession() {
        val state = _uiState.value
        val session = state.activeSession ?: return
        if (state.isReconnecting) return
        val sessionId = session.sessionId
        val sessionGen = bumpSessionGen(sessionId)
        _uiState.update { it.copy(isReconnecting = true, bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val res = activeClient.reconnectTerminalSession(sessionId)) {
                is CoreValueResult.Failure -> _uiState.update {
                    it.copy(isReconnecting = false, bannerMessage = res.message, bannerIsError = true)
                }
                is CoreValueResult.Success -> {
                    if (sessionGen == currentSessionGen(sessionId)) {
                        replaceSession(res.value)
                    }
                    _uiState.update {
                        it.copy(
                            isReconnecting = false,
                            bannerMessage = "Reconnected ${res.value.metadata.title} (gen ${res.value.reconnectGeneration}).",
                            bannerIsError = false,
                        )
                    }
                }
            }
        }
    }

    fun requestKillActiveSession() {
        _uiState.update { it.copy(pendingKillSessionId = it.activeSession?.sessionId) }
    }

    fun cancelKillSession() {
        _uiState.update { it.copy(pendingKillSessionId = null) }
    }

    fun confirmKillSession() {
        val targetId = _uiState.value.pendingKillSessionId ?: return
        val gen = ++loadGeneration
        bumpSessionGen(targetId)
        inputQueue.removeAll { it.sessionId == targetId }
        pausedFailedBySession.remove(targetId)
        _uiState.update { current ->
            current.copy(
                pendingKillSessionId = null,
                draftsBySession = current.draftsBySession - targetId,
                failedQueuedInputsBySession = current.failedQueuedInputsBySession - targetId,
                bannerMessage = null,
                bannerIsError = false,
            )
        }
        activeScope.launch {
            when (val res = activeClient.closeTerminalSession(targetId)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(bannerMessage = res.message, bannerIsError = true) }
                }
                is CoreValueResult.Success -> {
                    if (gen != loadGeneration) return@launch
                    val clamped = clampedSnapshot(res.value)
                    _uiState.update { current ->
                        val nextActiveId = clamped.activeSessionId ?: clamped.sessions.firstOrNull()?.sessionId
                        current.copy(
                            loadState = TerminalLoadState.Loaded(clamped),
                            commandInput = nextActiveId?.let { current.draftsBySession[it] }.orEmpty(),
                            bannerMessage = "Closed terminal session.",
                            bannerIsError = false,
                        )
                    }
                }
            }
        }
    }

    override fun onCleared() {
        inputQueue.clear()
        pausedFailedBySession.clear()
        inputDrainJob?.cancel()
        inputDrainJob = null
        super.onCleared()
    }

    private fun replaceSession(updated: TerminalSessionItem) {
        val clamped = clampedSession(updated)
        _uiState.update { current ->
            val snap = current.snapshot ?: return@update current
            val replaced = snap.sessions.map { if (it.sessionId == clamped.sessionId) clamped else it }
            current.copy(
                loadState = TerminalLoadState.Loaded(
                    TerminalSnapshot(
                        revision = snap.revision + 1L,
                        activeSessionId = snap.activeSessionId ?: clamped.sessionId,
                        resizeDebounceMs = snap.resizeDebounceMs,
                        sessions = replaced,
                    ),
                ),
            )
        }
    }

    private fun clampedSnapshot(snap: TerminalSnapshot): TerminalSnapshot =
        snap.copy(sessions = snap.sessions.map(::clampedSession))

    private fun clampedSession(session: TerminalSessionItem): TerminalSessionItem {
        val cap = maxOf(1, session.metadata.scrollbackLimit)
        if (session.outputLines.size <= cap) return session
        val bounded = session.outputLines.takeLast(cap)
        return session.copy(
            metadata = session.metadata.copy(scrollbackLines = bounded.size),
            outputLines = bounded,
        )
    }

    companion object {
        fun factory(
            threadId: String?,
            coreClient: GoatCoreClient,
        ): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T {
                require(modelClass.isAssignableFrom(TerminalViewModel::class.java)) {
                    "Unsupported ViewModel class: ${modelClass.name}"
                }
                return TerminalViewModel(threadId = threadId, coreClient = coreClient) as T
            }
        }
    }
}
