package si.goat.mobile.ui.features.thread

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Build
import androidx.compose.material.icons.outlined.Difference
import androidx.compose.material.icons.outlined.Fingerprint
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import si.goat.mobile.core.DiffPayload
import si.goat.mobile.core.InlineApprovalPayload
import si.goat.mobile.core.InlineAskPayload
import si.goat.mobile.core.InlineDecisionState
import si.goat.mobile.core.ThreadFeedItem
import si.goat.mobile.core.ToolCallPayload
import si.goat.mobile.core.ToolCallStatus
import si.goat.mobile.ui.theme.GoatColorTokens
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

private val INTERACTIVE_CARD_RADIUS = 12.dp

// DESIGN.md §9 AA Diff Washes:
// Added: Light rgba(22, 163, 74, 0.11) / Dark rgba(34, 197, 94, 0.12)
// Deleted: Light rgba(220, 38, 38, 0.10) / Dark rgba(239, 68, 68, 0.13)
private val LIGHT_DIFF_ADD_WASH = Color(0x1C16A34A)
private val DARK_DIFF_ADD_WASH = Color(0x1F22C55E)
private val LIGHT_DIFF_REMOVE_WASH = Color(0x1ADC2626)
private val DARK_DIFF_REMOVE_WASH = Color(0x21EF4444)

internal enum class DiffLineKind {
    FILE_HEADER,
    HUNK_HEADER,
    ADDED,
    REMOVED,
    CONTEXT,
}

internal data class DiffLineVisualStyle(
    val foreground: Color,
    val background: Color,
    val isBold: Boolean = false,
)

internal data class DecisionVisualStyle(
    val label: String,
    val foreground: Color,
)

/**
 * Classifies unified diff lines so `+++`/`---` file headers are never misclassified as content
 * addition or deletion lines (Audit-N2 P0-6).
 */
internal fun classifyDiffLine(line: String): DiffLineKind = when {
    line.startsWith("+++") ||
        line.startsWith("---") ||
        line.startsWith("diff --git ") ||
        line.startsWith("index ") -> DiffLineKind.FILE_HEADER
    line.startsWith("@@") -> DiffLineKind.HUNK_HEADER
    line.startsWith("+") -> DiffLineKind.ADDED
    line.startsWith("-") -> DiffLineKind.REMOVED
    else -> DiffLineKind.CONTEXT
}

internal fun diffLineVisualStyle(
    kind: DiffLineKind,
    colors: GoatColorTokens,
): DiffLineVisualStyle = when (kind) {
    DiffLineKind.FILE_HEADER -> DiffLineVisualStyle(
        foreground = colors.foreground,
        background = Color.Transparent,
        isBold = true,
    )
    DiffLineKind.HUNK_HEADER -> DiffLineVisualStyle(
        foreground = colors.focus,
        background = colors.focus.copy(alpha = if (colors.isDark) 0.12f else 0.08f),
    )
    DiffLineKind.ADDED -> DiffLineVisualStyle(
        foreground = if (colors.isDark) colors.diffAddForeground else colors.statusOnline,
        background = if (colors.isDark) DARK_DIFF_ADD_WASH else LIGHT_DIFF_ADD_WASH,
    )
    DiffLineKind.REMOVED -> DiffLineVisualStyle(
        foreground = if (colors.isDark) colors.diffRemoveForeground else colors.danger,
        background = if (colors.isDark) DARK_DIFF_REMOVE_WASH else LIGHT_DIFF_REMOVE_WASH,
    )
    DiffLineKind.CONTEXT -> DiffLineVisualStyle(
        foreground = colors.foregroundMuted,
        background = Color.Transparent,
    )
}

