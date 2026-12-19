package si.goat.mobile.features.reviewdecisions

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

data class ReviewAlert(val title: String, val message: String)

data class DecisionHistoryUiState(
    val includeClosed: Boolean = false,
    val loading: Boolean = false,
    val items: List<DecisionRecord> = emptyList(),
    val truncated: Boolean = false,
    val error: String? = null,
)

data class ReviewDecisionsUiState(
    val sectionId: String = "",
    val sectionTitle: String = "",
    val files: List<ReviewFile> = emptyList(),
    val revealedFileIds: Set<String> = emptySet(),
    val pendingRange: PendingReviewCommentRange? = null,
    val target: ReviewCommentTarget? = null,
    val composerOpen: Boolean = false,
    val commentDraft: String = "",
    val composerDraft: String = "",
    val composerCaret: Int = 0,
    val contextRecordCount: Int = 0,
    val alert: ReviewAlert? = null,
    val history: DecisionHistoryUiState = DecisionHistoryUiState(),
    val linkResult: PromptLinkParse? = null,
) {
    val canSubmitComment: Boolean
        get() = commentDraft.trim().isNotEmpty() && target != null
}

/**
 * Selection gestures follow useReviewCommentSelectionController.ts:81-132.
 * Draft insertion follows use-composer-drafts.ts:299-318 and thread-draft-review.ts:19-34.
 * History queries follow SettingsDecisionInboxRouteScreen.tsx:132-136.
 * Context records stop at 200, matching COMPOSER_CONTEXT_MAX_RECORDS.
 */
