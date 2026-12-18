package si.goat.mobile.features.diffviewer

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowDropDown
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import si.goat.mobile.core.DiffFileStatus
import si.goat.mobile.core.DiffFileSummaryItem
import si.goat.mobile.core.DiffHunkItem
import si.goat.mobile.core.DiffLineItem
import si.goat.mobile.core.DiffLineKind
import si.goat.mobile.core.DiffScope
import si.goat.mobile.core.PrReviewCommentItem
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

/**
 * Recessed concentric segmented selector for diff scopes (PHIL-03 / PHIL-05 / INV-05).
 */
@Composable
fun DiffScopeSegmentedBar(
    selectedScope: DiffScope,
    onSelectScope: (DiffScope) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(colors.groupedCard)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        for (option in DiffScope.entries) {
            val isSelected = option == selectedScope
            Box(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = GoatTokens.MinTouchTarget)
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (isSelected) colors.primary else Color.Transparent)
                    .semantics { this.selected = isSelected }
                    .clickable(role = Role.Tab, onClick = { onSelectScope(option) })
                    .padding(horizontal = 8.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = option.label,
                    style = MaterialTheme.typography.labelMedium,
                    color = if (isSelected) colors.onPrimary else colors.foreground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/**
 * Monochrome dropdown menu for the secondary review-state filter (PHIL-05 one secondary grammar).
 */
@Composable
fun DiffReviewFilterDropdown(
    selectedFilter: DiffReviewFilter,
    onSelectFilter: (DiffReviewFilter) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    var expanded by remember { mutableStateOf(false) }

    Box(modifier = modifier) {
        Surface(
            onClick = { expanded = true },
            shape = RoundedCornerShape(10.dp),
            color = colors.card,
            border = BorderStroke(GoatTokens.BorderWidth, colors.border),
            modifier = Modifier
                .heightIn(min = GoatTokens.MinTouchTarget)
                .semantics { stateDescription = selectedFilter.label },
        ) {
            Row(
                modifier = Modifier.padding(start = 12.dp, end = 8.dp, top = 10.dp, bottom = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text = selectedFilter.label,
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foreground,
                    maxLines = 1,
                )
                Icon(
                    imageVector = Icons.Rounded.ArrowDropDown,
                    contentDescription = "Choose review filter",
                    tint = colors.foregroundMuted,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            containerColor = colors.card,
        ) {
            for (option in DiffReviewFilter.entries) {
                val isCurrent = option == selectedFilter
                DropdownMenuItem(
                    text = {
                        Text(
                            text = if (isCurrent) "${option.label}  ✓" else option.label,
                            style = MaterialTheme.typography.labelLarge,
                            color = colors.foreground,
                            fontWeight = if (isCurrent) FontWeight.SemiBold else FontWeight.Normal,
                        )
                    },
                    onClick = {
                        expanded = false
                        onSelectFilter(option)
                    },
                )
            }
        }
    }
}

/**
 * Flat borderless changed-file row inside one unified container (PHIL-01 single selection mark,
 * PHIL-03 monochrome controls, >= 12sp typography floor).
 */
@Composable
fun DiffFileRowCard(
    file: DiffFileSummaryItem,
    selected: Boolean,
    isFirst: Boolean,
    isLast: Boolean,
    onSelect: () -> Unit,
    onToggleReviewed: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    val statusFg = when (file.status) {
        DiffFileStatus.ADDED -> colors.diffAddForeground
        DiffFileStatus.DELETED -> colors.diffRemoveForeground
        DiffFileStatus.MODIFIED, DiffFileStatus.RENAMED, DiffFileStatus.BINARY -> colors.foregroundMuted
    }
    val statusBg = when (file.status) {
        DiffFileStatus.ADDED -> colors.diffAddSurface
        DiffFileStatus.DELETED -> colors.diffRemoveSurface
        DiffFileStatus.MODIFIED, DiffFileStatus.RENAMED, DiffFileStatus.BINARY -> colors.groupedCard
    }
    val rowShape = groupedRowShape(isFirst = isFirst, isLast = isLast, radius = GoatTokens.CardRadius)
    val rowBg = if (selected) colors.groupedCard else colors.card

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(rowShape)
            .background(rowBg)
            .drawGroupedFrameBorders(
                borderColor = colors.border,
                drawTop = isFirst,
                drawBottom = isLast,
            ),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = GoatTokens.MinTouchTarget)
                .semantics { this.selected = selected }
                .clickable(role = Role.Tab, onClick = onSelect)
                .padding(start = 12.dp, end = 4.dp, top = 8.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(
                modifier = Modifier
                    .size(24.dp)
                    .background(statusBg, RoundedCornerShape(6.dp)),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = file.status.shortCode,
                    style = MaterialTheme.typography.labelMedium,
                    color = statusFg,
                )
            }

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = file.path.substringAfterLast('/'),
                    style = MaterialTheme.typography.titleMedium,
                    color = colors.foreground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = file.path,
                    style = MaterialTheme.typography.bodySmall,
                    color = colors.foregroundMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            if (file.isBinary) {
                Text(
                    text = "BIN",
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                    modifier = Modifier.padding(horizontal = 4.dp),
                )
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        text = "+${file.additions}",
                        style = GoatTokens.TabularNumericStyle,
                        color = colors.diffAddForeground,
                    )
                    Text(
                        text = "-${file.deletions}",
                        style = GoatTokens.TabularNumericStyle,
                        color = colors.diffRemoveForeground,
                    )
                }
            }

            IconButton(
                onClick = onToggleReviewed,
                modifier = Modifier
                    .size(GoatTokens.MinTouchTarget)
                    .semantics {
                        stateDescription = if (file.reviewed) "Reviewed" else "Unreviewed"
                    },
            ) {
                Icon(
                    imageVector = if (file.reviewed) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked,
                    contentDescription = if (file.reviewed) "Mark ${file.path} unreviewed" else "Mark ${file.path} reviewed",
                    tint = if (file.reviewed) colors.foreground else colors.foregroundTertiary,
                    modifier = Modifier.size(20.dp),
                )
            }
        }
        if (!isLast) {
            HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.divider)
        }
    }
}