internal fun approvalDecisionVisualStyle(
    state: InlineDecisionState,
    colors: GoatColorTokens,
): DecisionVisualStyle = when (state) {
    InlineDecisionState.PENDING -> DecisionVisualStyle(
        label = "Approval required",
        foreground = colors.attention,
    )
    InlineDecisionState.APPROVED -> DecisionVisualStyle(
        label = "Approved",
        foreground = colors.foregroundMuted,
    )
    InlineDecisionState.DENIED -> DecisionVisualStyle(
        label = "Denied",
        foreground = colors.danger,
    )
}

internal fun toolCallStatusVisualStyle(
    status: ToolCallStatus,
    colors: GoatColorTokens,
): DecisionVisualStyle = when (status) {
    ToolCallStatus.RUNNING -> DecisionVisualStyle(
        label = "Running",
        foreground = colors.foreground,
    )
    ToolCallStatus.SUCCEEDED -> DecisionVisualStyle(
        label = "Done",
        foreground = colors.foregroundMuted,
    )
    ToolCallStatus.FAILED -> DecisionVisualStyle(
        label = "Failed",
        foreground = colors.danger,
    )
}

@Composable
internal fun ToolCallCard(
    tool: ToolCallPayload,
    expanded: Boolean,
    onToggleExpanded: () -> Unit,
) {
    val colors = GoatTheme.colors
    val statusStyle = toolCallStatusVisualStyle(tool.status, colors)
    val metaText = when (tool.status) {
        // PHIL-02: Default/succeeded completion stays quiet monochrome without loud status pills.
        ToolCallStatus.SUCCEEDED -> tool.durationLabel
        ToolCallStatus.RUNNING -> "${statusStyle.label} · ${tool.durationLabel}"
        ToolCallStatus.FAILED -> "${statusStyle.label} · ${tool.durationLabel}"
    }

    Surface(
        onClick = onToggleExpanded,
        shape = RoundedCornerShape(INTERACTIVE_CARD_RADIUS),
        color = colors.card,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
        modifier = Modifier
            .fillMaxWidth()
            .semantics(mergeDescendants = true) {
                stateDescription = if (expanded) "Expanded" else "Collapsed"
                contentDescription = "${tool.toolName}, ${statusStyle.label}, ${tool.durationLabel}. ${tool.summary}"
            },
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = GoatTokens.MinTouchTarget)
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(
                    imageVector = Icons.Outlined.Build,
                    contentDescription = null,
                    tint = colors.foregroundMuted,
                    modifier = Modifier.size(16.dp),
                )
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = tool.toolName,
                        style = MaterialTheme.typography.labelLarge,
                        color = colors.foreground,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = tool.summary,
                        style = MaterialTheme.typography.bodySmall,
                        color = colors.foregroundMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Text(
                    text = metaText,
                    style = GoatTokens.TabularNumericStyle,
                    color = statusStyle.foreground,
                    maxLines = 1,
                )
                Icon(
                    imageVector = if (expanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                    contentDescription = if (expanded) "Collapse tool output" else "Expand tool output",
                    tint = colors.foregroundMuted,
                    modifier = Modifier.size(20.dp),
                )
            }

            if (expanded) {
                HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.divider)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(colors.groupedCard)
                        .padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        text = "$ ${tool.commandOrPath}",
                        style = GoatTokens.MonoStyle,
                        color = colors.foregroundMuted,
                    )
                    Text(
                        text = tool.outputPreview,
                        style = GoatTokens.MonoStyle,
                        color = colors.foreground,
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                    )
                }
            }
        }
    }
}

