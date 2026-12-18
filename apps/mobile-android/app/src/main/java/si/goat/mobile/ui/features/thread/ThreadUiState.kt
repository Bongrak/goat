package si.goat.mobile.ui.features.thread

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import si.goat.mobile.core.ComposerAttachment
import si.goat.mobile.core.ComposerModelOption
import si.goat.mobile.core.ComposerSelection
import si.goat.mobile.core.ComposerSuggestion
import si.goat.mobile.core.InlineApprovalPayload
import si.goat.mobile.core.OutboxMessageItem
import si.goat.mobile.core.SuggestionTrigger
import si.goat.mobile.core.ThreadFeedItem
import java.util.concurrent.ConcurrentHashMap

sealed interface MarkdownBlock {
    data class Heading(val text: String, val level: Int = 2) : MarkdownBlock
    data class Bullet(val text: String) : MarkdownBlock
    data class CodeBlock(val language: String?, val code: String) : MarkdownBlock
    data class Paragraph(val text: String) : MarkdownBlock
}

sealed interface ThreadFeedLoadState {
    data object Loading : ThreadFeedLoadState
    data object Ready : ThreadFeedLoadState
    data class Error(val message: String) : ThreadFeedLoadState
}

sealed interface ApprovalBiometricOutcome {
    data object Authorized : ApprovalBiometricOutcome
    data object Cancelled : ApprovalBiometricOutcome
    data class Denied(val reason: String) : ApprovalBiometricOutcome
    data class Unavailable(val reason: String) : ApprovalBiometricOutcome
}

fun interface ThreadApprovalBiometricGate {
    suspend fun authorize(approval: InlineApprovalPayload): ApprovalBiometricOutcome
}

/**
 * Default fail-closed biometric gate for protected inline approvals: never silently bypasses
 * authentication when a live BiometricPrompt bridge is absent.
 */
class FailClosedThreadApprovalBiometricGate(
    private val reason: String = "Biometric verification is required for protected approvals.",
) : ThreadApprovalBiometricGate {
    override suspend fun authorize(approval: InlineApprovalPayload): ApprovalBiometricOutcome =
        ApprovalBiometricOutcome.Unavailable(reason)
}

private val PROTECTED_APPROVAL_RISK_KEYWORDS = listOf(
    "biometric",
    "high",
    "critical",
    "destructive",
    "production",
    "deploy",
    "secret",
    "privilege",
    "protected",
)

internal fun approvalRequiresBiometric(approval: InlineApprovalPayload): Boolean {
    val normalized = approval.riskLabel.trim().lowercase()
    return PROTECTED_APPROVAL_RISK_KEYWORDS.any { keyword -> keyword in normalized }
}

/**
 * Lifecycle-scoped bridge exposing live per-action submitting/error/retry state from an active
 * [ThreadViewModel] to [ThreadFeedRow] when callers such as the M3-INT-owned `ThreadDetailScreen`
 * do not yet pass explicit action-state arguments. Entries are bound to the ViewModel's scope and
 * removed automatically upon cancellation/disposal.
 */
internal data class ThreadActionLiveState(
    val isSubmitting: Boolean = false,
    val errorMessage: String? = null,
    val onRetry: (() -> Unit)? = null,
)

internal class ThreadActionBridgeHandle(
    val ownerToken: Any,
    val stateFlow: StateFlow<ThreadActionLiveState>,
)

internal object ThreadActionBridge {
    private val active = ConcurrentHashMap<String, ThreadActionBridgeHandle>()

    fun register(actionId: String, ownerToken: Any, stateFlow: StateFlow<ThreadActionLiveState>) {
        active[actionId] = ThreadActionBridgeHandle(ownerToken = ownerToken, stateFlow = stateFlow)
    }

    fun observe(actionId: String): StateFlow<ThreadActionLiveState>? = active[actionId]?.stateFlow

    fun unregisterAll(ownerToken: Any) {
        active.entries.removeIf { it.value.ownerToken === ownerToken }
    }
}

data class ActiveTriggerQuery(
    val trigger: SuggestionTrigger,
    val startIndex: Int,
    val query: String,
)

