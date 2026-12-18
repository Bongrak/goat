package si.goat.mobile.features.diffviewer

import si.goat.mobile.core.DiffFileDetail
import si.goat.mobile.core.DiffFileSummaryItem
import si.goat.mobile.core.DiffHunkItem
import si.goat.mobile.core.DiffLineItem
import si.goat.mobile.core.DiffLineKind
import si.goat.mobile.core.DiffScope
import si.goat.mobile.core.DiffSnapshot
import si.goat.mobile.core.PrReviewCommentItem

const val MAX_DIFF_ROW_WIDTH_DP = 4096f
const val MAX_DIFF_LINE_SEGMENT_CHARS = 512
private const val TAB_STOP_SPACES = 4

sealed interface DiffViewerLoadState {
    data object Idle : DiffViewerLoadState
    data object Loading : DiffViewerLoadState
    data class Loaded(val snapshot: DiffSnapshot) : DiffViewerLoadState
    data class Failed(val message: String) : DiffViewerLoadState
}

sealed interface DiffFileLoadState {
    data object Idle : DiffFileLoadState
    data object Loading : DiffFileLoadState
    data class Loaded(val detail: DiffFileDetail) : DiffFileLoadState
    data class Failed(val message: String) : DiffFileLoadState
}

enum class DiffReviewFilter(val label: String) {
    ALL("All"),
    UNREVIEWED("Unreviewed"),
    REVIEWED("Reviewed"),
}

/**
 * Expands tab characters deterministically so width measurement and visual rendering agree 1:1.
 */
fun normalizeDiffLineText(raw: String): String {
    if (!raw.contains('\t')) return raw
    val out = StringBuilder(raw.length + 16)
    var col = 0
    for (ch in raw) {
        if (ch == '\t') {
            val spaces = TAB_STOP_SPACES - (col % TAB_STOP_SPACES)
            repeat(spaces) { out.append(' ') }
            col += spaces
        } else {
            out.append(ch)
            col += 1
        }
    }
    return out.toString()
}

/**
 * Splits oversized single diff lines (e.g. minified bundles) into bounded chunks on code-point
 * boundaries so Compose layout constraints are never exceeded and content is never clipped.
 */
fun chunkNormalizedDiffText(
    normalized: String,
    maxCharsPerChunk: Int = MAX_DIFF_LINE_SEGMENT_CHARS,
): List<String> {
    if (normalized.length <= maxCharsPerChunk) return listOf(normalized)
    val chunks = mutableListOf<String>()
    var idx = 0
    while (idx < normalized.length) {
        var end = minOf(idx + maxCharsPerChunk, normalized.length)
        if (end < normalized.length && Character.isHighSurrogate(normalized[end - 1])) {
            end -= 1
            if (end <= idx) end = minOf(idx + 2, normalized.length)
        }
        chunks.add(normalized.substring(idx, end))
        idx = end
    }
    return chunks
}

/**
 * Flattened virtual items for [LazyColumn] rendering so large expanded diff hunks virtualize
 * line-by-line instead of eagerly composing every line in a single nested [Column].
 */
sealed interface DiffVirtualItem {
    val stableKey: String

    data class HunkHeader(
        val hunk: DiffHunkItem,
        val collapsed: Boolean,
        val hasBody: Boolean,
    ) : DiffVirtualItem {
        override val stableKey: String = "hunk-header:${hunk.id}"
    }

    data class CodeLine(
        val hunkId: String,
        val line: DiffLineItem,
        val renderedText: String,
        val chunkIndex: Int = 0,
        val isContinuationChunk: Boolean = false,
        val isLastInHunk: Boolean,
    ) : DiffVirtualItem {
        override val stableKey: String = if (chunkIndex == 0) {
            "hunk-line:$hunkId:${line.id}"
        } else {
            "hunk-line:$hunkId:${line.id}:c$chunkIndex"
        }
    }

    data class ReviewComment(
        val hunkId: String,
        val comment: PrReviewCommentItem,
        val isFirstInGroup: Boolean,
        val isLastInHunk: Boolean,
    ) : DiffVirtualItem {
        override val stableKey: String = "hunk-comment:$hunkId:${comment.commentId}"
    }
}

fun buildDiffVirtualItems(
    detail: DiffFileDetail,
    collapsedHunkIds: Set<String>,
    commentsForHunk: (DiffHunkItem) -> List<PrReviewCommentItem>,
): List<DiffVirtualItem> {
    if (detail.summary.isBinary || detail.hunks.isEmpty()) return emptyList()
    val items = mutableListOf<DiffVirtualItem>()
    for (hunk in detail.hunks) {
        val collapsed = hunk.id in collapsedHunkIds
        val comments = if (collapsed) emptyList() else commentsForHunk(hunk)
        val hasBody = !collapsed && (hunk.lines.isNotEmpty() || comments.isNotEmpty())
        items.add(DiffVirtualItem.HunkHeader(hunk = hunk, collapsed = collapsed, hasBody = hasBody))
        if (!collapsed) {
            hunk.lines.forEachIndexed { lineIdx, line ->
                val normalized = normalizeDiffLineText(line.content)
                val chunks = chunkNormalizedDiffText(normalized)
                chunks.forEachIndexed { chunkIdx, segment ->
                    val isLastSegmentOfLastLine = lineIdx == hunk.lines.lastIndex &&
                        chunkIdx == chunks.lastIndex &&
                        comments.isEmpty()
                    val prefix = when {
                        chunkIdx > 0 -> "↳"
                        line.kind == DiffLineKind.ADDITION -> "+"
                        line.kind == DiffLineKind.DELETION -> "-"
                        line.kind == DiffLineKind.CONTEXT -> " "
                        else -> "\\"
                    }
                    items.add(
                        DiffVirtualItem.CodeLine(
                            hunkId = hunk.id,
                            line = line,
                            renderedText = "$prefix$segment",
                            chunkIndex = chunkIdx,
                            isContinuationChunk = chunkIdx > 0,
                            isLastInHunk = isLastSegmentOfLastLine,
                        ),
                    )
                }
            }
            comments.forEachIndexed { index, comment ->
                items.add(
                    DiffVirtualItem.ReviewComment(
                        hunkId = hunk.id,
                        comment = comment,
                        isFirstInGroup = index == 0,
                        isLastInHunk = index == comments.lastIndex,
                    ),
                )
            }
        }
    }
    return items
}