@Composable
internal fun DiffPreviewCard(diff: DiffPayload) {
    val colors = GoatTheme.colors
    val addedColor = if (colors.isDark) colors.diffAddForeground else colors.statusOnline
    val removedColor = if (colors.isDark) colors.diffRemoveForeground else colors.danger

    Surface(
        shape = RoundedCornerShape(INTERACTIVE_CARD_RADIUS),
        color = colors.card,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = GoatTokens.MinTouchTarget)
                    .padding(horizontal = 14.dp, vertical = 10.dp)
                    .semantics(mergeDescendants = true) {
                        contentDescription =
                            "Diff for ${diff.filePath}, ${diff.additions} additions, ${diff.deletions} deletions"
                    },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(
                    imageVector = Icons.Outlined.Difference,
                    contentDescription = null,
                    tint = colors.foregroundMuted,
                    modifier = Modifier.size(16.dp),
                )
                Text(
                    text = diff.filePath,
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foreground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                Text(
                    text = "+${diff.additions}",
                    style = GoatTokens.TabularNumericStyle,
                    color = addedColor,
                )
                Text(
                    text = "-${diff.deletions}",
                    style = GoatTokens.TabularNumericStyle,
                    color = removedColor,
                )
            }

            HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.divider)

            BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                val minContentWidth = maxWidth
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState())
                        .padding(vertical = 8.dp),
                ) {
                    Column(
                        modifier = Modifier
                            .widthIn(min = minContentWidth)
                            .width(IntrinsicSize.Max),
                        verticalArrangement = Arrangement.spacedBy(1.dp),
                    ) {
                        diff.hunkLines.forEach { line ->
                            val kind = classifyDiffLine(line)
                            val style = diffLineVisualStyle(kind, colors)
                            Text(
                                text = line,
                                style = if (style.isBold) {
                                    GoatTokens.MonoStyle.copy(fontWeight = FontWeight.SemiBold)
                                } else {
                                    GoatTokens.MonoStyle
                                },
                                color = style.foreground,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .background(style.background)
                                    .padding(horizontal = 12.dp, vertical = 1.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun InlineApprovalCard(
    item: ThreadFeedItem,
    approval: InlineApprovalPayload,
    onRespond: (Boolean) -> Unit,
    isSubmitting: Boolean = false,
    errorMessage: String? = null,
    requiresBiometric: Boolean = approvalRequiresBiometric(approval),
    onRetry: (() -> Unit)? = null,
) {
    val colors = GoatTheme.colors
    val decisionStyle = approvalDecisionVisualStyle(approval.decisionState, colors)
    var lastAttemptedApprove by remember(approval.approvalId) { mutableStateOf<Boolean?>(null) }
    val headerLabel = approval.riskLabel.ifBlank { decisionStyle.label }
    val headerColor = if (approval.decisionState == InlineDecisionState.PENDING) {
        colors.attention
    } else {
        colors.foregroundMuted
    }

    Surface(
        shape = RoundedCornerShape(INTERACTIVE_CARD_RADIUS),
        color = colors.card,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.weight(1f),
                ) {
                    Text(
                        text = headerLabel,
                        style = MaterialTheme.typography.labelMedium,
                        color = headerColor,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (requiresBiometric && approval.decisionState == InlineDecisionState.PENDING) {
                        Icon(
                            imageVector = Icons.Outlined.Fingerprint,
                            contentDescription = "Requires biometric verification",
                            tint = colors.foregroundMuted,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }
                Text(
                    text = item.timestampLabel,
                    style = GoatTokens.TabularNumericStyle,
                    color = colors.foregroundTertiary,
                )
            }

            HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.divider)

            Column(
                modifier = Modifier.padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    text = approval.title,
                    style = MaterialTheme.typography.titleMedium,
                    color = colors.foreground,
                )

                // Flat borderless tonal command tray (no nested bordered Surface).
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(colors.groupedCard, RoundedCornerShape(8.dp))
                        .horizontalScroll(rememberScrollState())
                        .padding(10.dp),
                ) {
                    Text(
                        text = approval.command,
                        style = GoatTokens.MonoStyle,
                        color = colors.foreground,
                    )
                }

                when (approval.decisionState) {
                    InlineDecisionState.PENDING -> {
                        if (isSubmitting) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                            ) {
                                CircularProgressIndicator(
                                    color = colors.foreground,
                                    strokeWidth = 2.dp,
                                    modifier = Modifier.size(16.dp),
                                )
                                Text(
                                    text = "Submitting decision…",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = colors.foregroundMuted,
                                )
                            }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = {
                                    lastAttemptedApprove = true
                                    onRespond(true)
                                },
                                enabled = !isSubmitting,
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = colors.primary,
                                    contentColor = colors.onPrimary,
                                ),
                                modifier = Modifier
                                    .heightIn(min = GoatTokens.MinTouchTarget)
                                    .semantics {
                                        contentDescription = "Approve ${approval.title}"
                                    },
                            ) {
                                Text(
                                    text = if (requiresBiometric) "Verify & Approve" else "Approve",
                                    style = MaterialTheme.typography.labelLarge,
                                )
                            }
                            OutlinedButton(
                                onClick = {
                                    lastAttemptedApprove = false
                                    onRespond(false)
                                },
                                enabled = !isSubmitting,
                                shape = RoundedCornerShape(10.dp),
                                border = BorderStroke(GoatTokens.BorderWidth, colors.border),
                                modifier = Modifier
                                    .heightIn(min = GoatTokens.MinTouchTarget)
                                    .semantics {
                                        contentDescription = "Deny ${approval.title}"
                                    },
                            ) {
                                Text(
                                    text = "Deny",
                                    style = MaterialTheme.typography.labelLarge,
                                    color = colors.foreground,
                                )
                            }
                        }
                    }
                    InlineDecisionState.APPROVED, InlineDecisionState.DENIED -> {
                        val icon = if (approval.decisionState == InlineDecisionState.APPROVED) {
                            Icons.Rounded.Check
                        } else {
                            Icons.Rounded.Close
                        }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            modifier = Modifier.semantics(mergeDescendants = true) {
                                contentDescription = "${approval.title}: ${decisionStyle.label}"
                            },
                        ) {
                            Icon(
                                imageVector = icon,
                                contentDescription = null,
                                tint = decisionStyle.foreground,
                                modifier = Modifier.size(16.dp),
                            )
                            Text(
                                text = decisionStyle.label,
                                style = MaterialTheme.typography.labelMedium,
                                color = decisionStyle.foreground,
                            )
                        }
                    }
                }

                if (errorMessage != null) {
                    val safeRetry: (() -> Unit)? = onRetry ?: lastAttemptedApprove?.let { prev ->
                        { onRespond(prev) }
                    }
                    InlineActionErrorRow(
                        errorMessage = errorMessage,
                        retryDescription = "Retry approval decision",
                        enabled = !isSubmitting,
                        onRetry = safeRetry,
                    )
                }
            }
        }
    }
}

