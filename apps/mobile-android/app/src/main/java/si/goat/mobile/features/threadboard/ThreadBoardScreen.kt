package si.goat.mobile.features.threadboard

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import si.goat.mobile.ui.components.GoatFeedbackBanner
import si.goat.mobile.ui.components.GoatFilterPill
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ThreadBoardSheet(
    viewModel: ThreadBoardViewModel,
    onDismiss: () -> Unit,
    onOpenEvent: (Long) -> Unit = {},
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = modifier,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = false),
        containerColor = colors.screen,
        sheetMaxWidth = 880.dp,
    ) {
        BoxWithConstraints {
            val wide = maxWidth >= GoatTokens.MediumBreakpoint + 100.dp
            Column(Modifier.fillMaxWidth().height(maxHeight * if (wide) 0.85f else 0.62f).imePadding()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(start = GoatTokens.HeaderEdgePadding),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("Board", modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = colors.foreground)
                    IconButton(onClick = onDismiss, modifier = Modifier.size(GoatTokens.MinTouchTarget)) {
                        Icon(Icons.Rounded.Close, contentDescription = "Close board", tint = colors.foreground)
                    }
                }
                ThreadBoardBody(viewModel, onOpenEvent, wide, Modifier.weight(1f))
            }
        }
    }
}