@Composable
fun DiffHunkHeaderRow(
    hunk: DiffHunkItem,
    collapsed: Boolean,
    hasBody: Boolean,
    onToggleCollapse: () -> Unit,
    onCopyHunk: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    val shape = groupedRowShape(isFirst = true, isLast = !hasBody, radius = GoatTokens.CardRadius)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(top = 10.dp)
            .clip(shape)
            .background(colors.diffHunkSurface)
            .drawGroupedFrameBorders(
                borderColor = colors.border,
                drawTop = true,
                drawBottom = !hasBody,
            )
            .heightIn(min = GoatTokens.MinTouchTarget)
            .semantics {
                stateDescription = if (collapsed) "Collapsed" else "Expanded"
            }
            .clickable(onClick = onToggleCollapse)
            .padding(start = 10.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(
            imageVector = if (collapsed) Icons.Rounded.KeyboardArrowRight else Icons.Rounded.KeyboardArrowDown,
            contentDescription = null,
            tint = colors.diffHunkForeground,
            modifier = Modifier.size(18.dp),
        )
        Text(
            text = hunk.header,
            style = GoatTokens.MonoStyle,
            color = colors.diffHunkForeground,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        IconButton(
            onClick = onCopyHunk,
            modifier = Modifier.size(GoatTokens.MinTouchTarget),
        ) {
            Icon(
                imageVector = Icons.Rounded.ContentCopy,
                contentDescription = "Copy hunk ${hunk.oldStart} to ${hunk.newStart}",
                tint = colors.foregroundMuted,
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

/**
 * Virtualized single diff line item rendered directly inside [LazyColumn], sharing a synchronized
 * [horizontalScrollState] and uniform [sharedRowWidth] so `+`/`-` background tints span edge-to-edge.
 */
@Composable
fun DiffCodeLineRow(
    line: DiffLineItem,
    sharedRowWidth: Dp,
    horizontalScrollState: ScrollState,
    isLastInHunk: Boolean,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    val prefix = when (line.kind) {
        DiffLineKind.ADDITION -> "+"
        DiffLineKind.DELETION -> "-"
        DiffLineKind.CONTEXT -> " "
        DiffLineKind.NO_NEWLINE -> "\\"
    }
    val bg = when (line.kind) {
        DiffLineKind.ADDITION -> colors.diffAddSurface
        DiffLineKind.DELETION -> colors.diffRemoveSurface
        DiffLineKind.CONTEXT -> colors.card
        DiffLineKind.NO_NEWLINE -> colors.groupedCard
    }
    val fg = when (line.kind) {
        DiffLineKind.ADDITION -> colors.diffAddForeground
        DiffLineKind.DELETION -> colors.diffRemoveForeground
        DiffLineKind.CONTEXT -> colors.foreground
        DiffLineKind.NO_NEWLINE -> colors.foregroundMuted
    }
    val shape = groupedRowShape(isFirst = false, isLast = isLastInHunk, radius = GoatTokens.CardRadius)

    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(bg)
            .drawGroupedFrameBorders(
                borderColor = colors.border,
                drawTop = false,
                drawBottom = isLastInHunk,
            )
            .horizontalScroll(horizontalScrollState),
    ) {
        Row(
            modifier = Modifier
                .width(sharedRowWidth)
                .background(bg)
                .padding(horizontal = 8.dp, vertical = 2.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = line.oldLine?.toString().orEmpty(),
                style = GoatTokens.MonoStyle,
                color = colors.foregroundMuted,
                textAlign = TextAlign.End,
                modifier = Modifier.width(34.dp),
            )
            Text(
                text = line.newLine?.toString().orEmpty(),
                style = GoatTokens.MonoStyle,
                color = colors.foregroundMuted,
                textAlign = TextAlign.End,
                modifier = Modifier.width(34.dp),
            )
            Text(
                text = "$prefix${line.content}",
                style = GoatTokens.MonoStyle,
                color = fg,
                softWrap = false,
                maxLines = 1,
            )
        }
    }
}

@Composable
fun DiffHunkCommentRow(
    comment: PrReviewCommentItem,
    isFirstInGroup: Boolean,
    isLastInHunk: Boolean,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    val shape = groupedRowShape(isFirst = false, isLast = isLastInHunk, radius = GoatTokens.CardRadius)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(colors.groupedCard)
            .drawGroupedFrameBorders(
                borderColor = colors.border,
                drawTop = false,
                drawBottom = isLastInHunk,
            ),
    ) {
        HorizontalDivider(
            thickness = GoatTokens.BorderWidth,
            color = if (isFirstInGroup) colors.border else colors.divider,
        )
        DiffReviewCommentCard(
            comment = comment,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
        )
    }
}

/**
 * Flat borderless review comment block (zero nested card borders per PHIL-01, >= 12sp floor).
 * Shared by both DiffViewer inline comments and PullRequests review timeline.
 */
@Composable
fun DiffReviewCommentCard(
    comment: PrReviewCommentItem,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    text = comment.author,
                    style = MaterialTheme.typography.labelMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.foreground,
                )
                if (comment.line != null) {
                    Text(
                        text = "L${comment.line}",
                        style = GoatTokens.TabularNumericStyle,
                        color = colors.foregroundMuted,
                    )
                }
            }
            if (!comment.resolved) {
                Text(
                    text = "Open",
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                )
            }
        }
        Text(
            text = comment.body,
            style = MaterialTheme.typography.bodySmall,
            color = colors.foreground,
        )
    }
}

private fun groupedRowShape(isFirst: Boolean, isLast: Boolean, radius: Dp): Shape =
    RoundedCornerShape(
        topStart = if (isFirst) radius else 0.dp,
        topEnd = if (isFirst) radius else 0.dp,
        bottomStart = if (isLast) radius else 0.dp,
        bottomEnd = if (isLast) radius else 0.dp,
    )

private fun Modifier.drawGroupedFrameBorders(
    borderColor: Color,
    drawTop: Boolean,
    drawBottom: Boolean,
): Modifier = drawBehind {
    val stroke = GoatTokens.BorderWidth.toPx()
    val half = stroke / 2f
    // Left & right hairline seams
    drawLine(borderColor, Offset(half, 0f), Offset(half, size.height), strokeWidth = stroke)
    drawLine(borderColor, Offset(size.width - half, 0f), Offset(size.width - half, size.height), strokeWidth = stroke)
    if (drawTop) {
        drawLine(borderColor, Offset(0f, half), Offset(size.width, half), strokeWidth = stroke)
    }
    if (drawBottom) {
        drawLine(borderColor, Offset(0f, size.height - half), Offset(size.width, size.height - half), strokeWidth = stroke)
    }
}
