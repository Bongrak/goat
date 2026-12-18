package si.goat.mobile.ui.features.thread

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.outlined.AttachFile
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Hexagon
import androidx.compose.material.icons.outlined.Refresh
import androidx.compose.material.icons.rounded.AllInclusive
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import si.goat.mobile.core.ComposerAttachment
import si.goat.mobile.core.ComposerModelOption
import si.goat.mobile.core.ComposerSelection
import si.goat.mobile.core.ComposerSuggestion
import si.goat.mobile.core.OutboxMessageItem
import si.goat.mobile.core.OutboxStatus
import si.goat.mobile.ui.components.GoatSemanticBadge
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

@Composable
internal fun OutboxQueueSection(
    items: List<OutboxMessageItem>,
    onRetry: (String) -> Unit,
    onCancel: (String) -> Unit,
) {
    val colors = GoatTheme.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(max = 140.dp)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 12.dp, vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        items.forEach { item ->
            val isFailed = item.status == OutboxStatus.FAILED
            Surface(
                shape = RoundedCornerShape(12.dp),
                color = if (isFailed) colors.dangerSurface else colors.warningSurface,
                border = BorderStroke(
                    GoatTokens.BorderWidth,
                    if (isFailed) colors.dangerBorder else colors.warningBorder,
                ),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = if (isFailed) "Delivery failed" else "Queued in offline outbox",
                            style = MaterialTheme.typography.labelMedium,
                            color = if (isFailed) colors.danger else colors.warning,
                        )
                        Text(
                            text = item.errorReason ?: item.text,
                            style = MaterialTheme.typography.bodySmall,
                            color = colors.foreground,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    IconButton(
                        onClick = { onRetry(item.id) },
                        modifier = Modifier.size(GoatTokens.MinTouchTarget),
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.Refresh,
                            contentDescription = "Retry queued message",
                            tint = colors.foreground,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                    IconButton(
                        onClick = { onCancel(item.id) },
                        modifier = Modifier.size(GoatTokens.MinTouchTarget),
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.Close,
                            contentDescription = "Cancel queued message",
                            tint = colors.foregroundMuted,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun ComposerAutocompletePanel(
    suggestions: List<ComposerSuggestion>,
    onSelect: (ComposerSuggestion) -> Unit,
) {
    val colors = GoatTheme.colors
    Surface(
        shape = RoundedCornerShape(GoatTokens.CardRadius),
        color = colors.card,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(max = 168.dp)
            .padding(horizontal = 12.dp, vertical = 4.dp),
    ) {
        Column(
            modifier = Modifier
                .verticalScroll(rememberScrollState())
                .padding(6.dp),
        ) {
            suggestions.take(4).forEach { item ->
                Surface(
                    onClick = { onSelect(item) },
                    shape = RoundedCornerShape(10.dp),
                    color = colors.card,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = GoatTokens.MinTouchTarget),
                ) {
                    Column(
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        Text(
                            text = item.title,
                            style = MaterialTheme.typography.labelLarge,
                            color = colors.foreground,
                        )
                        Text(
                            text = item.subtitle,
                            style = MaterialTheme.typography.bodySmall,
                            color = colors.foregroundMuted,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun ThreadComposerBar(
    state: ThreadUiState,
    onDraftChange: (String) -> Unit,
    onSend: () -> Unit,
    onStop: () -> Unit,
    onOpenModelPicker: () -> Unit,
    onOpenAttachPicker: () -> Unit,
    onRemoveAttachment: (String) -> Unit,
) {
    val colors = GoatTheme.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(colors.screen)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (state.attachments.isNotEmpty()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                state.attachments.forEach { attachment ->
                    AttachmentChip(
                        attachment = attachment,
                        onRemove = { onRemoveAttachment(attachment.id) },
                    )
                }
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (state.hasSnapshot && state.availableModels.isNotEmpty()) {
                ComposerModelChip(
                    selection = state.composerSelection,
                    model = state.availableModels.firstOrNull { it.id == state.composerSelection.modelId },
                    onClick = onOpenModelPicker,
                )
            }

            if (state.isOffline) {
                GoatSemanticBadge(
                    label = "Outbox mode",
                    containerColor = colors.warningSurface,
                    contentColor = colors.warning,
                )
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            IconButton(
                onClick = onOpenAttachPicker,
                enabled = state.hasSnapshot && !state.isSending,
                modifier = Modifier.size(GoatTokens.MinTouchTarget),
            ) {
                Icon(
                    imageVector = Icons.Outlined.AttachFile,
                    contentDescription = "Add attachment",
                    tint = if (state.hasSnapshot) colors.foregroundMuted else colors.foregroundTertiary,
                    modifier = Modifier.size(20.dp),
                )
            }

            OutlinedTextField(
                value = state.draftText,
                onValueChange = onDraftChange,
                enabled = state.hasSnapshot,
                placeholder = {
                    Text(
                        when {
                            !state.hasSnapshot -> "Connect a host to message"
                            state.isOffline -> "Queue message for reconnect..."
                            else -> "Message GOAT 2 (@mention, /slash)"
                        },
                    )
                },
                maxLines = 4,
                shape = RoundedCornerShape(GoatTokens.CardRadius),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = colors.focus,
                    unfocusedBorderColor = colors.border,
                    focusedContainerColor = colors.card,
                    unfocusedContainerColor = colors.card,
                    focusedTextColor = colors.foreground,
                    unfocusedTextColor = colors.foreground,
                ),
                modifier = Modifier.weight(1f),
            )

            if (state.isStreaming) {
                Surface(
                    onClick = onStop,
                    shape = RoundedCornerShape(GoatTokens.CardRadius),
                    color = colors.dangerSurface,
                    border = BorderStroke(GoatTokens.BorderWidth, colors.dangerBorder),
                    modifier = Modifier.size(GoatTokens.MinTouchTarget),
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(
                            imageVector = Icons.Rounded.Stop,
                            contentDescription = "Stop run",
                            tint = colors.danger,
                            modifier = Modifier.size(20.dp),
                        )
                    }
                }
            }

            Surface(
                onClick = onSend,
                enabled = state.canSend,
                shape = RoundedCornerShape(GoatTokens.CardRadius),
                color = if (state.canSend) colors.primary else colors.groupedCard,
                modifier = Modifier.size(GoatTokens.MinTouchTarget),
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Rounded.Send,
                        contentDescription = if (state.isOffline) "Queue message" else "Send message",
                        tint = if (state.canSend) colors.onPrimary else colors.foregroundTertiary,
                        modifier = Modifier.size(20.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun AttachmentChip(
    attachment: ComposerAttachment,
    onRemove: () -> Unit,
) {
    val colors = GoatTheme.colors
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = colors.groupedCard,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
    ) {
        Row(
            modifier = Modifier.padding(start = 10.dp, end = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = "${attachment.name} (${attachment.sizeLabel})",
                style = MaterialTheme.typography.labelSmall,
                color = colors.foreground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            IconButton(
                onClick = onRemove,
                modifier = Modifier.size(GoatTokens.MinTouchTarget),
            ) {
                Icon(
                    imageVector = Icons.Outlined.Close,
                    contentDescription = "Remove attachment",
                    tint = colors.foregroundMuted,
                    modifier = Modifier.size(16.dp),
                )
            }
        }
    }
}

/**
 * Composer chip indicators (DESIGN.md §5.1, PHIL-02 "Default Is Silent").
 *
 * The chip shows the model, its effort, a bolt only for Fast (two for Ultrafast) and an infinity
 * glyph only while Persistent is on (it replaces the effort label). Standard and the model's
 * default mode show nothing extra. A non-default mode such as Plan shows its name once.
 */
internal data class ComposerChipIndicators(
    val speedBolts: Int,
    val persistent: Boolean,
    val effortLabel: String?,
    val modeLabel: String?,
)

internal object ComposerModeSemantics {
    private const val STANDARD = "standard"

    fun speedBolts(mode: String): Int = when (mode.trim().lowercase()) {
        "fast" -> 1
        "ultrafast" -> 2
        else -> 0
    }

    fun isPersistent(value: String): Boolean = value.trim().equals("persistent", ignoreCase = true)

    /** True when [mode] is Standard, blank, or the model's own default (its first listed mode). */
    fun isSilentMode(mode: String, model: ComposerModelOption?): Boolean {
        val trimmed = mode.trim()
        if (trimmed.isEmpty() || trimmed.equals(STANDARD, ignoreCase = true)) return true
        val defaultMode = model?.modes?.firstOrNull() ?: return false
        return trimmed.equals(defaultMode.trim(), ignoreCase = true)
    }
}

internal fun composerChipIndicators(
    selection: ComposerSelection,
    model: ComposerModelOption?,
): ComposerChipIndicators {
    val bolts = ComposerModeSemantics.speedBolts(selection.mode)
    val persistent = ComposerModeSemantics.isPersistent(selection.mode) ||
        ComposerModeSemantics.isPersistent(selection.effort)
    val effortLabel = if (persistent) null else selection.effort.trim().takeIf { it.isNotEmpty() }
    val modeLabel = if (bolts > 0 || persistent || ComposerModeSemantics.isSilentMode(selection.mode, model)) {
        null
    } else {
        selection.mode.trim()
    }
    return ComposerChipIndicators(
        speedBolts = bolts,
        persistent = persistent,
        effortLabel = effortLabel,
        modeLabel = modeLabel,
    )
}

internal fun composerChipAccessibilityLabel(
    selection: ComposerSelection,
    indicators: ComposerChipIndicators,
): String = buildList {
    add("Model " + selection.modelLabel)
    when (indicators.speedBolts) {
        1 -> add("Fast")
        2 -> add("Ultrafast")
    }
    if (indicators.persistent) add("Persistent")
    indicators.effortLabel?.let { add("Effort " + it) }
    indicators.modeLabel?.let { add("Mode " + it) }
}.joinToString(", ") + ". Change model and effort"

/** Real provider marks from packages/provider-icons (ICON-PROVIDER-01), or a neutral glyph. */
internal enum class ComposerProviderGlyph { ANTHROPIC, OPENAI, NEUTRAL }

internal fun composerProviderGlyph(provider: String, modelId: String = ""): ComposerProviderGlyph {
    val key = (provider + " " + modelId).lowercase()
    return when {
        "anthropic" in key || "claude" in key -> ComposerProviderGlyph.ANTHROPIC
        "openai" in key || "codex" in key || "gpt" in key -> ComposerProviderGlyph.OPENAI
        else -> ComposerProviderGlyph.NEUTRAL
    }
}

internal object ComposerProviderMarks {
    // Verbatim path data of ClaudeAI and OpenAI in packages/provider-icons/src/Icons.tsx.
    private const val CLAUDE_PATH = "m50.228 170.321 50.357-28.257.843-2.463-.843-1.361h-2.462l-8.426-.518-28.775-.778-24.952-1.037-24.175-1.296-6.092-1.297L0 125.796l.583-3.759 5.12-3.434 7.324.648 16.202 1.101 24.304 1.685 17.629 1.037 26.118 2.722h4.148l.583-1.685-1.426-1.037-1.101-1.037-25.147-17.045-27.22-18.017-14.258-10.37-7.713-5.25-3.888-4.925-1.685-10.758 7-7.713 9.397.649 2.398.648 9.527 7.323 20.35 15.75L94.817 91.9l3.889 3.24 1.555-1.102.195-.777-1.75-2.917-14.453-26.118-15.425-26.572-6.87-11.018-1.814-6.61c-.648-2.723-1.102-4.991-1.102-7.778l7.972-10.823L71.42 0 82.05 1.426l4.472 3.888 6.61 15.101 10.694 23.786 16.591 32.34 4.861 9.592 2.592 8.879.973 2.722h1.685v-1.556l1.36-18.211 2.528-22.36 2.463-28.776.843-8.1 4.018-9.722 7.971-5.25 6.222 2.981 5.12 7.324-.713 4.73-3.046 19.768-5.962 30.98-3.889 20.739h2.268l2.593-2.593 10.499-13.934 17.628-22.036 7.778-8.749 9.073-9.657 5.833-4.601h11.018l8.1 12.055-3.628 12.443-11.342 14.388-9.398 12.184-13.48 18.147-8.426 14.518.778 1.166 2.01-.194 30.46-6.481 16.462-2.982 19.637-3.37 8.88 4.148.971 4.213-3.5 8.62-20.998 5.184-24.628 4.926-36.682 8.685-.454.324.519.648 16.526 1.555 7.065.389h17.304l32.21 2.398 8.426 5.574 5.055 6.805-.843 5.184-12.962 6.611-17.498-4.148-40.83-9.721-14-3.5h-1.944v1.167l11.666 11.406 21.387 19.314 26.767 24.887 1.36 6.157-3.434 4.86-3.63-.518-23.526-17.693-9.073-7.972-20.545-17.304h-1.36v1.814l4.73 6.935 25.017 37.59 1.296 11.536-1.814 3.76-6.481 2.268-7.13-1.297-14.647-20.544-15.1-23.138-12.185-20.739-1.49.843-7.194 77.448-3.37 3.953-7.778 2.981-6.48-4.925-3.436-7.972 3.435-15.749 4.148-20.544 3.37-16.333 3.046-20.285 1.815-6.74-.13-.454-1.49.194-15.295 20.999-23.267 31.433-18.406 19.702-4.407 1.75-7.648-3.954.713-7.064 4.277-6.286 25.47-32.405 15.36-20.092 9.917-11.6-.065-1.686h-.583L44.07 198.125l-12.055 1.555-5.185-4.86.648-7.972 2.463-2.593 20.35-13.999-.064.065Z"
    private const val OPENAI_PATH = "M252.794 108.802C289.191 99.0484 326.265 110.305 351.148 135.135C385.113 126.072 422.85 134.862 449.492 161.505C476.136 188.149 484.925 225.888 475.862 259.85V259.854C500.696 284.735 511.95 321.81 502.198 358.207C492.447 394.602 464.161 421.084 430.215 430.217C421.083 464.162 394.603 492.448 358.206 502.199C321.812 511.951 284.734 500.693 259.852 475.864C225.887 484.927 188.15 476.137 161.507 449.495C134.864 422.851 126.073 385.111 135.136 351.149C110.304 326.266 99.0496 289.192 108.801 252.795C118.552 216.4 146.84 189.918 180.784 180.785C189.917 146.841 216.396 118.553 252.794 108.802ZM374.292 407.145C374.292 411.271 372.092 415.086 368.517 417.148L283.723 466.102C302.487 480.585 327.555 486.459 352.217 479.852C386.997 470.532 410.068 439.312 410.555 405.006V317.717C410.555 315.08 409.125 312.621 406.843 311.303L374.292 292.509V407.145ZM251.868 415.897C248.296 417.959 243.893 417.959 240.317 415.897L155.526 366.942C152.366 390.436 159.811 415.08 177.866 433.136H177.863C203.325 458.594 241.896 462.962 271.85 446.232L347.449 402.586C349.735 401.268 351.148 398.8 351.148 396.163V358.579L251.868 415.897ZM368.602 220.628C366.319 219.309 363.474 219.318 361.191 220.637L328.641 239.431L427.921 296.749C431.496 298.811 433.697 302.627 433.697 306.752V404.661C455.622 395.654 473.244 376.881 479.851 352.218C489.169 317.442 473.668 281.85 444.201 264.274L368.602 220.628ZM177.303 206.34C155.377 215.348 137.756 234.122 131.148 258.783C121.832 293.561 137.331 329.153 166.799 346.727L242.398 390.373C244.68 391.692 247.525 391.684 249.807 390.366L282.357 371.572L183.078 314.253C179.504 312.189 177.303 308.375 177.303 304.251V206.34ZM259.849 279.145V331.858L305.5 358.213L351.15 331.858V279.145L305.5 252.789L259.849 279.145ZM327.276 144.9C308.512 130.418 283.445 124.543 258.782 131.15C224.002 140.471 200.931 171.691 200.445 205.995V293.286C200.445 295.923 201.875 298.381 204.158 299.7L236.707 318.493V203.856C236.707 199.731 238.909 195.916 242.483 193.853L327.276 144.9ZM433.137 177.867C407.675 152.407 369.103 148.038 339.149 164.769L263.55 208.415C261.265 209.734 259.852 212.202 259.852 214.838V252.423L359.132 195.105C362.703 193.041 367.108 193.041 370.682 195.105L455.473 244.06C458.635 220.567 451.189 195.922 433.135 177.867H433.137Z"

    // ClaudeAI keeps its own brand fill, as in packages/provider-icons. Provider marks are one of the
    // DESIGN.md §1.2 item 1 hue exceptions.
    private val ClaudeBrandFill = Color(0xFFD97757)

    val Claude: ImageVector by lazy {
        ImageVector.Builder(
            name = "ProviderClaude",
            defaultWidth = 24.dp,
            defaultHeight = 24.dp,
            viewportWidth = 256f,
            viewportHeight = 257f,
        ).addPath(
            pathData = PathParser().parsePathString(CLAUDE_PATH).toNodes(),
            fill = SolidColor(ClaudeBrandFill),
        ).build()
    }

    /** Drawn in black and tinted with the current ink, like `fill-current` on web. */
    val OpenAi: ImageVector by lazy {
        ImageVector.Builder(
            name = "ProviderOpenAI",
            defaultWidth = 24.dp,
            defaultHeight = 24.dp,
            viewportWidth = 411f,
            viewportHeight = 411f,
        ).addGroup(
            translationX = -100f,
            translationY = -100f,
        ).addPath(
            pathData = PathParser().parsePathString(OPENAI_PATH).toNodes(),
            fill = SolidColor(Color.Black),
            pathFillType = PathFillType.EvenOdd,
        ).clearGroup().build()
    }
}

@Composable
internal fun ComposerProviderMark(
    provider: String,
    modelId: String,
    size: Dp,
    modifier: Modifier = Modifier,
    inkTint: Color = Color.Unspecified,
) {
    val colors = GoatTheme.colors
    // inkTint recolors the monochrome marks on a selected (ink-filled) row; brand marks keep their fill.
    val ink = if (inkTint == Color.Unspecified) colors.foreground else inkTint
    val neutral = if (inkTint == Color.Unspecified) colors.foregroundMuted else inkTint
    when (composerProviderGlyph(provider, modelId)) {
        ComposerProviderGlyph.ANTHROPIC -> Icon(
            imageVector = ComposerProviderMarks.Claude,
            contentDescription = null,
            tint = Color.Unspecified,
            modifier = modifier.size(size),
        )
        ComposerProviderGlyph.OPENAI -> Icon(
            imageVector = ComposerProviderMarks.OpenAi,
            contentDescription = null,
            tint = ink,
            modifier = modifier.size(size),
        )
        ComposerProviderGlyph.NEUTRAL -> Icon(
            imageVector = Icons.Outlined.Hexagon,
            contentDescription = null,
            tint = neutral,
            modifier = modifier.size(size),
        )
    }
}

/**
 * Borderless composer model chip (INV-03, PHIL-04): one fused phrase
 * `[bolt] [provider mark] [model] [effort or infinity]` at a fixed 48dp height.
 */
@Composable
internal fun ComposerModelChip(
    selection: ComposerSelection,
    model: ComposerModelOption?,
    onClick: () -> Unit,
) {
    val colors = GoatTheme.colors
    val indicators = composerChipIndicators(selection, model)
    val description = composerChipAccessibilityLabel(selection, indicators)
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(12.dp),
        color = Color.Transparent,
        contentColor = colors.foreground,
        modifier = Modifier
            .height(GoatTokens.MinTouchTarget)
            .semantics { contentDescription = description },
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            repeat(indicators.speedBolts) {
                Icon(
                    imageVector = Icons.Rounded.Bolt,
                    contentDescription = null,
                    tint = colors.foreground,
                    modifier = Modifier.size(14.dp),
                )
            }
            ComposerProviderMark(
                provider = model?.provider.orEmpty(),
                modelId = selection.modelId,
                size = 16.dp,
            )
            Text(
                text = selection.modelLabel,
                style = MaterialTheme.typography.labelLarge,
                color = colors.foreground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = 168.dp),
            )
            if (indicators.persistent) {
                Icon(
                    imageVector = Icons.Rounded.AllInclusive,
                    contentDescription = null,
                    tint = colors.foregroundMuted,
                    modifier = Modifier.size(16.dp),
                )
            }
            indicators.effortLabel?.let { effort ->
                Text(
                    text = effort,
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                    maxLines = 1,
                )
            }
            indicators.modeLabel?.let { mode ->
                Text(
                    text = mode,
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                    maxLines = 1,
                )
            }
        }
    }
}
