package si.goat.mobile.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import si.goat.mobile.ui.theme.GoatComposerStyle
import si.goat.mobile.ui.theme.GoatLayout
import si.goat.mobile.ui.theme.GoatRadius
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatType
import si.goat.mobile.ui.theme.icon
import si.goat.mobile.ui.theme.iconMuted

private val ExpandedFieldHorizontalPadding = 14.dp
// ComposerCapsuleLayout top pad: 6pt with staged attachments, else 10pt (ThreadComposerComponents.swift:243).
private val ExpandedFieldTopPaddingWithAccessory = 6.dp
private val ExpandedFieldTopPaddingDefault = 10.dp

// The compact rail never takes the editor's last 80dp (ThreadComposerComponents.swift:233).
private val CompactMinEditorWidth = 80.dp
private val ExpandedFieldBottomGap = 4.dp
private val ComposerFieldVerticalPadding = 8.dp
private val SendArrowIconSize = 18.dp

// iOS attach glyph: .system(size: 20) (ThreadComposerComponents.swift:529).
private val AttachIconSize = 20.dp

/**
 * Floating composer capsule mirroring the native iOS composer bar in both 1-row compact and 2-row
 * expanded layouts.
 *
 * Mirrors `ComposerCapsuleStyle` (`ThreadComposerComponents.swift:153-200`), `composerCapsule`
 * (`ThreadComposerComponents.swift:464-499`), and `ComposerCapsuleLayout`
 * (`ThreadComposerComponents.swift:215-335`):
 * - Keeps `GoatRadius.ComposerCompact` (27dp) in both compact and expanded modes (`:186`, `:466`).
 * - Surface `GoatComposerStyle.surface(colors)` (`groupedCard` in dark, `card` in light, `:183`).
 * - 1dp `colors.border` at `BorderAlphaDark` / `BorderAlphaLight` (`:189`, `:488-492`).
 * - Outside drop shadow via [goatDropShadow] matching `:190-192`, `:493-498`.
 * - Vertical padding `GoatLayout.ComposerVerticalPadding` (2dp, `:155`, `:484`).
 * - Single-identity [Layout] repositions `[leading, field, trailing]` between compact 1-row
 *   (vertically centered, min height 48dp) and expanded 2-row (field on top with 14dp horizontal
 *   padding, `[leading, Spacer, trailing]` below) without remounting [field] or dropping IME focus.
 *
 * Android deviation: enforces Android's 48dp row floor (`GoatLayout.MinTouchTarget`, iOS uses 44pt
 * at `GoatTokens.swift:208`), uses [goatDropShadow] for outside-only shadow rendering, and keeps
 * layout direction RTL-aware via `placeRelative`.
 */
@Composable
fun GoatComposerCapsule(
    modifier: Modifier = Modifier,
    expanded: Boolean = false,
    leading: @Composable () -> Unit,
    field: @Composable () -> Unit,
    trailing: @Composable () -> Unit,
    accessory: (@Composable () -> Unit)? = null,
) {
    val colors = GoatTheme.colors
    val shape = RoundedCornerShape(GoatRadius.ComposerCompact)
    val surface = GoatComposerStyle.surface(colors)
    val borderAlpha = if (colors.isDark) {
        GoatComposerStyle.BorderAlphaDark
    } else {
        GoatComposerStyle.BorderAlphaLight
    }
    val shadowAlpha = if (colors.isDark) {
        GoatComposerStyle.ShadowAlphaDark
    } else {
        GoatComposerStyle.ShadowAlphaLight
    }
    val shadowRadius = if (colors.isDark) {
        GoatComposerStyle.ShadowRadiusDark
    } else {
        GoatComposerStyle.ShadowRadiusLight
    }

    Column(
        modifier = modifier
            .goatDropShadow(
                shape = shape,
                color = Color.Black.copy(alpha = shadowAlpha),
                radius = shadowRadius,
                offsetY = GoatComposerStyle.ShadowOffsetY,
            )
            .clip(shape)
            .background(surface, shape)
            .border(
                width = GoatLayout.BorderWidth,
                color = colors.border.copy(alpha = borderAlpha),
                shape = shape,
            )
            .padding(vertical = GoatLayout.ComposerVerticalPadding),
    ) {
        CompositionLocalProvider(LocalContentColor provides colors.foreground) {
            if (accessory != null) {
                accessory()
            }
            ComposerCapsuleLayout(
                expanded = expanded,
                hasAccessory = accessory != null,
                leading = leading,
                field = field,
                trailing = trailing,
            )
        }
    }
}