data class ThreadDraftEntry(
    val draftText: String = "",
    val attachments: List<ComposerAttachment> = emptyList(),
    val draftRevision: Long = 0L,
    val isSending: Boolean = false,
    val nextAttachmentSeq: Int = 1,
    val expandedToolCallIds: Set<String> = emptySet(),
    val draftAskAnswers: Map<String, String> = emptyMap(),
    val draftAskRevisions: Map<String, Long> = emptyMap(),
    val inFlightActionIds: Set<String> = emptySet(),
    val actionErrors: Map<String, String> = emptyMap(),
    val lastApprovalDecisions: Map<String, Boolean> = emptyMap(),
    val lastAskSubmissions: Map<String, String> = emptyMap(),
) {
    val isIdleAndEmpty: Boolean
        get() = !isSending &&
            draftText.isEmpty() &&
            attachments.isEmpty() &&
            expandedToolCallIds.isEmpty() &&
            draftAskAnswers.isEmpty() &&
            inFlightActionIds.isEmpty() &&
            actionErrors.isEmpty() &&
            lastApprovalDecisions.isEmpty() &&
            lastAskSubmissions.isEmpty()
}

data class ThreadSendReservation(
    val revision: Long,
    val draftText: String,
    val attachments: List<ComposerAttachment>,
)

internal data class ThreadAskSubmissionReservation(
    val answer: String,
    val fromDraft: Boolean,
    val draftRevision: Long,
)

/**
 * Shared per-thread draft & in-flight action/send coordinator backed by a bounded LRU map.
 *
 * Keeping [ThreadDraftEntry.draftRevision], [ThreadDraftEntry.isSending],
 * [ThreadDraftEntry.inFlightActionIds], [ThreadDraftEntry.draftAskRevisions], and
 * [ThreadDraftEntry.nextAttachmentSeq] here ensures:
 * - A suspended send or inline approval/ask cannot be duplicated across A -> B -> A switches.
 * - Late acknowledgements only clear the exact revision they submitted.
 * - Restored attachments never suffer ID collisions.
 */
