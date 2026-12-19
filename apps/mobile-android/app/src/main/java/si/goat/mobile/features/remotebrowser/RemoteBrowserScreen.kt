package si.goat.mobile.features.remotebrowser

import android.graphics.BitmapFactory
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlin.math.roundToInt
import si.goat.mobile.ui.components.GoatFeedbackBanner
import si.goat.mobile.ui.components.GoatFilterPill
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RemoteBrowserScreen(
    viewModel: RemoteBrowserViewModel,
    onBack: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = GoatTheme.colors
    val title = if (state.control.surface == RemoteBrowserSurface.DESKTOP) "Desktop" else "Browser"

    BackHandler(enabled = onBack != null) { onBack?.invoke() }

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(colors.screen)
            .windowInsetsPadding(WindowInsets.safeDrawing),
    ) {
        RemoteBrowserHeader(title = title, onBack = onBack)
        HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.border)
        if (state.tabs.size > 1) {
            RemoteBrowserTabs(
                tabs = state.tabs,
                selectedTabId = state.selectedTabId,
                onSelect = viewModel::selectTab,
            )
        }
        if (state.canInteract) {
            ControllingBanner()
        }
        RemoteBrowserStage(
            state = state,
            onTap = viewModel::tap,
            onScroll = viewModel::scroll,
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp),
        )
        RemoteBrowserControls(state = state, viewModel = viewModel)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RemoteBrowserHeader(title: String, onBack: (() -> Unit)?) {
    val colors = GoatTheme.colors
    CenterAlignedTopAppBar(
        windowInsets = WindowInsets(0.dp, 0.dp, 0.dp, 0.dp),
        colors = TopAppBarDefaults.centerAlignedTopAppBarColors(
            containerColor = colors.screen,
            titleContentColor = colors.foreground,
            navigationIconContentColor = colors.foreground,
        ),
        title = {
            Text(
                text = title,
                style = MaterialTheme.typography.titleLarge,
                color = colors.foreground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        },
        navigationIcon = {
            if (onBack != null) {
                IconButton(
                    onClick = onBack,
                    modifier = Modifier.size(GoatTokens.MinTouchTarget),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ChevronLeft,
                        contentDescription = "Back",
                        tint = colors.foreground,
                    )
                }
            }
        },
    )
}

@Composable
private fun RemoteBrowserTabs(
    tabs: List<RemoteBrowserTab>,
    selectedTabId: String?,
    onSelect: (String) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        tabs.forEachIndexed { index, tab ->
            GoatFilterPill(
                label = remoteBrowserTabTitle(index),
                selected = tab.tabId == selectedTabId,
                onClick = { onSelect(tab.tabId) },
            )
        }
    }
}

@Composable
private fun ControllingBanner() {
    val colors = GoatTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(colors.card)
            .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "You are controlling",
            modifier = Modifier.weight(1f),
            style = MaterialTheme.typography.labelLarge,
            color = colors.foreground,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = "Tap Release control when done.",
            style = MaterialTheme.typography.bodySmall,
            color = colors.foregroundMuted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
    HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.border)
}

@Composable
private fun RemoteBrowserStage(
    state: RemoteBrowserUiState,
    onTap: (Double, Double, Double, Double) -> Unit,
    onScroll: (Double, Double, Double, Double, Double, Double, Double, Double) -> Unit,
    modifier: Modifier = Modifier,
) {
    val frame = state.frame
    Box(modifier = modifier, contentAlignment = Alignment.Center) {
        if (frame != null && state.unavailableReason == null) {
            RemoteBrowserPicture(frame, state.control.surface, state.showsCursor, onTap, onScroll)
        } else {
            RemoteBrowserCurtain(state)
        }
    }
}