@Composable
private fun ComposerCapsuleLayout(
    expanded: Boolean,
    hasAccessory: Boolean,
    leading: @Composable () -> Unit,
    field: @Composable () -> Unit,
    trailing: @Composable () -> Unit,
) {
    Layout(
        content = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                leading()
            }
            Box(contentAlignment = Alignment.CenterStart) {
                field()
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                trailing()
            }
        },
    ) { measurables, constraints ->
        val leadingMeasurable = measurables[0]
        val fieldMeasurable = measurables[1]
        val trailingMeasurable = measurables[2]

        val rowMinHeightPx = GoatLayout.MinTouchTarget.roundToPx()
        val hasBoundedWidth = constraints.hasBoundedWidth

        if (!expanded) {
            val looseConstraints = constraints.copy(minWidth = 0, minHeight = 0)
            val leadingPlaceable = leadingMeasurable.measure(looseConstraints)
            val trailingMaxWidth = if (hasBoundedWidth) {
                (constraints.maxWidth - leadingPlaceable.width - CompactMinEditorWidth.roundToPx())
                    .coerceAtLeast(0)
            } else {
                Constraints.Infinity
            }
            val trailingPlaceable = trailingMeasurable.measure(
                looseConstraints.copy(maxWidth = trailingMaxWidth),
            )
            val fieldMaxWidth = if (hasBoundedWidth) {
                (constraints.maxWidth - leadingPlaceable.width - trailingPlaceable.width)
                    .coerceAtLeast(0)
            } else {
                Constraints.Infinity
            }
            val fieldMinWidth = if (hasBoundedWidth) fieldMaxWidth else 0
            val fieldPlaceable = fieldMeasurable.measure(
                looseConstraints.copy(minWidth = fieldMinWidth, maxWidth = fieldMaxWidth),
            )

            val width = if (hasBoundedWidth) {
                constraints.maxWidth
            } else {
                (leadingPlaceable.width + fieldPlaceable.width + trailingPlaceable.width)
                    .coerceIn(constraints.minWidth, constraints.maxWidth)
            }
            val height = maxOf(
                rowMinHeightPx,
                leadingPlaceable.height,
                fieldPlaceable.height,
                trailingPlaceable.height,
            ).coerceIn(constraints.minHeight, constraints.maxHeight)

            layout(width, height) {
                leadingPlaceable.placeRelative(
                    x = 0,
                    y = (height - leadingPlaceable.height) / 2,
                )
                fieldPlaceable.placeRelative(
                    x = leadingPlaceable.width,
                    y = (height - fieldPlaceable.height) / 2,
                )
                val trailingX = (width - trailingPlaceable.width)
                    .coerceAtLeast(leadingPlaceable.width + fieldPlaceable.width)
                trailingPlaceable.placeRelative(
                    x = trailingX,
                    y = (height - trailingPlaceable.height) / 2,
                )
            }
        } else {
            val looseConstraints = constraints.copy(minWidth = 0, minHeight = 0)
            val horizontalPadPx = ExpandedFieldHorizontalPadding.roundToPx()
            val topPadPx = if (hasAccessory) {
                ExpandedFieldTopPaddingWithAccessory.roundToPx()
            } else {
                ExpandedFieldTopPaddingDefault.roundToPx()
            }
            val gapPx = ExpandedFieldBottomGap.roundToPx()

            val leadingPlaceable = leadingMeasurable.measure(looseConstraints)
            val trailingMaxWidth = if (hasBoundedWidth) {
                (constraints.maxWidth - leadingPlaceable.width).coerceAtLeast(0)
            } else {
                Constraints.Infinity
            }
            val trailingPlaceable = trailingMeasurable.measure(
                looseConstraints.copy(maxWidth = trailingMaxWidth),
            )
            val railHeight = maxOf(rowMinHeightPx, leadingPlaceable.height, trailingPlaceable.height)

            val fieldMaxWidth = if (hasBoundedWidth) {
                (constraints.maxWidth - horizontalPadPx * 2).coerceAtLeast(0)
            } else {
                Constraints.Infinity
            }
            val fieldMinWidth = if (hasBoundedWidth) fieldMaxWidth else 0
            // Under a bounded height (keyboard open, short window) the editor scrolls inside what is
            // left after the rail, so the attach and send buttons always stay on screen.
            val fieldMaxHeight = if (constraints.hasBoundedHeight) {
                (constraints.maxHeight - topPadPx - gapPx - railHeight).coerceAtLeast(0)
            } else {
                Constraints.Infinity
            }
            val fieldPlaceable = fieldMeasurable.measure(
                looseConstraints.copy(
                    minWidth = fieldMinWidth,
                    maxWidth = fieldMaxWidth,
                    maxHeight = fieldMaxHeight,
                ),
            )

            val bottomRowHeight = railHeight
            val width = if (hasBoundedWidth) {
                constraints.maxWidth
            } else {
                maxOf(
                    fieldPlaceable.width + horizontalPadPx * 2,
                    leadingPlaceable.width + trailingPlaceable.width,
                ).coerceIn(constraints.minWidth, constraints.maxWidth)
            }
            val height = (topPadPx + fieldPlaceable.height + gapPx + bottomRowHeight)
                .coerceIn(constraints.minHeight, constraints.maxHeight)

            layout(width, height) {
                fieldPlaceable.placeRelative(
                    x = horizontalPadPx,
                    y = topPadPx,
                )
                val bottomRowTop = topPadPx + fieldPlaceable.height + gapPx
                leadingPlaceable.placeRelative(
                    x = 0,
                    y = bottomRowTop + (bottomRowHeight - leadingPlaceable.height) / 2,
                )
                val trailingX = (width - trailingPlaceable.width)
                    .coerceAtLeast(leadingPlaceable.width)
                trailingPlaceable.placeRelative(
                    x = trailingX,
                    y = bottomRowTop + (bottomRowHeight - trailingPlaceable.height) / 2,
                )
            }
        }
    }
}

