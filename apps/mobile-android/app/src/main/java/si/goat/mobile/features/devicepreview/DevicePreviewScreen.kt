package si.goat.mobile.features.devicepreview

import android.graphics.BitmapFactory
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import si.goat.mobile.ui.components.GoatFeedbackBanner
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DevicePreviewScreen(
    viewModel: DevicePreviewViewModel,
    onClose: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val lifecycleOwner = LocalLifecycleOwner.current
    val colors = GoatTheme.colors

    DisposableEffect(lifecycleOwner, viewModel) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> {
                    viewModel.setFocused(true)
                    viewModel.setForeground(true)
                }
                Lifecycle.Event.ON_STOP -> {
                    viewModel.setForeground(false)
                    viewModel.setFocused(false)
                }
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        if (!lifecycleOwner.lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) {
            viewModel.setFocused(false)
            viewModel.setForeground(false)
        }
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    BackHandler(enabled = onClose != null || !state.controlsVisible) {
        if (!state.controlsVisible) {
            viewModel.toggleControls()
        } else {
            onClose?.invoke()
        }
    }

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(colors.screen)
            .windowInsetsPadding(WindowInsets.safeDrawing),
    ) {
        DevicePreviewHeader(onClose)
        HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.border)
        if (state.previews.isNotEmpty()) {
            DeviceSelectorRow(
                previews = state.previews,
                selectedKey = state.selectedKey,
                onSelect = viewModel::selectDevice,
            )
        }
        val errorMessage = state.errorMessage
        if (errorMessage != null) {
            Box(modifier = Modifier.padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp)) {
                GoatFeedbackBanner(message = errorMessage, isWarning = true)
            }
        }
        Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
            DeviceStreamPane(state = state, viewModel = viewModel)
        }
        if (state.isViewOnly) {
            val message = deviceLiveAccessMessage(DeviceLiveAccess.VIEW)
            if (message != null) {
                Text(
                    text = message,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp),
                    style = MaterialTheme.typography.bodySmall,
                    color = colors.foregroundMuted,
                )
            }
        }
        if (state.controlsVisible) {
            DeviceHardwareRow(
                state = state,
                onHome = { viewModel.pressButton(DeviceHardwareButton.HOME) },
                onBack = { viewModel.pressButton(DeviceHardwareButton.BACK) },
                onAppSwitcher = { viewModel.pressButton(DeviceHardwareButton.APP_SWITCHER) },
                onRotate = { viewModel.pressButton(DeviceHardwareButton.ROTATE) },
                onShutdown = { viewModel.shutdown() },
                onHide = { viewModel.toggleControls() },
            )
        } else {
            TextButton(
                onClick = viewModel::toggleControls,
                modifier = Modifier
                    .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp)
                    .heightIn(min = GoatTokens.MinTouchTarget),
            ) {
                Text(
                    text = "Show device controls",
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DevicePreviewHeader(onClose: (() -> Unit)?) {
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
                text = "Devices",
                style = MaterialTheme.typography.titleLarge,
                color = colors.foreground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        },
        navigationIcon = {
            if (onClose != null) {
                IconButton(
                    onClick = onClose,
                    modifier = Modifier.size(GoatTokens.MinTouchTarget),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Close,
                        contentDescription = "Close device preview",
                        tint = colors.foreground,
                    )
                }
            }
        },
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DeviceSelectorRow(
    previews: List<DevicePreview>,
    selectedKey: DevicePreviewKey?,
    onSelect: (DevicePreviewKey) -> Unit,
) {
    val colors = GoatTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        previews.forEach { preview ->
            val selected = preview.key == selectedKey
            FilterChip(
                selected = selected,
                onClick = { onSelect(preview.key) },
                modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
                colors = FilterChipDefaults.filterChipColors(
                    containerColor = colors.card,
                    labelColor = colors.foreground,
                    selectedContainerColor = colors.primary,
                    selectedLabelColor = colors.onPrimary,
                ),
                label = {
                    Column {
                        Text(
                            text = preview.displayName,
                            style = MaterialTheme.typography.labelLarge,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (preview.description.isNotEmpty()) {
                            Text(
                                text = preview.description,
                                style = MaterialTheme.typography.bodySmall,
                                color = if (selected) colors.onPrimary else colors.foregroundMuted,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                },
            )
        }
    }
}

@Composable
private fun DeviceStreamPane(state: DevicePreviewUiState, viewModel: DevicePreviewViewModel) {
    val colors = GoatTheme.colors
    val blockReason = state.blockReason
    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = GoatTokens.HeaderEdgePadding),
        contentAlignment = Alignment.Center,
    ) {
        when {
            blockReason != null -> {
                Text(
                    text = blockReason,
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.foregroundMuted,
                    textAlign = TextAlign.Center,
                )
            }
            state.isStreamMounted && state.frame == null -> {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    CircularProgressIndicator(
                        modifier = Modifier
                            .size(24.dp)
                            .clearAndSetSemantics { },
                        color = colors.foreground,
                        strokeWidth = 2.dp,
                    )
                    Text(
                        text = "Connecting to device...",
                        style = MaterialTheme.typography.bodyMedium,
                        color = colors.foregroundMuted,
                        textAlign = TextAlign.Center,
                    )
                }
            }
            state.selected != null && state.frame != null -> {
                val selectedPreview = state.selected
                if (selectedPreview != null) {
                    DeviceFrame(
                        state = state,
                        label = selectedPreview.screenLabel,
                        physical = selectedPreview.capabilities.isPhysicalIos,
                        viewModel = viewModel,
                    )
                }
            }
        }
    }
}

@Composable
private fun DeviceFrame(
    state: DevicePreviewUiState,
    label: String,
    physical: Boolean,
    viewModel: DevicePreviewViewModel,
) {
    val colors = GoatTheme.colors
    val bytes = state.frame
    val image = remember(bytes) {
        bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size)?.asImageBitmap() }
    }
    BoxWithConstraints(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val frameModifier = if (physical || !maxWidth.value.isFinite() || !maxHeight.value.isFinite()) {
            Modifier.fillMaxSize()
        } else {
            val fitted = fittedFrameSize(maxWidth, maxHeight, hubFrameAspect(state))
            Modifier.size(fitted.first, fitted.second)
        }
        Box(
            modifier = frameModifier
                .clipToBounds()
                .then(
                    if (image == null) {
                        Modifier.semantics { contentDescription = label }
                    } else {
                        Modifier
                    },
                )
                .devicePointerInput(canControl = state.canControl, physical = physical, viewModel = viewModel),
            contentAlignment = Alignment.Center,
        ) {
            if (image != null) {
                val degrees = streamRotationDegrees(state, physical)
                BoxWithConstraints(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center,
                ) {
                    val sideways = degrees == 90f || degrees == -90f
                    Image(
                        bitmap = image,
                        contentDescription = label,
                        contentScale = if (physical) ContentScale.Fit else ContentScale.FillBounds,
                        modifier = (
                            if (sideways) {
                                Modifier.requiredSize(width = maxHeight, height = maxWidth)
                            } else {
                                Modifier.fillMaxSize()
                            }
                        ).graphicsLayer { rotationZ = degrees },
                    )
                }
            }
            if (!state.inputConnected) {
                Text(
                    text = "Reconnecting device controls...",
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .background(colors.screen)
                        .padding(vertical = 8.dp),
                    style = MaterialTheme.typography.bodySmall,
                    color = colors.foregroundMuted,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

private fun Modifier.devicePointerInput(
    canControl: Boolean,
    physical: Boolean,
    viewModel: DevicePreviewViewModel,
): Modifier = pointerInput(canControl, physical) {
    if (!canControl) return@pointerInput
    if (physical) {
        detectTapGestures { offset ->
            viewModel.tapPhysical(
                size.width.toDouble(),
                size.height.toDouble(),
                offset.x.toDouble(),
                offset.y.toDouble(),
            )
        }
    } else {
        awaitEachGesture {
            val down = awaitFirstDown()
            val width = size.width.toDouble()
            val height = size.height.toDouble()
            fun send(phase: DeviceTouchPhase, x: Float, y: Float) {
                viewModel.touch(phase, 0.0, 0.0, width, height, x.toDouble(), y.toDouble())
            }
            send(DeviceTouchPhase.BEGIN, down.position.x, down.position.y)
            while (true) {
                val event = awaitPointerEvent()
                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                if (!change.pressed) {
                    send(DeviceTouchPhase.END, change.position.x, change.position.y)
                    break
                }
                send(DeviceTouchPhase.MOVE, change.position.x, change.position.y)
            }
        }
    }
}

@Composable
private fun DeviceHardwareRow(
    state: DevicePreviewUiState,
    onHome: () -> Unit,
    onBack: () -> Unit,
    onAppSwitcher: () -> Unit,
    onRotate: () -> Unit,
    onShutdown: () -> Unit,
    onHide: () -> Unit,
) {
    val capabilities = state.selected?.capabilities
    val canManage = capabilities?.canShutdown == true &&
        !state.isViewOnly &&
        state.blockReason == null &&
        !state.shuttingDown
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = GoatTokens.HeaderEdgePadding, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        DeviceActionButton(label = "Home", enabled = state.canControl, filled = true, onClick = onHome)
        if (capabilities?.canBack == true) {
            DeviceActionButton(label = "Back", enabled = state.canControl, onClick = onBack)
        }
        DeviceActionButton(label = "App switcher", enabled = state.canControl, onClick = onAppSwitcher)
        if (capabilities?.canRotate == true) {
            DeviceActionButton(label = "Rotate device", enabled = state.canControl, onClick = onRotate)
        }
        if (capabilities?.canShutdown == true) {
            DeviceActionButton(
                label = if (state.shuttingDown) "Shutting down…" else "Shut down device",
                enabled = canManage,
                onClick = onShutdown,
            )
        }
        DeviceActionButton(label = "Hide device controls", enabled = true, textOnly = true, onClick = onHide)
    }
}

@Composable
private fun DeviceActionButton(
    label: String,
    enabled: Boolean,
    onClick: () -> Unit,
    filled: Boolean = false,
    textOnly: Boolean = false,
) {
    val modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget)
    when {
        textOnly -> TextButton(onClick = onClick, enabled = enabled, modifier = modifier) {
            DeviceActionLabel(label)
        }
        filled -> FilledTonalButton(onClick = onClick, enabled = enabled, modifier = modifier) {
            DeviceActionLabel(label)
        }
        else -> OutlinedButton(onClick = onClick, enabled = enabled, modifier = modifier) {
            DeviceActionLabel(label)
        }
    }
}

@Composable
private fun DeviceActionLabel(label: String) {
    Text(
        text = label,
        style = MaterialTheme.typography.labelLarge,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

private fun hubFrameAspect(state: DevicePreviewUiState): Float {
    val width = state.screenWidth
    val height = state.screenHeight
    if (width <= 0 || height <= 0) return 9f / 19.5f
    val landscape = state.orientation == DeviceOrientation.LANDSCAPE_LEFT ||
        state.orientation == DeviceOrientation.LANDSCAPE_RIGHT
    val longSide = maxOf(width, height).toFloat()
    val shortSide = minOf(width, height).toFloat()
    if (shortSide <= 0f) return 9f / 19.5f
    return if (landscape) longSide / shortSide else shortSide / longSide
}

private fun fittedFrameSize(maxWidth: Dp, maxHeight: Dp, aspect: Float): Pair<Dp, Dp> {
    if (maxWidth <= 0.dp || maxHeight <= 0.dp || aspect <= 0f) return maxWidth to maxHeight
    val boxAspect = maxWidth.value / maxHeight.value
    return if (boxAspect > aspect) {
        (maxHeight * aspect) to maxHeight
    } else {
        maxWidth to (maxWidth / aspect)
    }
}

private fun streamRotationDegrees(state: DevicePreviewUiState, physical: Boolean): Float {
    if (physical) return 0f
    val portraitFramebuffer = state.screenWidth > 0 &&
        state.screenHeight > 0 &&
        state.screenWidth <= state.screenHeight
    if (!portraitFramebuffer || state.selected?.kind != DevicePreviewKind.IOS_SIMULATOR) return 0f
    return when (state.orientation) {
        DeviceOrientation.LANDSCAPE_LEFT -> 90f
        DeviceOrientation.LANDSCAPE_RIGHT -> -90f
        DeviceOrientation.PORTRAIT_UPSIDE_DOWN -> 180f
        DeviceOrientation.PORTRAIT -> 0f
    }
}