@Composable
private fun RemoteBrowserPicture(
    frame: RemoteBrowserFrame.Image,
    surface: RemoteBrowserSurface,
    showsCursor: Boolean,
    onTap: (Double, Double, Double, Double) -> Unit,
    onScroll: (Double, Double, Double, Double, Double, Double, Double, Double) -> Unit,
) {
    val colors = GoatTheme.colors
    val bitmap = remember(frame) {
        runCatching {
            BitmapFactory.decodeByteArray(frame.bytes, 0, frame.bytes.size)?.asImageBitmap()
        }.getOrNull()
    }
    var layout by remember { mutableStateOf(IntSize.Zero) }
    var dragStart by remember { mutableStateOf(Offset.Zero) }
    var dragPrevious by remember { mutableStateOf(Offset.Zero) }
    val browser = surface == RemoteBrowserSurface.BROWSER
    Box(
        modifier = Modifier
            .fillMaxSize()
            .onSizeChanged { layout = it }
            .pointerInput(layout) {
                detectTapGestures { offset ->
                    onTap(layout.width.toDouble(), layout.height.toDouble(), offset.x.toDouble(), offset.y.toDouble())
                }
            }
            .then(
                if (browser) {
                    Modifier.pointerInput(layout) {
                        detectDragGestures(
                            onDragStart = { offset ->
                                dragStart = offset
                                dragPrevious = offset
                            },
                            onDrag = { change, _ ->
                                val current = change.position
                                onScroll(
                                    layout.width.toDouble(),
                                    layout.height.toDouble(),
                                    dragStart.x.toDouble(),
                                    dragStart.y.toDouble(),
                                    dragPrevious.x.toDouble(),
                                    dragPrevious.y.toDouble(),
                                    current.x.toDouble(),
                                    current.y.toDouble(),
                                )
                                dragPrevious = current
                            },
                        )
                    }
                } else {
                    Modifier
                },
            )
            .semantics { contentDescription = "Remote browser frame" },
    ) {
        if (bitmap != null) {
            Image(
                bitmap = bitmap,
                contentDescription = "Remote browser frame",
                contentScale = ContentScale.Fit,
                modifier = Modifier.fillMaxSize(),
            )
        }
        val cursor = frame.cursor
        if (showsCursor && cursor != null && layout.width > 0 && layout.height > 0) {
            val mediaWidth = frame.width.toDouble().takeIf { frame.width > 0 }
            val mediaHeight = frame.height.toDouble().takeIf { frame.height > 0 }
            val fitted = containFit(layout.width.toDouble(), layout.height.toDouble(), mediaWidth, mediaHeight)
            if (fitted != null) {
                val x = fitted.left + cursor.fx.coerceIn(0.0, 1.0) * fitted.width
                val y = fitted.top + cursor.fy.coerceIn(0.0, 1.0) * fitted.height
                Box(
                    modifier = Modifier
                        .offset { IntOffset(x.roundToInt(), y.roundToInt()) }
                        .size(12.dp)
                        .clip(CircleShape)
                        .background(colors.foreground)
                        .semantics { contentDescription = "Agent cursor" },
                )
            }
        }
    }
}

@Composable
private fun RemoteBrowserCurtain(state: RemoteBrowserUiState) {
    val colors = GoatTheme.colors
    val message = state.unavailableMessage
    if (message == null) {
        CircularProgressIndicator(
            color = colors.foreground,
            strokeWidth = 2.dp,
            modifier = Modifier
                .size(24.dp)
                .semantics { contentDescription = "Loading" },
        )
        return
    }
    Column(
        modifier = Modifier.padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = message,
            style = MaterialTheme.typography.bodyMedium,
            color = colors.foregroundMuted,
        )
        if (state.desktopStopped) {
            Text(
                text = REMOTE_BROWSER_RESUME_ON_DESKTOP,
                style = MaterialTheme.typography.bodySmall,
                color = colors.foregroundMuted,
            )
        }
    }
}

@Composable
private fun RemoteBrowserControls(
    state: RemoteBrowserUiState,
    viewModel: RemoteBrowserViewModel,
) {
    val colors = GoatTheme.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(colors.card)
            .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.border)
        if (state.showsAddressBar) {
            AddressBar(state = state, viewModel = viewModel)
        }
        val errorMessage = state.errorMessage
        if (errorMessage != null) {
            GoatFeedbackBanner(message = errorMessage, isDanger = true)
        }
        val statusNotice = state.statusNotice
        if (statusNotice != null) {
            Text(
                text = statusNotice,
                style = MaterialTheme.typography.bodySmall,
                color = colors.foregroundMuted,
            )
        }
        if (state.showStop) {
            Text(
                text = remoteBrowserStopDisclosure(state.remoteMachineName),
                style = MaterialTheme.typography.bodySmall,
                color = colors.foregroundMuted,
            )
        }
        if (state.browserStopped) {
            Text(
                text = REMOTE_BROWSER_STOPPED_STATUS,
                style = MaterialTheme.typography.bodySmall,
                color = colors.foregroundMuted,
            )
        }
        ControlRow(state = state, viewModel = viewModel)
        if (state.canInteract) {
            TextEntry(state = state, viewModel = viewModel)
        }
    }
}

