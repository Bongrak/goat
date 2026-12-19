package si.goat.mobile.features.devicepreview

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.lifecycle.viewmodel.compose.viewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Where the device preview gets the host's device list and input calls. The Android core client has no device
 * transport yet (`GoatCoreClient` carries no device list, frames or input), so the workspace passes
 * [UnboundDevicePreviewSource] until one exists.
 */
interface DevicePreviewSource {
    /** The host's device previews, or null while they have not loaded. */
    val devices: StateFlow<List<DevicePreview>?>
    val client: DevicePreviewClient
}

/** No host connection: no device is shared, so the list is loaded and empty, and every call fails. */
object UnboundDevicePreviewSource : DevicePreviewSource {
    override val devices: StateFlow<List<DevicePreview>?> = MutableStateFlow(emptyList())
    override val client: DevicePreviewClient = object : DevicePreviewClient {
        override suspend fun sendInput(key: DevicePreviewKey, input: DeviceInput) = throw IllegalStateException(UNBOUND)
        override suspend fun shutdown(key: DevicePreviewKey) = throw IllegalStateException(UNBOUND)
    }
    private const val UNBOUND = "No host connection carries device previews."
}

/**
 * RN `ThreadDevicePreview` (`DevicePreviewRouteScreen.tsx`). Like RN (lines 133-134), the route closes itself
 * when the loaded list has no preview for this thread.
 */
@Composable
fun DevicePreviewDestination(
    threadId: String,
    source: DevicePreviewSource,
    onClose: () -> Unit,
) {
    val viewModel: DevicePreviewViewModel = viewModel(key = "device-preview:$threadId") {
        DevicePreviewViewModel(client = source.client, threadId = threadId)
    }
    val devices by source.devices.collectAsState()
    LaunchedEffect(viewModel, devices) {
        val loaded = devices ?: return@LaunchedEffect
        viewModel.setDevices(loaded)
        if (threadDevicePreviews(loaded, threadId).isEmpty()) onClose()
    }
    DevicePreviewScreen(viewModel = viewModel, onClose = onClose)
}