@Composable
internal fun ThreadBoardBody(
    viewModel: ThreadBoardViewModel,
    onOpenEvent: (Long) -> Unit,
    wide: Boolean,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    Column(modifier.fillMaxWidth()) {
        state.errorMessage?.let { error ->
            GoatFeedbackBanner(message = error, isDanger = true, modifier = Modifier.padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp))
        }
        if (wide) {
            Row(Modifier.weight(1f)) {
                BoardOverview(state, viewModel, onOpenEvent, Modifier.weight(1f))
                BoardTimeline(state, onOpenEvent, Modifier.weight(1f))
            }
            BoardComposer(state, viewModel)
        } else {
            Column(Modifier.weight(1f)) {
                Column(Modifier.weight(1f)) {
                    BoardOverview(state, viewModel, onOpenEvent, Modifier.weight(1f))
                    BoardComposer(state, viewModel)
                }
                BoardTimeline(state, onOpenEvent, Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun BoardOverview(state: ThreadBoardUiState, viewModel: ThreadBoardViewModel, onOpenEvent: (Long) -> Unit, modifier: Modifier) {
    LazyColumn(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { NeedsYouSection(state, onOpenEvent, viewModel::resolve, viewModel::clearAllStale) }
        if (state.channels.isNotEmpty()) item { ChannelRow(state, viewModel::selectChannel) }
    }
}

@Composable
private fun BoardTimeline(state: ThreadBoardUiState, onOpenEvent: (Long) -> Unit, modifier: Modifier) {
    val colors = GoatTheme.colors
    LazyColumn(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { Text("Activity", style = MaterialTheme.typography.labelMedium, color = colors.foregroundMuted, modifier = Modifier.padding(horizontal = GoatTokens.HeaderEdgePadding)) }
        if (state.timeline.isEmpty() && state.channel != BOARD_CHANNEL_ALL) item {
            Text("No updates in #" + state.channel + ". Select All to see other channels.", style = MaterialTheme.typography.bodyMedium, color = colors.foregroundMuted, modifier = Modifier.padding(horizontal = GoatTokens.HeaderEdgePadding))
        }
        items(state.timeline, key = { it.eventId }) { event -> TimelineRow(event, onOpenEvent) }
    }
}

@Composable
private fun BoardComposer(state: ThreadBoardUiState, viewModel: ThreadBoardViewModel) {
    QuickSteer(state = state, viewModel = viewModel)
}

@Composable
private fun NeedsYouSection(
    state: ThreadBoardUiState,
    onOpenEvent: (Long) -> Unit,
    onResolve: (String) -> Unit,
    onClearStale: () -> Unit,
) {
    val colors = GoatTheme.colors
    var staleOpen by remember { mutableStateOf(false) }
    val clearing = state.staleAttention.any { it.rootEventId in state.resolvingRoots }
    Surface(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = GoatTokens.HeaderEdgePadding),
        shape = RoundedCornerShape(GoatTokens.CardRadius),
        color = colors.card,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = "Needs you",
                style = MaterialTheme.typography.labelMedium,
                color = colors.foregroundMuted,
            )
            if (state.liveAttention.isEmpty()) {
                Text(
                    text = "Nothing needs your attention.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.foregroundMuted,
                )
            } else {
                state.liveAttention.forEach { item ->
                    AttentionRow(
                        item = item,
                        badge = null,
                        canWrite = state.canWrite,
                        resolving = item.rootEventId in state.resolvingRoots,
                        onOpenEvent = onOpenEvent,
                        onResolve = { onResolve(item.rootEventId) },
                    )
                }
            }
            if (state.staleAttention.isNotEmpty()) {
                HorizontalDivider(color = colors.divider)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = boardStaleHeader(state.staleAttention.size),
                        style = MaterialTheme.typography.bodySmall,
                        color = colors.foregroundMuted,
                        modifier = Modifier
                            .weight(1f)
                            .heightIn(min = GoatTokens.MinTouchTarget)
                            .clickable(role = Role.Button) { staleOpen = !staleOpen }
                            .semantics { contentDescription = boardStaleHeader(state.staleAttention.size) },
                        )
                    if (state.canWrite) {
                        BoardActionButton(
                            label = if (clearing) "Resolving…" else "Clear all",
                            enabled = !clearing,
                            onClick = onClearStale,
                        )
                    }
                }
                if (staleOpen) {
                    state.staleAttention.forEach { item ->
                        AttentionRow(
                            item = item,
                            badge = boardStaleBadge(item, state.events, state.memberships),
                            canWrite = state.canWrite,
                            resolving = item.rootEventId in state.resolvingRoots,
                            onOpenEvent = onOpenEvent,
                            onResolve = { onResolve(item.rootEventId) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AttentionRow(
    item: BoardAttentionItem,
    badge: String?,
    canWrite: Boolean,
    resolving: Boolean,
    onOpenEvent: (Long) -> Unit,
    onResolve: () -> Unit,
) {
    val colors = GoatTheme.colors
    val latest = item.entries.lastOrNull()
    val seq = latest?.seq ?: item.latestSeq
    val body = latest?.text?.takeIf { it.isNotEmpty() } ?: "This update is unavailable."
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = attentionKindLabel(item.highest),
                style = MaterialTheme.typography.labelMedium,
                color = attentionKindColor(item.highest),
                maxLines = 1,
            )
            if (badge != null) {
                Text(
                    text = badge,
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                    maxLines = 1,
                )
            }
        }
        Text(
            text = body,
            style = MaterialTheme.typography.bodyMedium,
            color = if (badge == null) colors.foreground else colors.foregroundMuted,
            maxLines = 4,
            overflow = TextOverflow.Ellipsis,
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            BoardActionButton(
                label = "Go to #" + seq,
                enabled = true,
                onClick = { onOpenEvent(seq) },
            )
            if (canWrite) {
                BoardActionButton(
                    label = if (resolving) "Resolving…" else "Resolve",
                    enabled = !resolving,
                    onClick = onResolve,
                )
            }
        }
    }
}

@Composable
private fun ChannelRow(state: ThreadBoardUiState, onSelect: (String) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = GoatTokens.HeaderEdgePadding),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        state.channels.forEach { name ->
            GoatFilterPill(
                label = if (name == BOARD_CHANNEL_ALL) "All" else "#" + name,
                selected = state.channel == name,
                onClick = { onSelect(name) },
            )
        }
    }
}

@Composable
private fun TimelineRow(event: BoardEvent, onOpenEvent: (Long) -> Unit) {
    val colors = GoatTheme.colors
    val jump = "Go to #" + event.seq
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = GoatTokens.MinTouchTarget)
            .clickable(role = Role.Button, onClick = { onOpenEvent(event.seq) })
            .semantics { contentDescription = jump }
            .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = "#" + event.seq,
                style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = GoatTokens.TabularFontFeature),
                color = colors.foreground,
            )
            val channel = event.channel
            if (channel != null && channel != BOARD_CHANNEL_MAIN) {
                Text(
                    text = "#" + channel,
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                    maxLines = 1,
                )
            }
        }
        Text(
            text = event.text.ifEmpty { "This update is unavailable." },
            style = MaterialTheme.typography.bodyMedium,
            color = colors.foreground,
            maxLines = 4,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** Quick steer, MobileBoardSteer.tsx:93-185: recipient chips, per-member draft, Send, Hold/Resume, Try again. */
@Composable
private fun QuickSteer(state: ThreadBoardUiState, viewModel: ThreadBoardViewModel) {
    val colors = GoatTheme.colors
    val recipientId = steerRecipientId(state.recipient)
    HorizontalDivider(color = colors.divider)
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(BOARD_STEER_TITLE, style = MaterialTheme.typography.labelMedium, color = colors.foregroundMuted)
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            state.activeMemberIds.forEach { memberId ->
                GoatFilterPill(
                    label = state.memberName(memberId),
                    selected = state.selectedMemberId == memberId,
                    onClick = { viewModel.selectMember(memberId) },
                )
            }
        }
        state.departedNotice?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = colors.foregroundMuted,
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            val guidance = "Send guidance to " + (recipientId?.let(state::memberName) ?: "")
            OutlinedTextField(
                value = state.draft,
                onValueChange = viewModel::updateDraft,
                enabled = state.canWrite && recipientId != null,
                modifier = Modifier.weight(1f).heightIn(min = GoatTokens.MinTouchTarget)
                    .semantics { contentDescription = guidance },
                placeholder = {
                    Text("What should change?", color = colors.foregroundTertiary,
                        style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                },
                textStyle = MaterialTheme.typography.bodyLarge.copy(color = colors.foreground),
                minLines = 1,
                maxLines = 4,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                keyboardActions = KeyboardActions(onSend = { viewModel.post() }),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = colors.focus,
                    unfocusedBorderColor = colors.border,
                    focusedContainerColor = colors.card,
                    unfocusedContainerColor = colors.card,
                    focusedTextColor = colors.foreground,
                    unfocusedTextColor = colors.foreground,
                    disabledTextColor = colors.foregroundMuted,
                    disabledBorderColor = colors.border,
                    cursorColor = colors.foreground,
                ),
            )
            TextButton(
                onClick = { viewModel.post() },
                enabled = state.canSend,
                modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
            ) {
                Text(if (state.sending) "Sending..." else "Send", style = MaterialTheme.typography.labelLarge,
                    color = if (state.canSend) colors.foreground else colors.foregroundTertiary)
            }
        }
        BoardActionButton(label = if (state.steer.held) "Resume" else "Hold", enabled = true, onClick = viewModel::toggleHold)
        if (state.steer.held) {
            Text(BOARD_STEER_HELD_NOTICE, style = MaterialTheme.typography.bodySmall, color = colors.foregroundMuted)
        }
        if (state.showsTryAgain) {
            TextButton(onClick = viewModel::retry, enabled = state.canWrite && !state.steer.held,
                modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget)) {
                Text("Try again", style = MaterialTheme.typography.labelLarge, color = colors.foreground)
            }
        }
    }
}

@Composable
private fun BoardActionButton(label: String, enabled: Boolean, onClick: () -> Unit) {
    val colors = GoatTheme.colors
    OutlinedButton(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget).semantics { contentDescription = label },
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
    ) {
        Text(text = label, style = MaterialTheme.typography.labelMedium, color = colors.foreground)
    }
}

private fun attentionKindLabel(kind: BoardAttentionKind): String = when (kind) {
    BoardAttentionKind.EMERGENCY -> "Emergency"
    BoardAttentionKind.BLOCKED -> "Blocked"
    BoardAttentionKind.URGENT -> "Urgent"
    BoardAttentionKind.ASK -> "Question"
}

@Composable
private fun attentionKindColor(kind: BoardAttentionKind): Color {
    val colors = GoatTheme.colors
    return when (kind) {
        BoardAttentionKind.EMERGENCY -> colors.danger
        BoardAttentionKind.BLOCKED -> colors.warning
        BoardAttentionKind.URGENT -> colors.attention
        BoardAttentionKind.ASK -> colors.foreground
    }
}
