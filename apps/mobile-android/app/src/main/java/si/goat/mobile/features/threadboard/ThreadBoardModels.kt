package si.goat.mobile.features.threadboard

enum class BoardEventKind {
    INSTRUCTION,
    ASK,
    ANSWER,
    PROGRESS,
    DONE,
    BLOCKED,
    EMERGENCY,
    DECISION_REF,
    SYSTEM,
    OTHER,
}

sealed interface BoardAuthor {
    data object Person : BoardAuthor
    data class Member(val memberId: String) : BoardAuthor
    data object System : BoardAuthor
}

data class BoardEvent(
    val seq: Long,
    val eventId: String,
    val author: BoardAuthor,
    val kind: BoardEventKind,
    val text: String,
    val urgent: Boolean = false,
    val rootEventId: String = eventId,
    val replyTo: String? = null,
    val channel: String? = null,
    val createdAtMs: Long = 0,
)

enum class BoardReceiptState {
    POSTED,
    QUEUED,
    ACCEPTED,
    READ,
    RESOLVED,
}

enum class BoardAttentionKind {
    EMERGENCY,
    BLOCKED,
    URGENT,
    ASK,
}

/**
 * Person posts never need the person. Emergency, then blocked (even when urgent),
 * then system (never), then any other urgent kind, then ask. Matches board scope.rs.
 */
fun boardAttentionKind(event: BoardEvent): BoardAttentionKind? {
    if (event.author == BoardAuthor.Person) return null
    return when (event.kind) {
        BoardEventKind.EMERGENCY -> BoardAttentionKind.EMERGENCY
        BoardEventKind.BLOCKED -> BoardAttentionKind.BLOCKED
        BoardEventKind.SYSTEM -> null
        else -> if (event.urgent) BoardAttentionKind.URGENT else if (event.kind == BoardEventKind.ASK) {
            BoardAttentionKind.ASK
        } else {
            null
        }
    }
}

fun advanceBoardReceipt(current: BoardReceiptState?, next: BoardReceiptState): BoardReceiptState {
    if (current == null || next.ordinal >= current.ordinal) return next
    return current
}

data class BoardAttentionEntry(
    val eventId: String,
    val seq: Long,
    val kind: BoardAttentionKind,
    val author: BoardAuthor,
    val text: String,
)

data class BoardAttentionItem(
    val rootEventId: String,
    val highest: BoardAttentionKind,
    val firstSeq: Long,
    val latestSeq: Long,
    val entries: List<BoardAttentionEntry>,
)

fun projectBoardAttention(
    events: List<BoardEvent>,
    receipts: Map<String, BoardReceiptState>,
): List<BoardAttentionItem> {
    val answered = HashSet<String>()
    for (event in events) {
        if (event.kind == BoardEventKind.ANSWER) {
            val replyTo = event.replyTo
            if (replyTo != null) answered.add(replyTo)
        }
    }
    val grouped = LinkedHashMap<String, MutableList<BoardAttentionEntry>>()
    for (event in events) {
        if (receipts[event.eventId] == BoardReceiptState.RESOLVED) continue
        if (answered.contains(event.eventId)) continue
        val kind = boardAttentionKind(event) ?: continue
        val bucket = grouped.getOrPut(event.rootEventId) { ArrayList() }
        bucket.add(
            BoardAttentionEntry(
                eventId = event.eventId,
                seq = event.seq,
                kind = kind,
                author = event.author,
                text = event.text,
            ),
        )
    }
    val items = ArrayList<BoardAttentionItem>(grouped.size)
    for ((root, bucket) in grouped) {
        val ordered = bucket.sortedBy { it.seq }
        items.add(
            BoardAttentionItem(
                rootEventId = root,
                highest = ordered.minOf { it.kind },
                firstSeq = ordered.first().seq,
                latestSeq = ordered.last().seq,
                entries = ordered,
            ),
        )
    }
    items.sortWith(compareBy({ it.highest }, { it.firstSeq }, { it.rootEventId }))
    return items
}

data class BoardMembership(
    val memberId: String,
    val active: Boolean,
)

enum class BoardPresence {
    ACTIVE,
    DEPARTED,
    UNKNOWN,
}

fun boardPresence(author: BoardAuthor, memberships: List<BoardMembership>): BoardPresence {
    if (author !is BoardAuthor.Member) return BoardPresence.UNKNOWN
    val rows = memberships.filter { it.memberId == author.memberId }
    if (rows.isEmpty()) return BoardPresence.UNKNOWN
    if (rows.any { it.active }) return BoardPresence.ACTIVE
    return BoardPresence.DEPARTED
}

private fun latestDoneSeq(memberId: String, events: List<BoardEvent>): Long {
    var latest = 0L
    for (event in events) {
        val author = event.author
        if (event.kind == BoardEventKind.DONE && author is BoardAuthor.Member && author.memberId == memberId && event.seq > latest) {
            latest = event.seq
        }
    }
    return latest
}