/**
 * Plain attach ("+") button for the leading slot of [GoatComposerCapsule].
 *
 * Mirrors iOS `attachmentButton` (`ThreadComposerComponents.swift:524-539`): a 20dp plus glyph
 * in `colors.icon` with no fill or border, framed by the minimum touch target and labelled
 * "Add attachment". Android deviation: 48dp target (iOS 44pt) with a circular platform ripple.
 */
@Composable
fun GoatComposerAttachButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    contentDescription: String = "Add attachment",
    enabled: Boolean = true,
) {
    val colors = GoatTheme.colors
    Box(
        modifier = modifier
            .size(GoatLayout.MinTouchTarget)
            .clip(CircleShape)
            .semantics { this.contentDescription = contentDescription }
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = Icons.Rounded.Add,
            contentDescription = null,
            tint = if (enabled) colors.icon else colors.iconMuted,
            modifier = Modifier.size(AttachIconSize),
        )
    }
}

/**
 * Monochrome circular Send / Stop primary action button for [GoatComposerCapsule].
 *
 * Mirrors `trailingActionButton` (`ThreadComposerComponents.swift:556-623`) and
 * `ComposerCapsuleStyle` (`ThreadComposerComponents.swift:156-158`, `:193-200`):
 * - 32dp circular fill (`GoatLayout.ComposerActionCircle`, `:156`).
 * - Idle: opaque `colors.primary` fill when [canSend] else opaque `colors.iconMuted` (never
 *   alpha-faded, preserving >= 3:1 disabled contrast, `:193-196`, `:204-211`) with an upward arrow
 *   in `colors.onPrimary` (`:607-611`).
 * - Stop shows only while [isRunning] with nothing to send (`:556`); a sendable draft sends even
 *   while a run streams.
 * - Stop: `colors.primary` fill (or `colors.iconMuted` while [stopPending] disables taps,
 *   `:564-566`, `:588`) with an 11dp rounded (2.5dp) `colors.onPrimary` stop square (`:157-158`,
 *   `:571-579`).
 *
 * Android deviation: expands the touch target to Android's 48dp minimum
 * (`GoatLayout.MinTouchTarget`, iOS uses 44pt at `GoatTokens.swift:208`), uses platform ripple
 * press feedback instead of SwiftUI `OpaqueComposerActionButtonStyle` opacity, and exposes
 * TalkBack `Role.Button` with [sendContentDescription] / [stopContentDescription] on the clickable
 * node.
 */
