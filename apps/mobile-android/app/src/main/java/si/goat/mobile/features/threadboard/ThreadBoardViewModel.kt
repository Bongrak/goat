package si.goat.mobile.features.threadboard

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class BoardFailedAttempt(val input: BoardPostInput, val clientRequestId: String) {
    val label: String get() = "Try again"
}

data class ThreadBoardUiState(
    val boardId: String,
    val canWrite: Boolean = true,
    val events: List<BoardEvent> = emptyList(),
    val receipts: Map<String, BoardReceiptState> = emptyMap(),
    val memberships: List<BoardMembership> = emptyList(),
    val activeCount: Int = 0,
    val channel: String = BOARD_CHANNEL_ALL,
    val resolvingRoots: Set<String> = emptySet(),
    val draft: String = "",
    val sending: Boolean = false,
    val failedAttempt: BoardFailedAttempt? = null,
    val errorMessage: String? = null,
    val channelRecords: List<BoardChannel> = emptyList(),
) {
    val attention: List<BoardAttentionItem>
        get() = projectBoardAttention(events, receipts)

    val liveAttention: List<BoardAttentionItem>
        get() = attention.filter { !isBoardAttentionItemStale(it, events, memberships) }

    val staleAttention: List<BoardAttentionItem>
        get() = attention.filter { isBoardAttentionItemStale(it, events, memberships) }

    val needsYou: Int
        get() = boardNeedsYouCount(attention, events, memberships)

    val timeline: List<BoardEvent>
        get() = boardEventsForChannel(events, channel)

    val channels: List<String>
        get() = boardChannels(channelRecords)

    val menuSubtitle: String?
        get() = boardMenuSubtitle(needsYou, activeCount)
}