/**
 * Computes a bounded shared full-width row width for every line in a hunk so `+`/`-` background
 * tints span edge-to-edge without stair-step ragged bars and never exceed Compose constraints.
 */
fun computeDiffHunkRowWidthDp(
    viewportWidthDp: Float,
    maxCodeWidthDp: Float,
    gutterAndPaddingDp: Float,
    maxAllowedWidthDp: Float = MAX_DIFF_ROW_WIDTH_DP,
): Float {
    val ceiling = maxOf(viewportWidthDp, maxAllowedWidthDp)
    return maxOf(viewportWidthDp, maxCodeWidthDp + gutterAndPaddingDp).coerceAtMost(ceiling)
}

/**
 * Selects candidate normalized line texts to measure with Compose's [TextMeasurer] so tabs,
 * wide Unicode characters, and long ASCII lines are all accurately measured.
 */
fun selectDiffMeasurementCandidates(
    hunkLines: List<DiffLineItem>,
    maxCandidates: Int = 32,
): List<String> {
    if (hunkLines.isEmpty()) return emptyList()
    val renderedSegments = hunkLines.flatMap { line ->
        chunkNormalizedDiffText(normalizeDiffLineText(line.content)).map { "+$it" }
    }
    if (renderedSegments.size <= maxCandidates) return renderedSegments

    val byLength = renderedSegments.sortedByDescending { it.length }.take(maxCandidates / 2)
    val byWideCols = renderedSegments.sortedByDescending { estimateDiffLineColumns(it) }.take(maxCandidates / 2)
    return (byLength + byWideCols).distinct()
}

/** Estimates visual column count for selecting candidate wide lines in a hunk. */
fun estimateDiffLineColumns(content: String): Int {
    var cols = 0
    var i = 0
    while (i < content.length) {
        val cp = Character.codePointAt(content, i)
        cols += when {
            cp == '\t'.code -> TAB_STOP_SPACES
            cp > 0x7F -> 2
            else -> 1
        }
        i += Character.charCount(cp)
    }
    return cols
}

data class DiffViewerUiState(
    val selectedScope: DiffScope = DiffScope.WORKING_TREE,
    val searchQuery: String = "",
    val reviewFilter: DiffReviewFilter = DiffReviewFilter.ALL,
    val selectedFilePath: String? = null,
    val collapsedHunkIds: Set<String> = emptySet(),
    val snapshotState: DiffViewerLoadState = DiffViewerLoadState.Idle,
    val fileState: DiffFileLoadState = DiffFileLoadState.Idle,
    val reviewComments: List<PrReviewCommentItem> = emptyList(),
    val actionBannerMessage: String? = null,
    val lastCopiedText: String? = null,
) {
    val snapshot: DiffSnapshot?
        get() = (snapshotState as? DiffViewerLoadState.Loaded)?.snapshot

    val selectedFileDetail: DiffFileDetail?
        get() = (fileState as? DiffFileLoadState.Loaded)?.detail

    val filteredFiles: List<DiffFileSummaryItem>
        get() {
            val files = snapshot?.files ?: return emptyList()
            val needle = searchQuery.trim().lowercase()
            return files.filter { file ->
                val passesReview = when (reviewFilter) {
                    DiffReviewFilter.ALL -> true
                    DiffReviewFilter.UNREVIEWED -> !file.reviewed
                    DiffReviewFilter.REVIEWED -> file.reviewed
                }
                if (!passesReview) return@filter false
                if (needle.isEmpty()) return@filter true
                file.path.lowercase().contains(needle) ||
                    (file.oldPath?.lowercase()?.contains(needle) == true) ||
                    file.syntaxHint.lowercase().contains(needle)
            }
        }

    val areAllHunksCollapsed: Boolean
        get() {
            val hunks = selectedFileDetail?.hunks ?: return false
            return hunks.isNotEmpty() && hunks.all { it.id in collapsedHunkIds }
        }
}

object DiffClipboardFormatter {
    fun formatFile(detail: DiffFileDetail): String {
        val lines = mutableListOf<String>()
        val oldHeader = detail.summary.oldPath ?: detail.summary.path
        lines.add("--- a/$oldHeader")
        lines.add("+++ b/${detail.summary.path}")
        for (hunk in detail.hunks) {
            lines.add(formatHunk(hunk))
        }
        return lines.joinToString("\n")
    }

    fun formatHunk(hunk: DiffHunkItem): String {
        val out = mutableListOf(hunk.header)
        for (line in hunk.lines) {
            val prefix = when (line.kind) {
                DiffLineKind.ADDITION -> "+"
                DiffLineKind.DELETION -> "-"
                DiffLineKind.CONTEXT -> " "
                DiffLineKind.NO_NEWLINE -> "\\"
            }
            out.add("$prefix${line.content}")
        }
        return out.joinToString("\n")
    }
}