class ThreadDraftStore(
    private val maxEntries: Int = 32,
) {
    private val lock = Any()
    private val flows = LinkedHashMap<String, MutableStateFlow<ThreadDraftEntry>>(16, 0.75f, true)

    fun observe(threadId: String): StateFlow<ThreadDraftEntry> = synchronized(lock) {
        getOrCreateLocked(threadId).asStateFlow()
    }

    fun get(threadId: String): ThreadDraftEntry = synchronized(lock) {
        flows[threadId]?.value ?: ThreadDraftEntry()
    }

    fun put(threadId: String, entry: ThreadDraftEntry) = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        flow.value = entry
        pruneLocked(keepThreadId = threadId)
    }

    fun mutate(threadId: String, transform: (ThreadDraftEntry) -> ThreadDraftEntry): ThreadDraftEntry =
        synchronized(lock) {
            val flow = getOrCreateLocked(threadId)
            val next = transform(flow.value)
            flow.value = next
            pruneLocked(keepThreadId = threadId)
            next
        }

    fun tryReserveSend(threadId: String): ThreadSendReservation? = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        if (current.isSending) return null
        val reservation = ThreadSendReservation(
            revision = current.draftRevision,
            draftText = current.draftText,
            attachments = current.attachments,
        )
        flow.value = current.copy(isSending = true)
        reservation
    }

    fun finishSend(
        threadId: String,
        reservation: ThreadSendReservation,
        clearDraftIfUnchanged: Boolean,
    ) = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        val shouldClear = clearDraftIfUnchanged && current.draftRevision == reservation.revision
        flow.value = if (shouldClear) {
            current.copy(
                draftText = "",
                attachments = emptyList(),
                draftRevision = current.draftRevision + 1L,
                isSending = false,
            )
        } else {
            current.copy(isSending = false)
        }
        pruneLocked(keepThreadId = threadId)
    }

    fun tryReserveAction(threadId: String, actionId: String): Boolean = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        if (actionId in current.inFlightActionIds) return false
        flow.value = current.copy(
            inFlightActionIds = current.inFlightActionIds + actionId,
            actionErrors = current.actionErrors - actionId,
        )
        true
    }

    internal fun tryReserveAskSubmission(
        threadId: String,
        askId: String,
        explicitAnswer: String?,
    ): ThreadAskSubmissionReservation? = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        if (askId in current.inFlightActionIds) return null
        val fromDraft = explicitAnswer == null
        val answer = (explicitAnswer ?: current.draftAskAnswers[askId].orEmpty()).trim()
        if (answer.isEmpty()) return null
        val revision = current.draftAskRevisions[askId] ?: 0L
        flow.value = current.copy(
            inFlightActionIds = current.inFlightActionIds + askId,
            actionErrors = current.actionErrors - askId,
            lastAskSubmissions = current.lastAskSubmissions + (askId to answer),
        )
        ThreadAskSubmissionReservation(
            answer = answer,
            fromDraft = fromDraft,
            draftRevision = revision,
        )
    }

    internal fun finishAskSubmission(
        threadId: String,
        askId: String,
        reservation: ThreadAskSubmissionReservation,
        accepted: Boolean,
        errorMessage: String? = null,
    ) = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        val currentRevision = current.draftAskRevisions[askId] ?: 0L
        val shouldClearDraft = accepted && reservation.fromDraft && currentRevision == reservation.draftRevision
        val nextDrafts = if (shouldClearDraft) current.draftAskAnswers - askId else current.draftAskAnswers
        val nextLastSubmissions = if (accepted) current.lastAskSubmissions - askId else current.lastAskSubmissions
        val nextErrors = if (errorMessage != null) {
            current.actionErrors + (askId to errorMessage)
        } else {
            current.actionErrors - askId
        }
        flow.value = current.copy(
            inFlightActionIds = current.inFlightActionIds - askId,
            draftAskAnswers = nextDrafts,
            lastAskSubmissions = nextLastSubmissions,
            actionErrors = nextErrors,
        )
        pruneLocked(keepThreadId = threadId)
    }

    fun finishAction(
        threadId: String,
        actionId: String,
        errorMessage: String? = null,
    ) = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        val nextErrors = if (errorMessage != null) {
            current.actionErrors + (actionId to errorMessage)
        } else {
            current.actionErrors - actionId
        }
        flow.value = current.copy(
            inFlightActionIds = current.inFlightActionIds - actionId,
            actionErrors = nextErrors,
        )
        pruneLocked(keepThreadId = threadId)
    }

    /** Releases an in-flight action slot without altering recorded [actionErrors] (e.g., on cancellation). */
    fun releaseInFlightAction(threadId: String, actionId: String) = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        if (actionId in current.inFlightActionIds) {
            flow.value = current.copy(inFlightActionIds = current.inFlightActionIds - actionId)
            pruneLocked(keepThreadId = threadId)
        }
    }

    fun setActionError(
        threadId: String,
        actionId: String,
        errorMessage: String?,
    ) = synchronized(lock) {
        val flow = getOrCreateLocked(threadId)
        val current = flow.value
        val nextErrors = if (errorMessage != null) {
            current.actionErrors + (actionId to errorMessage)
        } else {
            current.actionErrors - actionId
        }
        flow.value = current.copy(actionErrors = nextErrors)
        pruneLocked(keepThreadId = threadId)
    }

    fun clear() = synchronized(lock) {
        flows.values.forEach { it.value = ThreadDraftEntry() }
        flows.clear()
    }

    fun size(): Int = synchronized(lock) {
        flows.values.count { !it.value.isIdleAndEmpty }
    }

    private fun getOrCreateLocked(threadId: String): MutableStateFlow<ThreadDraftEntry> =
        flows.getOrPut(threadId) { MutableStateFlow(ThreadDraftEntry()) }

    private fun pruneLocked(keepThreadId: String) {
        val iterator = flows.entries.iterator()
        while (flows.size > maxEntries && iterator.hasNext()) {
            val (id, flow) = iterator.next()
            val entry = flow.value
            if (id != keepThreadId &&
                !entry.isSending &&
                entry.inFlightActionIds.isEmpty() &&
                flow.subscriptionCount.value == 0
            ) {
                iterator.remove()
            }
        }
    }
}

data class ThreadUiState(
    val threadId: String = "",
    val title: String = "Thread",
    val environmentName: String = "",
    val modelLabel: String = "",
    val isStreaming: Boolean = false,
    val isOffline: Boolean = false,
    val isSending: Boolean = false,
    val items: List<ThreadFeedItem> = emptyList(),
    val unreadBelowCount: Int = 0,
    val outbox: List<OutboxMessageItem> = emptyList(),
    val draftText: String = "",
    val attachments: List<ComposerAttachment> = emptyList(),
    val composerSelection: ComposerSelection = ComposerSelection(),
    val availableModels: List<ComposerModelOption> = emptyList(),
    val activeTrigger: ActiveTriggerQuery? = null,
    val autocompleteSuggestions: List<ComposerSuggestion> = emptyList(),
    val expandedToolCallIds: Set<String> = emptySet(),
    val draftAskAnswers: Map<String, String> = emptyMap(),
    val showModelPickerSheet: Boolean = false,
    val showAttachPickerSheet: Boolean = false,
    val feedbackMessage: String? = null,
    val hasSnapshot: Boolean = false,
    val inFlightActionIds: Set<String> = emptySet(),
    val actionErrors: Map<String, String> = emptyMap(),
    val feedLoadState: ThreadFeedLoadState =
        if (hasSnapshot) ThreadFeedLoadState.Ready else ThreadFeedLoadState.Loading,
) {
    val canSend: Boolean
        get() = hasSnapshot && !isSending && (draftText.isNotBlank() || attachments.isNotEmpty())
}