class ThreadBoardViewModel(
    private val client: ThreadBoardClient,
    boardId: String,
    canWrite: Boolean = true,
    newRequestId: () -> String = { java.util.UUID.randomUUID().toString() },
) : ViewModel() {
    private val attempts = BoardPostAttempts(newRequestId)
    private val _uiState = MutableStateFlow(ThreadBoardUiState(boardId = boardId, canWrite = canWrite))
    val uiState: StateFlow<ThreadBoardUiState> = _uiState.asStateFlow()

    fun applySnapshot(
        events: List<BoardEvent>,
        receipts: Map<String, BoardReceiptState>,
        memberships: List<BoardMembership>,
        activeCount: Int,
        channels: List<BoardChannel> = emptyList(),
    ) {
        _uiState.update {
            it.copy(
                events = events,
                receipts = receipts,
                memberships = memberships,
                activeCount = activeCount,
                channelRecords = channels,
            )
        }
    }

    fun applyReceipt(eventId: String, state: BoardReceiptState) {
        _uiState.update { current ->
            val advanced = advanceBoardReceipt(current.receipts[eventId], state)
            if (current.receipts[eventId] == advanced) {
                current
            } else {
                current.copy(receipts = current.receipts + (eventId to advanced))
            }
        }
    }

    fun selectChannel(channel: String) {
        _uiState.update { it.copy(channel = channel) }
    }

    fun updateDraft(text: String) {
        _uiState.update { if (it.draft == text) it else it.copy(draft = text, failedAttempt = null) }
    }

    fun resolve(rootEventId: String) {
        val snapshot = _uiState.value
        if (!snapshot.canWrite) {
            _uiState.update { it.copy(errorMessage = boardResolveErrorMessage("unavailable")) }
            return
        }
        val item = snapshot.attention.firstOrNull { it.rootEventId == rootEventId } ?: return
        if (rootEventId in snapshot.resolvingRoots) return
        _uiState.update { it.copy(resolvingRoots = it.resolvingRoots + rootEventId, errorMessage = null) }
        viewModelScope.launch {
            try {
                for (entry in item.entries) {
                    when (val result = client.ack(snapshot.boardId, entry.eventId, BoardReceiptState.RESOLVED)) {
                        is BoardWriteResult.Ok -> applyReceipt(entry.eventId, BoardReceiptState.RESOLVED)
                        is BoardWriteResult.Refused -> {
                            _uiState.update { it.copy(errorMessage = boardResolveErrorMessage(result.code)) }
                            return@launch
                        }
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                _uiState.update { it.copy(errorMessage = boardResolveErrorMessage("unavailable")) }
            } finally {
                _uiState.update { it.copy(resolvingRoots = it.resolvingRoots - rootEventId) }
            }
        }
    }

    fun clearAllStale() {
        val snapshot = _uiState.value
        if (!snapshot.canWrite) {
            _uiState.update { it.copy(errorMessage = boardResolveErrorMessage("unavailable")) }
            return
        }
        val staleItems = snapshot.staleAttention
        val eventIds = staleItems.flatMap { item ->
            item.entries
                .filter { isBoardAttentionEntryStale(it, snapshot.events, snapshot.memberships) }
                .map { it.eventId }
        }
        if (eventIds.isEmpty()) return
        val roots = staleItems.map { it.rootEventId }.toSet()
        _uiState.update { it.copy(resolvingRoots = it.resolvingRoots + roots, errorMessage = null) }
        viewModelScope.launch {
            try {
                for (eventId in eventIds) {
                    when (val result = client.ack(snapshot.boardId, eventId, BoardReceiptState.RESOLVED)) {
                        is BoardWriteResult.Ok -> applyReceipt(eventId, BoardReceiptState.RESOLVED)
                        is BoardWriteResult.Refused -> {
                            _uiState.update { it.copy(errorMessage = boardResolveErrorMessage(result.code)) }
                            return@launch
                        }
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                _uiState.update { it.copy(errorMessage = boardResolveErrorMessage("unavailable")) }
            } finally {
                _uiState.update { it.copy(resolvingRoots = it.resolvingRoots - roots) }
            }
        }
    }

    fun post(
        kind: BoardPostKind = BoardPostKind.INSTRUCTION,
        to: List<String> = emptyList(),
        urgent: Boolean = false,
        replyTo: String? = null,
    ) {
        val snapshot = _uiState.value
        if (snapshot.sending || !snapshot.canWrite) return
        val text = snapshot.draft.trim()
        if (text.isEmpty()) return
        val channel = when (snapshot.channel) {
            BOARD_CHANNEL_ALL, BOARD_CHANNEL_MAIN -> null
            else -> snapshot.channel
        }
        val input = BoardPostInput(
            kind = kind,
            text = text,
            to = to.toList(),
            replyTo = replyTo,
            urgent = urgent,
            channel = channel,
        )
        val clientRequestId = attempts.idFor(input)
        send(input, clientRequestId)
    }

    fun retry() {
        val state = _uiState.value
        if (state.sending || !state.canWrite) return
        val attempt = state.failedAttempt ?: return
        send(attempt.input, attempt.clientRequestId)
    }

    private fun send(input: BoardPostInput, clientRequestId: String) {
        val snapshot = _uiState.value
        _uiState.update { it.copy(sending = true, failedAttempt = null) }
        viewModelScope.launch {
            try {
                when (client.post(snapshot.boardId, input, clientRequestId)) {
                    is BoardWriteResult.Ok -> {
                        attempts.onAcked(input, clientRequestId)
                        _uiState.update { if (it.draft == snapshot.draft) it.copy(draft = "") else it }
                    }
                    is BoardWriteResult.Refused -> _uiState.update {
                        if (it.draft == snapshot.draft) it.copy(failedAttempt = BoardFailedAttempt(input, clientRequestId)) else it
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                _uiState.update {
                    if (it.draft == snapshot.draft) it.copy(failedAttempt = BoardFailedAttempt(input, clientRequestId)) else it
                }
            } finally {
                _uiState.update { current -> if (current.sending) current.copy(sending = false) else current }
            }
        }
    }
}
