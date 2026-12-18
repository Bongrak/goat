package si.goat.mobile.features.voiceinput

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

private val VoiceMeterHeight = 32.dp

/**
 * Composer dictation controls.
 * Labels follow ComposerDictationControl.tsx: mic "Start dictation", or
 * "Open microphone settings" when the error action is SETTINGS (cancel, then
 * ACTION_APPLICATION_DETAILS_SETTINGS). Cancel is "Cancel dictation".
 * Confirm is "Finish dictation" when it can commit, otherwise the status label.
 */
@Composable
fun VoiceInputBar(
    viewModel: VoiceInputViewModel,
    onSend: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val state by viewModel.state.collectAsState()
    val presentation = voicePresentation(state)
    val colors = GoatTheme.colors
    val context = LocalContext.current
    val openSettings = state.phase == VoicePhase.ERROR && state.errorAction == VoiceErrorAction.SETTINGS
    Row(
        modifier = modifier.fillMaxWidth().heightIn(min = GoatTokens.MinTouchTarget),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(GoatTokens.HeaderActionGap),
    ) {
        if (presentation.showCancel) {
            DictationIconButton(
                onClick = viewModel::cancel,
                icon = Icons.Rounded.Close,
                contentDescription = "Cancel dictation",
                tint = colors.foregroundMuted,
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            val status = presentation.status
            if (status != null) {
                Text(
                    text = status,
                    style = MaterialTheme.typography.bodySmall,
                    color = if (state.phase == VoicePhase.ERROR) colors.danger else colors.foregroundMuted,
                    maxLines = if (state.phase == VoicePhase.ERROR) 2 else 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                )
            }
            if (state.phase == VoicePhase.RECORDING) {
                VoiceLevelMeter(level = state.level)
            }
        }
        if (state.phase == VoicePhase.ERROR) {
            DictationIconButton(
                onClick = viewModel::cancel,
                icon = Icons.Rounded.Close,
                contentDescription = "Dismiss voice input error",
                tint = colors.foregroundMuted,
            )
        }
        if (presentation.showSend && onSend != null) {
            FilledTonalButton(
                onClick = onSend,
                modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
                colors = ButtonDefaults.filledTonalButtonColors(
                    containerColor = colors.secondarySurface,
                    contentColor = colors.foreground,
                ),
            ) {
                Text(
                    text = "Send",
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (presentation.showMic) {
            DictationIconButton(
                onClick = {
                    if (openSettings) {
                        viewModel.cancel()
                        openApplicationDetailsSettings(context)
                    } else {
                        viewModel.start()
                    }
                },
                icon = Icons.Rounded.Mic,
                contentDescription = if (openSettings) "Open microphone settings" else "Start dictation",
                tint = colors.foreground,
            )
        }
        if (presentation.showConfirm) {
            val confirmLabel = if (presentation.confirmEnabled) {
                "Finish dictation"
            } else {
                presentation.status ?: "Preparing voice input"
            }
            DictationIconButton(
                onClick = viewModel::stopAndCommit,
                icon = Icons.Rounded.Check,
                contentDescription = confirmLabel,
                tint = colors.foreground,
                enabled = presentation.confirmEnabled,
            )
        }
    }
}

@Composable
private fun DictationIconButton(
    onClick: () -> Unit,
    icon: ImageVector,
    contentDescription: String,
    tint: Color,
    enabled: Boolean = true,
) {
    IconButton(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.size(GoatTokens.MinTouchTarget),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = contentDescription,
            tint = if (enabled) tint else tint.copy(alpha = 0.38f),
        )
    }
}

@Composable
private fun VoiceLevelMeter(level: Double, modifier: Modifier = Modifier) {
    val color = GoatTheme.colors.foregroundMuted
    var samples by remember { mutableStateOf(FloatArray(VOICE_WAVEFORM_SAMPLES)) }
    LaunchedEffect(level) {
        val next = FloatArray(VOICE_WAVEFORM_SAMPLES)
        samples.copyInto(next, destinationOffset = 0, startIndex = 1, endIndex = samples.size)
        next[next.lastIndex] = level.toFloat().coerceIn(0f, 1f)
        samples = next
    }
    Canvas(
        modifier
            .fillMaxWidth()
            .height(VoiceMeterHeight)
            .clearAndSetSemantics { },
    ) {
        val count = samples.size
        val gap = 1.dp.toPx()
        val barWidth = ((size.width - gap * (count - 1)) / count).coerceAtLeast(1f)
        val minHeight = 2.dp.toPx()
        for (index in samples.indices) {
            val sample = samples[index]
            val barHeight = minHeight + sample * (size.height - minHeight)
            val left = index * (barWidth + gap)
            drawRoundRect(
                color = color.copy(alpha = 0.22f + sample * 0.78f),
                topLeft = Offset(left, (size.height - barHeight) / 2f),
                size = Size(barWidth, barHeight),
                cornerRadius = CornerRadius(barWidth / 2f, barWidth / 2f),
            )
        }
    }
}

private fun openApplicationDetailsSettings(context: Context) {
    val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
        data = Uri.fromParts("package", context.packageName, null)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    context.startActivity(intent)
}