class ReviewAndDecisionsViewModel(
    private val repository: ReviewDecisionsRepository,
) : ViewModel() {
    private val _uiState = MutableStateFlow(ReviewDecisionsUiState())
    val uiState: StateFlow<ReviewDecisionsUiState> = _uiState.asStateFlow()

    fun loadReview(sectionId: String, sectionTitle: String, files: List<ReviewFile>) {
        _uiState.value = _uiState.value.copy(
            sectionId = sectionId,
            sectionTitle = sectionTitle,
            files = files,
            revealedFileIds = emptySet(),
            pendingRange = null,
            target = null,
        )
    }

    fun revealFile(fileId: String) {
        _uiState.value = _uiState.value.copy(revealedFileIds = _uiState.value.revealedFileIds + fileId)
    }

    fun longPressLine(filePath: String, lineIndex: Int) {
        val located = locate(filePath, lineIndex) ?: return
        val state = _uiState.value
        _uiState.value = state.copy(
            pendingRange = PendingReviewCommentRange(
                sectionId = state.sectionId,
                filePath = filePath,
                lineIndex = lineIndex,
                rowId = located.rowId,
            ),
            target = null,
        )
    }

    fun tapLine(filePath: String, lineIndex: Int) {
        val located = locate(filePath, lineIndex) ?: return
        val state = _uiState.value
        val pending = state.pendingRange
        if (pending != null && pending.filePath == filePath) {
            _uiState.value = state.copy(
                target = ReviewCommentTarget(
                    sectionId = state.sectionId,
                    sectionTitle = state.sectionTitle,
                    filePath = filePath,
                    lines = located.lines,
                    startIndex = minOf(pending.lineIndex, lineIndex),
                    endIndex = maxOf(pending.lineIndex, lineIndex),
                ),
                pendingRange = pending,
            )
            return
        }
        _uiState.value = state.copy(
            target = ReviewCommentTarget(
                sectionId = state.sectionId,
                sectionTitle = state.sectionTitle,
                filePath = filePath,
                lines = located.lines,
                startIndex = lineIndex,
                endIndex = lineIndex,
            ),
            pendingRange = null,
            composerOpen = true,
        )
    }

    fun openComposer() {
        _uiState.value = _uiState.value.copy(composerOpen = true)
    }

    fun dismissComposer() {
        _uiState.value = _uiState.value.copy(
            composerOpen = false,
            target = null,
            pendingRange = null,
            commentDraft = "",
        )
    }

    fun updateComment(text: String) {
        _uiState.value = _uiState.value.copy(commentDraft = text)
    }

    fun setComposerDraft(text: String, caret: Int = text.length) {
        _uiState.value = _uiState.value.copy(
            composerDraft = text,
            composerCaret = caret.coerceIn(0, text.length),
            contextRecordCount = countReviewComments(text),
        )
    }

    fun submitComment() {
        val state = _uiState.value
        val target = state.target
        if (target == null || state.commentDraft.trim().isEmpty()) return
        if (state.contextRecordCount + 1 > COMPOSER_CONTEXT_MAX_RECORDS) {
            _uiState.value = state.copy(
                alert = ReviewAlert(
                    title = "Too many context items",
                    message = "Remove some context from the draft and try again.",
                ),
            )
            return
        }
        val block = ReviewCommentFormat.formatContext(target, state.commentDraft)
        val draft = state.composerDraft
        val caret = state.composerCaret.coerceIn(0, draft.length)
        val before = draft.substring(0, caret)
        val after = draft.substring(caret)
        val lead = if (before.isNotEmpty() && !before.last().isJsWhitespace() && block.isNotEmpty() && !block.first().isJsWhitespace()) " " else ""
        val trail = if (block.isNotEmpty() && !block.last().isJsWhitespace() && (after.isEmpty() || !after.first().isJsWhitespace())) " " else ""
        val insertion = lead + block + trail
        val next = before + insertion + after
        _uiState.value = state.copy(
            composerDraft = next,
            composerCaret = before.length + insertion.length,
            contextRecordCount = countReviewComments(next),
            target = null,
            pendingRange = null,
            commentDraft = "",
            composerOpen = false,
            alert = null,
        )
    }

    fun dismissAlert() {
        _uiState.value = _uiState.value.copy(alert = null)
    }

    fun setIncludeClosed(includeClosed: Boolean) {
        _uiState.value = _uiState.value.copy(history = _uiState.value.history.copy(includeClosed = includeClosed))
        refreshHistory()
    }

    private var historyGeneration = 0L

    /** apps/mobile/src/features/settings/SettingsDecisionInboxRouteScreen.tsx:121-135. */
    fun refreshHistory() {
        val generation = ++historyGeneration
        val query = DecisionHistoryQuery.of(_uiState.value.history.includeClosed)
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(history = _uiState.value.history.copy(loading = true, error = null))
            val result = repository.loadDecisions(query)
            if (generation != historyGeneration) return@launch
            _uiState.value = result.fold(
                onSuccess = { page ->
                    _uiState.value.copy(
                        history = _uiState.value.history.copy(
                            loading = false,
                            items = page.items,
                            truncated = page.truncated,
                            error = null,
                        ),
                    )
                },
                onFailure = {
                    _uiState.value.copy(
                        history = _uiState.value.history.copy(
                            loading = false,
                            error = "Could not load decisions. Try Refresh.",
                        ),
                    )
                },
            )
        }
    }

    fun resolvePromptLink(url: String) {
        _uiState.value = _uiState.value.copy(linkResult = PromptLinksResolver.resolve(url))
    }

    private fun locate(filePath: String, lineIndex: Int): LocatedLine? {
        val file = _uiState.value.files.firstOrNull { it.path == filePath } ?: return null
        val line = file.lines.getOrNull(lineIndex) ?: return null
        return LocatedLine(file.lines, line.rowId)
    }

    private data class LocatedLine(val lines: List<ReviewLine>, val rowId: String)

    private fun countReviewComments(text: String): Int = reviewCommentTag.findAll(text).count()

    private fun Char.isJsWhitespace(): Boolean = isWhitespace() || this == '\u00A0' || this == '\uFEFF'

    private companion object {
        const val COMPOSER_CONTEXT_MAX_RECORDS = 200
        val reviewCommentTag = Regex("<review_comment\\b")
    }
}