@Composable
internal fun InlineAskCard(
    item: ThreadFeedItem,
    ask: InlineAskPayload,
    draftAnswer: String,
    onDraftChange: (String) -> Unit,
    onSubmit: (String?) -> Unit,
    isSubmitting: Boolean = false,
    errorMessage: String? = null,
    onRetry: (() -> Unit)? = null,
) {
    val colors = GoatTheme.colors
    val answered = ask.selectedAnswer
    var lastSubmittedAnswer by remember(ask.askId) { mutableStateOf<String?>(null) }

    Surface(
        shape = RoundedCornerShape(INTERACTIVE_CARD_RADIUS),
        color = colors.card,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = if (answered != null) "Answered" else "Input requested",
                    style = MaterialTheme.typography.labelMedium,
                    color = if (answered != null) colors.foregroundMuted else colors.attention,
                )
                Text(
                    text = item.timestampLabel,
                    style = GoatTokens.TabularNumericStyle,
                    color = colors.foregroundTertiary,
                )
            }

            HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.divider)

            Column(
                modifier = Modifier.padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    text = ask.question,
                    style = MaterialTheme.typography.titleMedium,
                    color = colors.foreground,
                )

                if (answered != null) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Check,
                            contentDescription = null,
                            tint = colors.foregroundMuted,
                            modifier = Modifier.size(16.dp),
                        )
                        Text(
                            text = "Answered: $answered",
                            style = MaterialTheme.typography.labelMedium,
                            color = colors.foregroundMuted,
                        )
                    }
                } else {
                    if (ask.options.isNotEmpty()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            ask.options.forEach { option ->
                                // Borderless tonal option inside the single bordered card (PHIL-01).
                                Box(
                                    contentAlignment = Alignment.Center,
                                    modifier = Modifier
                                        .heightIn(min = GoatTokens.MinTouchTarget)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(colors.groupedCard)
                                        .clickable(
                                            enabled = !isSubmitting,
                                            role = Role.Button,
                                            onClick = {
                                                lastSubmittedAnswer = option
                                                onSubmit(option)
                                            },
                                        )
                                        .padding(horizontal = 12.dp, vertical = 10.dp)
                                        .semantics {
                                            contentDescription = "Select answer: $option"
                                        },
                                ) {
                                    Text(
                                        text = option,
                                        style = MaterialTheme.typography.labelLarge,
                                        color = if (isSubmitting) colors.foregroundTertiary else colors.foreground,
                                    )
                                }
                            }
                        }
                    }

                    if (isSubmitting) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                        ) {
                            CircularProgressIndicator(
                                color = colors.foreground,
                                strokeWidth = 2.dp,
                                modifier = Modifier.size(16.dp),
                            )
                            Text(
                                text = "Submitting answer…",
                                style = MaterialTheme.typography.labelMedium,
                                color = colors.foregroundMuted,
                            )
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        OutlinedTextField(
                            value = draftAnswer,
                            onValueChange = onDraftChange,
                            enabled = !isSubmitting,
                            placeholder = {
                                Text(
                                    text = "Custom answer",
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = colors.foregroundTertiary,
                                )
                            },
                            singleLine = true,
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = colors.focus,
                                unfocusedBorderColor = colors.border,
                                focusedTextColor = colors.foreground,
                                unfocusedTextColor = colors.foreground,
                            ),
                            modifier = Modifier
                                .weight(1f)
                                .heightIn(min = GoatTokens.MinTouchTarget),
                        )
                        Button(
                            onClick = {
                                lastSubmittedAnswer = null
                                onSubmit(null)
                            },
                            enabled = !isSubmitting,
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(
                                containerColor = colors.primary,
                                contentColor = colors.onPrimary,
                            ),
                            modifier = Modifier
                                .heightIn(min = GoatTokens.MinTouchTarget)
                                .semantics {
                                    contentDescription = "Submit answer for ${ask.question}"
                                },
                        ) {
                            Text(text = "Submit", style = MaterialTheme.typography.labelLarge)
                        }
                    }
                }

                if (errorMessage != null) {
                    InlineActionErrorRow(
                        errorMessage = errorMessage,
                        retryDescription = "Retry submitting answer",
                        enabled = !isSubmitting,
                        onRetry = onRetry ?: { onSubmit(lastSubmittedAnswer) },
                    )
                }
            }
        }
    }
}

@Composable
private fun InlineActionErrorRow(
    errorMessage: String,
    retryDescription: String,
    enabled: Boolean,
    onRetry: (() -> Unit)?,
) {
    val colors = GoatTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .semantics { liveRegion = LiveRegionMode.Polite },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = errorMessage,
            style = MaterialTheme.typography.bodySmall,
            color = colors.danger,
            modifier = Modifier.weight(1f),
        )
        if (onRetry != null) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .heightIn(min = GoatTokens.MinTouchTarget)
                    .clip(RoundedCornerShape(8.dp))
                    .background(colors.groupedCard)
                    .clickable(
                        enabled = enabled,
                        role = Role.Button,
                        onClick = onRetry,
                    )
                    .padding(horizontal = 12.dp, vertical = 10.dp)
                    .semantics { contentDescription = retryDescription },
            ) {
                Text(
                    text = "Retry",
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foreground,
                )
            }
        }
    }
}
