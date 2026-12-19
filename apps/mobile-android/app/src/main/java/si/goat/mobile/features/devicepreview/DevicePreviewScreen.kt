package si.goat.mobile.features.devicepreview

import android.graphics.BitmapFactory
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Surface
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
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
        onDispose {
            viewModel.setFocused(false)
            lifecycleOwner.lifecycle.removeObserver(observer)
        }
    }

    BackHandler(enabled = onClose != null || !state.controlsVisible) {
        if (!state.controlsVisible) {
            viewModel.toggleControls()
        } else {
            onClose?.invoke()
        }
    }

    Box(modifier = modifier.fillMaxSize().background(colors.screen).windowInsetsPadding(WindowInsets.safeDrawing)) {
        Column(modifier = Modifier.fillMaxSize()) {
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
                deviceLiveAccessMessage(DeviceLiveAccess.VIEW)?.let { message ->
                    Text(text = message, modifier = Modifier.fillMaxWidth().padding(GoatTokens.HeaderEdgePadding),
                        style = MaterialTheme.typography.bodySmall, color = colors.foregroundMuted)
                }
            }
        }
        if (state.controlsVisible && state.inputConnected) {
            Box(modifier = Modifier.fillMaxSize().semantics { contentDescription = "Hide device controls" }
                .clickable { viewModel.toggleControls() })
        }
        Surface(
            modifier = Modifier.align(Alignment.TopCenter).padding(GoatTokens.HeaderEdgePadding),
            color = colors.card,
            shape = MaterialTheme.shapes.large,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (onClose != null) {
                    IconButton(onClick = onClose, modifier = Modifier.size(GoatTokens.MinTouchTarget)) {
                        Icon(Icons.Rounded.Close, contentDescription = "Close device preview", tint = colors.foreground)
                    }
                }
                if (state.controlsVisible) {
                    Text(text = state.selected?.displayName ?: "Devices", modifier = Modifier.weight(1f),
                        textAlign = TextAlign.Center, style = MaterialTheme.typography.titleMedium,
                        color = colors.foreground, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    TextButton(onClick = { viewModel.pressButton(DeviceHardwareButton.HOME) },
                        enabled = state.canControl,
                        modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget).semantics { contentDescription = "Home" }) {
                        Text("Home", style = MaterialTheme.typography.labelMedium)
                    }
                    DeviceOptions(state, viewModel)
                } else {
                    TextButton(onClick = viewModel::toggleControls,
                        modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget).semantics { contentDescription = "Show device controls" }) {
                        Text("Show device controls", style = MaterialTheme.typography.labelMedium)
                    }
                }
            }
        }
    }
}

@Composable
private fun DeviceOptions(state: DevicePreviewUiState, viewModel: DevicePreviewViewModel) {
    var expanded by remember { mutableStateOf(false) }
    val colors = GoatTheme.colors
    Box {
        TextButton(onClick = { expanded = true },
            modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget).semantics { contentDescription = "Device options" }) {
            Text("⋯", style = MaterialTheme.typography.titleMedium, color = colors.foreground)
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            if (state.previews.size > 1) {
                state.previews.forEach { preview ->
                    DropdownMenuItem(
                        text = { Column {
                            Text(preview.displayName, style = MaterialTheme.typography.labelMedium, color = colors.foreground)
                            if (preview.description.isNotEmpty()) Text(preview.description, style = MaterialTheme.typography.bodySmall, color = colors.foregroundMuted)
                        } },
                        trailingIcon = if (preview.key == state.selected?.key) ({ Text("✓", color = colors.foreground) }) else null,
                        onClick = { expanded = false; viewModel.selectDevice(preview.key) },
                        modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget).semantics { contentDescription = preview.displayName },
                    )
                }
            }
            if (state.selected?.capabilities?.canBack == true) {
                DeviceMenuItem("Back", state.canControl) { expanded = false; viewModel.pressButton(DeviceHardwareButton.BACK) }
            }
            DeviceMenuItem("App switcher", state.canControl) { expanded = false; viewModel.pressButton(DeviceHardwareButton.APP_SWITCHER) }
            if (state.selected?.capabilities?.canRotate == true) {
                DeviceMenuItem("Rotate device", state.canControl) { expanded = false; viewModel.pressButton(DeviceHardwareButton.ROTATE) }
            }
            if (state.selected?.capabilities?.canShutdown == true) {
                DeviceMenuItem(if (state.shuttingDown) "Shutting down…" else "Shut down device",
                    !state.shuttingDown && !state.isViewOnly && state.blockReason == null) {
                    expanded = false; viewModel.shutdown()
                }
            }
        }
    }
}

@Composable
private fun DeviceMenuItem(label: String, enabled: Boolean, onClick: () -> Unit) {
    DropdownMenuItem(text = { Text(label, style = MaterialTheme.typography.labelMedium) },
        onClick = onClick, enabled = enabled,
        modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget).semantics { contentDescription = label })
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