private val HEADING_PREFIX_REGEX = Regex("""^(#{1,6})\s+(.+)$""")

/**
 * Pure deterministic parser splitting thread message markdown into paragraphs, headings, bullets,
 * and fenced code blocks (supporting unclosed streaming code fences cleanly).
 */
internal fun parseMarkdownBlocks(raw: String): List<MarkdownBlock> {
    if (raw.isEmpty()) return emptyList()
    val lines = raw.lines()
    val blocks = mutableListOf<MarkdownBlock>()
    var i = 0
    while (i < lines.size) {
        val line = lines[i]
        val trimmed = line.trimStart()
        val headingMatch = HEADING_PREFIX_REGEX.matchEntire(trimmed)
        when {
            trimmed.startsWith("```") -> {
                val lang = trimmed.removePrefix("```").trim().takeIf { it.isNotEmpty() }
                val codeLines = mutableListOf<String>()
                i++
                while (i < lines.size && !lines[i].trimStart().startsWith("```")) {
                    codeLines.add(lines[i])
                    i++
                }
                if (i < lines.size && lines[i].trimStart().startsWith("```")) {
                    i++
                }
                blocks.add(MarkdownBlock.CodeBlock(language = lang, code = codeLines.joinToString("\n")))
            }
            headingMatch != null -> {
                val level = headingMatch.groupValues[1].length
                val text = headingMatch.groupValues[2].trim()
                blocks.add(MarkdownBlock.Heading(text = text, level = level))
                i++
            }
            trimmed.startsWith("- ") || trimmed.startsWith("* ") -> {
                blocks.add(MarkdownBlock.Bullet(trimmed.drop(2).trim()))
                i++
            }
            trimmed.isEmpty() -> {
                i++
            }
            else -> {
                val paraLines = mutableListOf(line)
                i++
                while (i < lines.size) {
                    val nextTrimmed = lines[i].trimStart()
                    if (nextTrimmed.isEmpty() ||
                        nextTrimmed.startsWith("```") ||
                        HEADING_PREFIX_REGEX.matches(nextTrimmed) ||
                        nextTrimmed.startsWith("- ") ||
                        nextTrimmed.startsWith("* ")
                    ) {
                        break
                    }
                    paraLines.add(lines[i])
                    i++
                }
                blocks.add(MarkdownBlock.Paragraph(paraLines.joinToString("\n")))
            }
        }
    }
    return blocks
}

/**
 * Detects an active trailing `@mention` or `/slash` token at the end of the draft text.
 */
internal fun detectActiveComposerTrigger(draftText: String): ActiveTriggerQuery? {
    if (draftText.isEmpty() || draftText.last().isWhitespace()) return null
    val lastWhitespace = draftText.lastIndexOfAny(charArrayOf(' ', '\n', '\t'))
    val tokenStart = lastWhitespace + 1
    if (tokenStart >= draftText.length) return null
    val token = draftText.substring(tokenStart)
    val trigger = when (token.firstOrNull()) {
        '@' -> SuggestionTrigger.MENTION
        '/' -> if (tokenStart == 0) SuggestionTrigger.SLASH else null
        else -> null
    } ?: return null
    return ActiveTriggerQuery(
        trigger = trigger,
        startIndex = tokenStart,
        query = token.drop(1).lowercase(),
    )
}

internal fun filterComposerSuggestions(
    suggestions: List<ComposerSuggestion>,
    activeTrigger: ActiveTriggerQuery?,
): List<ComposerSuggestion> {
    if (activeTrigger == null) return emptyList()
    return suggestions.filter { item ->
        item.trigger == activeTrigger.trigger &&
            (activeTrigger.query.isEmpty() ||
                item.title.lowercase().contains(activeTrigger.query) ||
                item.subtitle.lowercase().contains(activeTrigger.query))
    }
}
