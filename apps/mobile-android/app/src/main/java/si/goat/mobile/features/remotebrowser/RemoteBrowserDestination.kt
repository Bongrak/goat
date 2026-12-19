package si.goat.mobile.features.remotebrowser

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.lifecycle.viewmodel.compose.viewModel

/**
 * Where the remote browser gets its host connection. The Android core client has no live-view transport yet
 * (`GoatCoreClient` carries no browser frames, tabs or control calls), so the workspace passes
 * [UnboundRemoteBrowserSource] until one exists.
 */
interface RemoteBrowserSource {
    /** The client for control, input, address and Stop calls, or null when no host connection carries them. */
    val client: RemoteBrowserClient?
}

/** No host connection: the viewer shows RN's disconnected curtain and every call fails. */
object UnboundRemoteBrowserSource : RemoteBrowserSource {
    override val client: RemoteBrowserClient? = null
}

/** Fails every call the same way a closed host connection does; it never reports a fake success. */
internal object UnboundRemoteBrowserClient : RemoteBrowserClient {
    private fun closed(): Nothing = throw RemoteBrowserSessionClosedException()

    override suspend fun takeControl(threadId: String, surface: RemoteBrowserSurface, tabId: String?) = closed()
    override suspend fun releaseControl(threadId: String, surface: RemoteBrowserSurface, tabId: String?) = closed()
    override suspend fun sendInput(
        threadId: String,
        surface: RemoteBrowserSurface,
        tabId: String?,
        generation: Long,
        input: RemoteBrowserInput,
    ) = closed()
    override suspend fun openAddress(threadId: String, tabId: String?, url: String) = closed()
    override suspend fun emergencyStop(threadId: String, surface: RemoteBrowserSurface, reason: String) = closed()
}

/**
 * RN `ThreadBrowserPreview` (`BrowserPreviewRouteScreen.tsx`). The view model lives in the stack entry's store, so
 * popping the route clears it and releases any held lease through the control queue.
 */
@Composable
fun RemoteBrowserDestination(
    threadId: String,
    source: RemoteBrowserSource,
    onBack: () -> Unit,
) {
    val client = source.client
    val viewModel: RemoteBrowserViewModel = viewModel(key = "remote-browser:$threadId") {
        RemoteBrowserViewModel(
            client = client ?: UnboundRemoteBrowserClient,
            initialControl = RemoteBrowserControlState(threadId = threadId, surface = RemoteBrowserSurface.BROWSER),
        )
    }
    LaunchedEffect(viewModel, client) {
        if (client == null) viewModel.onDisconnected()
    }
    RemoteBrowserScreen(viewModel = viewModel, onBack = onBack)
}