fun isBoardAttentionEntryStale(
    entry: BoardAttentionEntry,
    events: List<BoardEvent>,
    memberships: List<BoardMembership>,
): Boolean {
    val author = entry.author
    if (entry.kind == BoardAttentionKind.EMERGENCY || author !is BoardAuthor.Member) return false
    val finishedLater = latestDoneSeq(author.memberId, events) > entry.seq
    return finishedLater || boardPresence(author, memberships) == BoardPresence.DEPARTED
}

fun isBoardAttentionItemStale(
    item: BoardAttentionItem,
    events: List<BoardEvent>,
    memberships: List<BoardMembership>,
): Boolean {
    if (item.entries.isEmpty()) return false
    return item.entries.all { isBoardAttentionEntryStale(it, events, memberships) }
}

fun boardNeedsYouCount(
    items: List<BoardAttentionItem>,
    events: List<BoardEvent>,
    memberships: List<BoardMembership>,
): Int {
    var count = 0
    for (item in items) {
        if (!isBoardAttentionItemStale(item, events, memberships)) count += 1
    }
    return count
}

fun boardStaleBadge(
    item: BoardAttentionItem,
    events: List<BoardEvent>,
    memberships: List<BoardMembership>,
): String? {
    if (!isBoardAttentionItemStale(item, events, memberships)) return null
    val newest = item.entries.last()
    return if (boardPresence(newest.author, memberships) == BoardPresence.DEPARTED) {
        "Left the board"
    } else {
        "Finished"
    }
}

fun boardStaleHeader(count: Int): String = "Left or finished · $count"

data class BoardChannel(
    val name: String,
    val createdAtMs: Long,
)

const val BOARD_CHANNEL_ALL = "all"
const val BOARD_CHANNEL_MAIN = "main"

fun boardChannels(channels: List<BoardChannel>): List<String> {
    val others = channels.filter { it.name != BOARD_CHANNEL_MAIN }.sortedBy { it.createdAtMs }
    if (others.isEmpty()) return emptyList()
    return listOf(BOARD_CHANNEL_ALL, BOARD_CHANNEL_MAIN) + others.map { it.name }.distinct()
}

fun boardEventsForChannel(events: List<BoardEvent>, channel: String): List<BoardEvent> {
    val selected = if (channel == BOARD_CHANNEL_ALL) {
        events
    } else {
        events.filter { (it.channel ?: BOARD_CHANNEL_MAIN) == channel }
    }
    return selected.sortedBy { it.seq }
}

enum class BoardPostKind {
    INSTRUCTION,
    ANSWER,
}

data class BoardPostInput(
    val kind: BoardPostKind,
    val text: String,
    val to: List<String> = emptyList(),
    val replyTo: String? = null,
    val urgent: Boolean = false,
    val channel: String? = null,
    val outcomeId: String? = null,
)

sealed interface BoardWriteResult {
    data object Ok : BoardWriteResult
    data class Refused(val code: String, val message: String? = null) : BoardWriteResult
}

private data class BoardPostPayload(
    val kind: BoardPostKind,
    val text: String,
    val replyTo: String?,
    val urgent: Boolean,
    val channel: String?,
    val outcomeId: String?,
)

private data class BoardPostAttempt(
    val payload: BoardPostPayload,
    val id: String,
)

class BoardPostAttempts(private val newId: () -> String) {
    private val latest = HashMap<List<String>, BoardPostAttempt>()

    fun idFor(input: BoardPostInput): String {
        val recipients = input.to.toList()
        val payload = BoardPostPayload(input.kind, input.text, input.replyTo, input.urgent, input.channel, input.outcomeId)
        val previous = latest[recipients]
        if (previous != null && previous.payload == payload) return previous.id
        val id = newId()
        latest[recipients] = BoardPostAttempt(payload, id)
        return id
    }

    fun onAcked(input: BoardPostInput, clientRequestId: String) {
        val recipients = input.to.toList()
        val current = latest[recipients]
        if (current != null && current.id == clientRequestId) latest.remove(recipients)
    }
}

fun boardResolveErrorMessage(code: String): String {
    return if (code == "forbidden") {
        "Update GOAT on the machine that owns this board to clear items from here."
    } else {
        "Couldn't clear this item. Try again."
    }
}

fun boardMenuSubtitle(needsYou: Int, active: Int): String? {
    val parts = ArrayList<String>(2)
    if (needsYou > 0) {
        parts.add(if (needsYou == 1) "1 needs you" else "$needsYou need you")
    }
    if (active > 0) parts.add("$active active")
    if (parts.isEmpty()) return null
    return parts.joinToString(" · ")
}

private val BOARD_WAKE_ID = Regex("""^\[board wake\] (?:Board (\S+) has event |Your board\.wait on board (\S+) has )""")

fun parseBoardWakeId(text: String): String? {
    val match = BOARD_WAKE_ID.find(text) ?: return null
    val board = match.groupValues[1]
    if (board.isNotEmpty()) return board
    val waited = match.groupValues[2]
    return waited.ifEmpty { null }
}

interface ThreadBoardClient {
    suspend fun ack(boardId: String, eventId: String, state: BoardReceiptState): BoardWriteResult
    suspend fun post(boardId: String, input: BoardPostInput, clientRequestId: String): BoardWriteResult
}
