package si.goat.mobile.features.terminal

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import si.goat.mobile.core.CoreValueResult
import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.core.TerminalSessionItem
import si.goat.mobile.core.TerminalSnapshot

class TerminalViewModel(
    private val threadId: String? = null,
    private val coreClient: GoatCoreClient,
    private val scope: CoroutineScope? = null,
) : ViewModel() {

    private data class PendingTerminalInput(
        val sessionId: String,
        val payload: String,
        val restoreDraftOnFailure: String? = null,
    )

    private val activeScope: CoroutineScope
        get() = scope ?: viewModelScope

    private val _uiState = MutableStateFlow(TerminalUiState())
    val uiState: StateFlow<TerminalUiState> = _uiState.asStateFlow()

    private var loadGeneration = 0L
    private val inputQueue = ArrayDeque<PendingTerminalInput>()
    private var inputDrainJob: Job? = null

    fun load() {
        val gen = ++loadGeneration
        _uiState.update { it.copy(loadState = TerminalLoadState.Loading, bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val res = coreClient.loadTerminalSnapshot(threadId)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(loadState = TerminalLoadState.Failed(res.message)) }
                }
                is CoreValueResult.Success -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(loadState = TerminalLoadState.Loaded(clampedSnapshot(res.value))) }
                }
            }
        }
    }

    fun selectSession(sessionId: String) {
        val gen = ++loadGeneration
        _uiState.update { it.copy(bannerMessage = null, bannerIsError = false, ctrlModifierActive = false) }
        activeScope.launch {
            when (val res = coreClient.selectTerminalSession(sessionId)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(bannerMessage = res.message, bannerIsError = true) }
                }
                is CoreValueResult.Success -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(loadState = TerminalLoadState.Loaded(clampedSnapshot(res.value))) }
                }
            }
        }
    }

    fun createSession(cwd: String? = null, title: String? = null) {
        val gen = ++loadGeneration
        _uiState.update { it.copy(bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val created = coreClient.createTerminalSession(threadId, cwd, title)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(bannerMessage = created.message, bannerIsError = true) }
                }
                is CoreValueResult.Success -> {
                    when (val snap = coreClient.loadTerminalSnapshot(threadId)) {
                        is CoreValueResult.Failure -> {
                            if (gen != loadGeneration) return@launch
                            _uiState.update { it.copy(bannerMessage = snap.message, bannerIsError = true) }
                        }
                        is CoreValueResult.Success -> {
                            if (gen != loadGeneration) return@launch
                            _uiState.update { it.copy(loadState = TerminalLoadState.Loaded(clampedSnapshot(snap.value))) }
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

    fun dismissBanner() {
        _uiState.update { it.copy(bannerMessage = null, bannerIsError = false) }
    }

    fun updateCommandInput(text: String) {
        val state = _uiState.value
        if (state.ctrlModifierActive && state.commandInput.isEmpty() && text.length == 1) {
            val encoded = TerminalControlSequence.encodeCtrl(text[0])
            val session = state.activeSession
            if (encoded != null && session != null && session.status.isInteractive) {
                _uiState.update { it.copy(commandInput = "", ctrlModifierActive = false) }
                enqueueInput(session.sessionId, encoded)
                return
            }
            _uiState.update { it.copy(ctrlModifierActive = false, commandInput = text) }
            return
        }
        _uiState.update { it.copy(commandInput = text) }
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

        _uiState.update {
            it.copy(
                commandInput = "",
                ctrlModifierActive = false,
                bannerMessage = null,
                bannerIsError = false,
                scrollToBottomNonce = it.scrollToBottomNonce + 1L,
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
                scrollToBottomNonce = it.scrollToBottomNonce + 1L,
            )
        }
        enqueueInput(session.sessionId, key.sequence)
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
        inputQueue.addLast(
            PendingTerminalInput(
                sessionId = sessionId,
                payload = payload,
                restoreDraftOnFailure = restoreDraftOnFailure,
            ),
        )
        _uiState.update { it.copy(isSendingInput = true) }
        if (inputDrainJob?.isActive == true) return
        inputDrainJob = activeScope.launch {
            try {
                while (inputQueue.isNotEmpty()) {
                    val item = inputQueue.removeFirst()
                    when (val res = coreClient.sendTerminalInput(item.sessionId, item.payload)) {
                        is CoreValueResult.Failure -> {
                            // Drop remaining queued items for the failed session so errors do not cascade.
                            inputQueue.removeAll { it.sessionId == item.sessionId }
                            _uiState.update { current ->
                                current.copy(
                                    commandInput = if (item.restoreDraftOnFailure != null && current.commandInput.isEmpty()) {
                                        item.restoreDraftOnFailure
                                    } else {
                                        current.commandInput
                                    },
                                    bannerMessage = res.message,
                                    bannerIsError = true,
                                )
                            }
                        }
                        is CoreValueResult.Success -> {
                            replaceSession(res.value)
                        }
                    }
                }
            } finally {
                _uiState.update { it.copy(isSendingInput = inputQueue.isNotEmpty()) }
            }
        }
    }

    fun clearScrollback() {
        val session = _uiState.value.activeSession ?: return
        _uiState.update { it.copy(bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val res = coreClient.clearTerminalScrollback(session.sessionId)) {
                is CoreValueResult.Failure -> _uiState.update { it.copy(bannerMessage = res.message, bannerIsError = true) }
                is CoreValueResult.Success -> {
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
        _uiState.update { it.copy(isReconnecting = true, bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val res = coreClient.reconnectTerminalSession(session.sessionId)) {
                is CoreValueResult.Failure -> _uiState.update {
                    it.copy(isReconnecting = false, bannerMessage = res.message, bannerIsError = true)
                }
                is CoreValueResult.Success -> {
                    replaceSession(res.value)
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
        inputQueue.removeAll { it.sessionId == targetId }
        _uiState.update { it.copy(pendingKillSessionId = null, bannerMessage = null, bannerIsError = false) }
        activeScope.launch {
            when (val res = coreClient.closeTerminalSession(targetId)) {
                is CoreValueResult.Failure -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update { it.copy(bannerMessage = res.message, bannerIsError = true) }
                }
                is CoreValueResult.Success -> {
                    if (gen != loadGeneration) return@launch
                    _uiState.update {
                        it.copy(
                            loadState = TerminalLoadState.Loaded(clampedSnapshot(res.value)),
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
        inputDrainJob?.cancel()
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