@Composable
fun GoatComposerSendButton(
    canSend: Boolean,
    isRunning: Boolean,
    onSend: () -> Unit,
    onStop: () -> Unit,
    modifier: Modifier = Modifier,
    sendContentDescription: String = "Send message",
    stopContentDescription: String = "Stop run",
    stopPending: Boolean = false,
) {
    val colors = GoatTheme.colors
    // A sendable draft always sends, even while a run streams; Stop shows only when there is
    // nothing to send (ThreadComposerComponents.swift:556).
    val showsStop = isRunning && !canSend
    val enabled = if (showsStop) !stopPending else canSend
    val description = if (showsStop) stopContentDescription else sendContentDescription
    val fill = when {
        showsStop -> if (stopPending) colors.iconMuted else colors.primary
        canSend -> colors.primary
        else -> colors.iconMuted
    }

    Box(
        modifier = modifier
            .sizeIn(
                minWidth = GoatLayout.MinTouchTarget,
                minHeight = GoatLayout.MinTouchTarget,
            )
            .clip(CircleShape)
            .semantics { contentDescription = description }
            .clickable(
                enabled = enabled,
                role = Role.Button,
                onClickLabel = description,
                onClick = if (showsStop) onStop else onSend,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(GoatLayout.ComposerActionCircle)
                .clip(CircleShape)
                .background(fill),
            contentAlignment = Alignment.Center,
        ) {
            if (showsStop) {
                Box(
                    modifier = Modifier
                        .size(GoatLayout.ComposerStopSquare)
                        .clip(RoundedCornerShape(GoatLayout.ComposerStopSquareRadius))
                        .background(colors.onPrimary),
                )
            } else {
                Icon(
                    imageVector = Icons.Rounded.ArrowUpward,
                    contentDescription = null,
                    tint = colors.onPrimary,
                    modifier = Modifier.size(SendArrowIconSize),
                )
            }
        }
    }
}

/**
 * Plain multiline composer text input for the `field` slot of [GoatComposerCapsule].
 *
 * Mirrors `plainComposerField` (`ThreadComposerComponents.swift:501-522`): `GoatType.Input`
 * (16sp regular, `:510`) in `colors.foreground` (`:511`), cursor tint `colors.focus` (`:512`),
 * placeholder in `colors.iconMuted` (`:505`), 8dp vertical padding (`:513`), default 6-line cap
 * (`:509`), and TalkBack `contentDescription = placeholder` (`:521`).
 *
 * Android deviation: uses Compose Foundation [BasicTextField] on the platform font instead of
 * SwiftUI `TextField(.plain)` and keeps the 8dp vertical padding inside `decorationBox` so the
 * entire padded area focuses the editor on tap, with a 48dp minimum height for the touch target.
 */
@Composable
fun GoatComposerFieldText(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    maxLines: Int = 6,
    enabled: Boolean = true,
) {
    val colors = GoatTheme.colors
    val textStyle = GoatType.Input.copy(
        color = if (enabled) colors.foreground else colors.iconMuted,
    )

    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = GoatLayout.MinTouchTarget)
            .semantics { contentDescription = placeholder },
        enabled = enabled,
        textStyle = textStyle,
        maxLines = maxLines.coerceAtLeast(1),
        cursorBrush = SolidColor(colors.focus),
        decorationBox = { innerTextField ->
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = ComposerFieldVerticalPadding),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (value.isEmpty()) {
                    Text(
                        text = placeholder,
                        style = GoatType.Input,
                        color = colors.iconMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                innerTextField()
            }
        },
    )
}