@Composable
private fun AddressBar(state: RemoteBrowserUiState, viewModel: RemoteBrowserViewModel) {
    val colors = GoatTheme.colors
    val canEdit = state.canInteract && !state.addressOpening
    val canGo = canEdit && state.addressText.trim().isNotEmpty()
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            OutlinedTextField(
                value = state.addressText,
                onValueChange = viewModel::updateAddress,
                enabled = canEdit,
                singleLine = true,
                isError = state.addressError != null,
                label = {
                    Text(
                        text = "Address",
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
                placeholder = {
                    Text(
                        text = "Enter a URL",
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
                textStyle = MaterialTheme.typography.bodyMedium,
                colors = fieldColors(),
                modifier = Modifier.weight(1f),
            )
            Button(
                onClick = viewModel::submitAddress,
                enabled = canGo,
                modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
                colors = ButtonDefaults.buttonColors(
                    containerColor = colors.primary,
                    contentColor = colors.onPrimary,
                    disabledContainerColor = colors.secondarySurface,
                    disabledContentColor = colors.foregroundMuted,
                ),
            ) {
                Text(
                    text = "Go",
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        val addressError = state.addressError
        if (addressError != null) {
            Text(
                text = addressError,
                style = MaterialTheme.typography.bodySmall,
                color = colors.danger,
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ControlRow(state: RemoteBrowserUiState, viewModel: RemoteBrowserViewModel) {
    val colors = GoatTheme.colors
    FlowRow(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (state.control.surface == RemoteBrowserSurface.BROWSER) {
            HistoryButton(Icons.Rounded.ChevronLeft, "Back", state.canInteract, viewModel::goBack)
            HistoryButton(Icons.Rounded.ChevronRight, "Forward", state.canInteract, viewModel::goForward)
            HistoryButton(Icons.Rounded.Refresh, "Reload page", state.canInteract, viewModel::reload)
        }
        if (state.showStop) {
            val label = when {
                state.stopInFlight -> "Stopping..."
                state.control.surface == RemoteBrowserSurface.DESKTOP -> "Stop screen control"
                else -> "Stop browser control"
            }
            Button(
                onClick = viewModel::emergencyStop,
                enabled = !state.stopInFlight,
                modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
                colors = ButtonDefaults.buttonColors(
                    containerColor = colors.danger,
                    contentColor = colors.onPrimary,
                    disabledContainerColor = colors.dangerSurface,
                    disabledContentColor = colors.danger,
                ),
            ) {
                Text(
                    text = label,
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (state.liveAccess != RemoteBrowserLiveAccess.VIEW) {
            val leased = state.hasControlLease
            val label = if (leased) "Release control" else "Take control"
            OutlinedButton(
                onClick = { if (leased) viewModel.releaseControl() else viewModel.takeControl() },
                enabled = if (leased) true else state.canTakeControl,
                modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
            ) {
                Text(
                    text = label,
                    style = MaterialTheme.typography.labelLarge,
                    color = colors.foreground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun HistoryButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    description: String,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val colors = GoatTheme.colors
    IconButton(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.size(GoatTokens.MinTouchTarget),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = description,
            tint = if (enabled) colors.foreground else colors.foregroundMuted,
        )
    }
}

@Composable
private fun TextEntry(state: RemoteBrowserUiState, viewModel: RemoteBrowserViewModel) {
    val colors = GoatTheme.colors
    val placeholder = if (state.control.surface == RemoteBrowserSurface.BROWSER) {
        "Type into the browser..."
    } else {
        "Type text..."
    }
    Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        OutlinedTextField(
            value = state.textDraft,
            onValueChange = viewModel::updateTextDraft,
            singleLine = true,
            placeholder = {
                Text(
                    text = placeholder,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            },
            textStyle = MaterialTheme.typography.bodyMedium,
            colors = fieldColors(),
            modifier = Modifier
                .weight(1f)
                .semantics { contentDescription = placeholder },
        )
        Button(
            onClick = viewModel::sendTextDraft,
            enabled = state.textDraft.isNotEmpty(),
            modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
            colors = ButtonDefaults.buttonColors(
                containerColor = colors.primary,
                contentColor = colors.onPrimary,
                disabledContainerColor = colors.secondarySurface,
                disabledContentColor = colors.foregroundMuted,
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
}

@Composable
private fun fieldColors(): androidx.compose.material3.TextFieldColors {
    val c = GoatTheme.colors
    return OutlinedTextFieldDefaults.colors(
        focusedBorderColor = c.focus, unfocusedBorderColor = c.border, disabledBorderColor = c.border,
        errorBorderColor = c.danger, focusedLabelColor = c.foreground, unfocusedLabelColor = c.foregroundMuted,
        disabledLabelColor = c.foregroundMuted, errorLabelColor = c.danger, cursorColor = c.foreground,
        focusedTextColor = c.foreground, unfocusedTextColor = c.foreground, disabledTextColor = c.foregroundMuted,
        focusedPlaceholderColor = c.foregroundMuted, unfocusedPlaceholderColor = c.foregroundMuted,
        disabledPlaceholderColor = c.foregroundMuted,
    )
}
