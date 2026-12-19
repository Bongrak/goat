package si.goat.mobile.features.remotebrowser

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlin.math.hypot
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope

data class RemoteBrowserUiState(
    val control: RemoteBrowserControlState,
    val liveAccess: RemoteBrowserLiveAccess = RemoteBrowserLiveAccess.CONTROL,
    val phoneMayOperate: Boolean = true,
    val hostAdvertisesControl: Boolean = true,
    val hostAdvertisesStop: Boolean = false,
    val remoteMachineName: String? = null,
    val frame: RemoteBrowserFrame.Image? = null,
    val unavailableReason: String? = null,
    val tabs: List<RemoteBrowserTab> = emptyList(),
    val ownersReady: Boolean = false,
    val selectedTabId: String? = null,
    val addressText: String = "",
    val addressError: String? = null,
    val addressOpening: Boolean = false,
    val textDraft: String = "",
    val stopInFlight: Boolean = false,
    val browserStopped: Boolean = false,
    val desktopStopped: Boolean = false,
    val stopAckAtMs: Long? = null,
    val pendingReleaseCount: Int = 0,
    val takeInFlight: Boolean = false,
    val errorMessage: String? = null,
) {
    val hasControlLease: Boolean
        get() = control.controller == RemoteBrowserController.YOU && control.canOperate

    val isPrivacyCurtainVisible: Boolean
        get() = unavailableReason == REMOTE_BROWSER_PRIVACY_REASON

    val takeControlBlocked: Boolean
        get() = remoteBrowserReasonBlocksTakeControl(unavailableReason)

    val canTakeControl: Boolean
        get() = phoneMayOperate &&
            hostAdvertisesControl &&
            liveAccess == RemoteBrowserLiveAccess.CONTROL &&
            control.controller != RemoteBrowserController.ANOTHER_VIEWER &&
            !hasControlLease &&
            !takeControlBlocked &&
            !stopInFlight &&
            pendingReleaseCount == 0 &&
            !takeInFlight &&
            !addressOpening

    val canInteract: Boolean
        get() = hasControlLease &&
            phoneMayOperate &&
            hostAdvertisesControl &&
            liveAccess == RemoteBrowserLiveAccess.CONTROL &&
            !stopInFlight &&
            !desktopStopped &&
            unavailableReason == null

    val showsAddressBar: Boolean
        get() = control.surface == RemoteBrowserSurface.BROWSER &&
            phoneMayOperate &&
            hostAdvertisesControl &&
            liveAccess != RemoteBrowserLiveAccess.VIEW

    val showStop: Boolean
        get() = hostAdvertisesStop &&
            phoneMayOperate &&
            unavailableReason != "disconnected" &&
            !desktopStopped &&
            !browserStopped

    val unavailableMessage: String?
        get() = unavailableReason?.let { describeRemoteBrowserUnavailable(it, control.surface) }

    /** RN notice chain only. The stopped sentence is a separate line. */
    val statusNotice: String?
        get() = when {
            control.controller == RemoteBrowserController.ANOTHER_VIEWER -> "Another viewer is in control."
            !phoneMayOperate -> "This device does not have permission to take control."
            !hostAdvertisesControl && unavailableReason == null -> "Live control is not enabled on this host."
            liveAccess == RemoteBrowserLiveAccess.VIEW ->
                remoteBrowserLiveAccessMessage(RemoteBrowserLiveAccess.VIEW, control.surface)
            else -> null
        }

    val showsCursor: Boolean
        get() = shouldDrawRemoteBrowserCursor(frame?.cursor, canInteract, unavailableReason)
}

class RemoteBrowserViewModel(
    private val client: RemoteBrowserClient,
    initialControl: RemoteBrowserControlState,
    private val releaseScope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
    private val nowMs: () -> Long = { System.currentTimeMillis() },
) : ViewModel() {
    private val _uiState = MutableStateFlow(
        RemoteBrowserUiState(
            control = initialControl,
            selectedTabId = initialControl.tabId,
        ),
    )
    val uiState: StateFlow<RemoteBrowserUiState> = _uiState.asStateFlow()

    private var controlEpoch = 0
    private var releaseGeneration = 0
    private var requestedTabId: String? = initialControl.tabId
    private val releaseMutex = Mutex()

    override fun onCleared() {
        controlEpoch++
        val state = _uiState.value
        if (state.hasControlLease) startRelease(state.control)
        super.onCleared()
    }

    fun onFrame(frame: RemoteBrowserFrame) {
        when (frame) {
            is RemoteBrowserFrame.Unavailable -> _uiState.update {
                it.copy(frame = null, unavailableReason = frame.reason)
            }
            is RemoteBrowserFrame.Image -> {
                val state = _uiState.value
                if (state.liveAccess == RemoteBrowserLiveAccess.OFF) return
                if (state.desktopStopped && !isFrameAfterStop(frame, state.stopAckAtMs)) return
                _uiState.update {
                    it.copy(frame = frame, unavailableReason = null, desktopStopped = false)
                }
            }
        }
    }

    fun onControlState(state: RemoteBrowserControlState) {
        _uiState.update { it.copy(control = state) }
    }

    fun onTabs(tabs: List<RemoteBrowserTab>, ownersReady: Boolean) {
        val snap = _uiState.value
        val selection = selectRemoteBrowserTabs(tabs, ownersReady, requestedTabId)
        val changed = selection.selectedTabId != snap.selectedTabId
        if (changed) {
            controlEpoch++
            if (snap.hasControlLease) startRelease(snap.control)
        }
        _uiState.update { state ->
            val frame = if (changed) null else state.frame
            var reason = if (state.liveAccess == RemoteBrowserLiveAccess.OFF) "live_access_off" else if (changed) null else state.unavailableReason
            if (
                state.control.surface == RemoteBrowserSurface.BROWSER &&
                ownersReady &&
                selection.tabs.isEmpty() &&
                frame == null &&
                reason == null
            ) {
                reason = "windowGone"
            }
            state.copy(
                tabs = selection.tabs,
                ownersReady = ownersReady,
                selectedTabId = selection.selectedTabId,
                frame = frame,
                unavailableReason = reason,
            )
        }
    }

    fun selectTab(tabId: String) {
        val snap = _uiState.value
        if (snap.tabs.none { it.tabId == tabId } || snap.selectedTabId == tabId) return
        requestedTabId = tabId
        controlEpoch++
        if (snap.hasControlLease) startRelease(snap.control)
        _uiState.update { it.copy(selectedTabId = tabId, frame = null, unavailableReason = if (it.liveAccess == RemoteBrowserLiveAccess.OFF) "live_access_off" else null) }
    }

    fun setLiveAccess(access: RemoteBrowserLiveAccess) {
        val snap = _uiState.value
        if (snap.liveAccess == RemoteBrowserLiveAccess.CONTROL && access != RemoteBrowserLiveAccess.CONTROL) controlEpoch++
        val release = snap.liveAccess == RemoteBrowserLiveAccess.CONTROL &&
            access != RemoteBrowserLiveAccess.CONTROL &&
            snap.hasControlLease
        _uiState.update { state ->
            var next = state.copy(liveAccess = access)
            if (access == RemoteBrowserLiveAccess.OFF) {
                next = next.copy(frame = null, unavailableReason = "live_access_off")
            } else if (state.liveAccess == RemoteBrowserLiveAccess.OFF && state.unavailableReason == "live_access_off") {
                next = next.copy(unavailableReason = null)
            }
            next
        }
        if (release) startRelease(snap.control)
    }

    fun setCapabilities(
        phoneMayOperate: Boolean,
        hostAdvertisesControl: Boolean,
        hostAdvertisesStop: Boolean,
    ) {
        val snap = _uiState.value
        if ((!phoneMayOperate || !hostAdvertisesControl) && (snap.phoneMayOperate && snap.hostAdvertisesControl)) controlEpoch++
        val revoke = snap.hasControlLease && (!phoneMayOperate || !hostAdvertisesControl)
        _uiState.update {
            it.copy(
                phoneMayOperate = phoneMayOperate,
                hostAdvertisesControl = hostAdvertisesControl,
                hostAdvertisesStop = hostAdvertisesStop,
            )
        }
        if (revoke) startRelease(snap.control)
    }

    fun setRemoteMachineName(name: String?) {
        _uiState.update { it.copy(remoteMachineName = name) }
    }

    fun takeControl() {
        val snap = _uiState.value
        if (!snap.canTakeControl) return
        val control = snap.control
        val tabId = snap.selectedTabId ?: control.tabId
        val epoch = controlEpoch
        _uiState.update { it.copy(takeInFlight = true, errorMessage = null) }
        releaseScope.launch {
            try {
                val result = client.takeControl(control.threadId, control.surface, tabId)
                if (epoch != controlEpoch) {
                    if (result.controller == RemoteBrowserController.YOU) startRelease(result.copy(tabId = result.tabId ?: tabId))
                    _uiState.update { it.copy(takeInFlight = false) }
                } else {
                    onControlState(result)
                    _uiState.update { it.copy(takeInFlight = false, browserStopped = false) }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                _uiState.update {
                    it.copy(
                        takeInFlight = false,
                        errorMessage = userMessage(error, "Could not take control."),
                    )
                }
            }
        }
    }

    fun releaseControl() {
        startRelease(_uiState.value.control)
    }

    fun onDisconnected() {
        controlEpoch++
        releaseGeneration++
        _uiState.update {
            it.copy(
                control = it.control.copy(
                    controller = RemoteBrowserController.NONE,
                    canOperate = false,
                ),
                frame = null,
                unavailableReason = "disconnected",
                pendingReleaseCount = 0,
            )
        }
    }

    fun tap(layoutWidth: Double, layoutHeight: Double, x: Double, y: Double): List<RemoteBrowserInput> {
        val snap = _uiState.value
        val frame = snap.frame
        if (!snap.canInteract || frame == null) return emptyList()
        val viewport = resolveRemoteBrowserViewport(snap.control, frame) ?: return emptyList()
        val (mediaWidth, mediaHeight) = mediaSize(frame)
        val normalized = mapRemoteBrowserTouch(layoutWidth, layoutHeight, mediaWidth, mediaHeight, x, y)
            ?: return emptyList()
        val point = toViewportPoint(normalized, viewport.first, viewport.second) ?: return emptyList()
        val events = remoteBrowserTapEvents(point)
        dispatch(events)
        return events
    }

    /**
     * Browser pan-to-wheel. Null on desktop, without a lease, without a frame, or until the
     * finger has moved 8 px from the gesture start. Deltas use the previous point, not the start.
     */
    fun scroll(
        layoutWidth: Double,
        layoutHeight: Double,
        startX: Double,
        startY: Double,
        previousX: Double,
        previousY: Double,
        currentX: Double,
        currentY: Double,
    ): RemoteBrowserInput.Wheel? {
        val snap = _uiState.value
        val frame = snap.frame
        if (snap.control.surface != RemoteBrowserSurface.BROWSER || !snap.canInteract || frame == null) {
            return null
        }
        val viewport = resolveRemoteBrowserViewport(snap.control, frame) ?: return null
        if (!startX.isFinite() || !startY.isFinite() || !currentX.isFinite() || !currentY.isFinite()) return null
        if (hypot(currentX - startX, currentY - startY) < REMOTE_BROWSER_TAP_SLOP_PX) return null
        val (mediaWidth, mediaHeight) = mediaSize(frame)
        val fitted = containFit(layoutWidth, layoutHeight, mediaWidth, mediaHeight) ?: return null
        if (fitted.width <= 0.0 || !fitted.width.isFinite()) return null
        val normalized = mapRemoteBrowserTouch(
            layoutWidth,
            layoutHeight,
            mediaWidth,
            mediaHeight,
            currentX,
            currentY,
        ) ?: return null
        val point = toViewportPoint(normalized, viewport.first, viewport.second) ?: return null
        val (deltaX, deltaY) = panToWheelDelta(
            previousX,
            previousY,
            currentX,
            currentY,
            fitted,
            viewport.first,
        )
        val wheel = RemoteBrowserInput.Wheel(point.x, point.y, deltaX, deltaY)
        dispatch(listOf(wheel))
        return wheel
    }

    fun goBack() = dispatchCommand(RemoteBrowserInput.HistoryBack)

    fun goForward() = dispatchCommand(RemoteBrowserInput.HistoryForward)

    fun reload() = dispatchCommand(RemoteBrowserInput.Reload)

    fun updateAddress(text: String) {
        _uiState.update { it.copy(addressText = text, addressError = null) }
    }

    fun submitAddress() {
        val snap = _uiState.value
        if (!snap.canInteract || snap.addressOpening || snap.addressText.trim().isEmpty()) return
        when (val parsed = parseRemoteBrowserAddress(snap.addressText)) {
            is RemoteBrowserAddressResult.Rejected -> _uiState.update {
                it.copy(addressError = parsed.error.message)
            }
            is RemoteBrowserAddressResult.Ok -> {
                val threadId = snap.control.threadId
                val tabId = snap.selectedTabId ?: snap.control.tabId
                _uiState.update {
                    it.copy(addressOpening = true, addressError = null, addressText = parsed.url)
                }
                val epoch = controlEpoch
                releaseScope.launch {
                    try {
                        val result = client.openAddress(threadId, tabId, parsed.url)
                        if (epoch != controlEpoch) {
                            if (result.control.controller == RemoteBrowserController.YOU) startRelease(result.control.copy(tabId = result.control.tabId ?: tabId))
                            _uiState.update { it.copy(addressOpening = false) }
                            return@launch
                        }
                        result.openedTabId?.let(::applyOpenedTab)
                        onControlState(result.control)
                        _uiState.update { it.copy(addressOpening = false, addressError = null) }
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        _uiState.update {
                            it.copy(
                                addressOpening = false,
                                errorMessage = userMessage(error, "Could not open this address."),
                            )
                        }
                    }
                }
            }
        }
    }

    fun updateTextDraft(text: String) {
        _uiState.update { it.copy(textDraft = text) }
    }

    fun sendTextDraft() {
        val snap = _uiState.value
        if (!snap.canInteract || snap.textDraft.isEmpty()) return
        val text = snap.textDraft
        val control = snap.control
        viewModelScope.launch {
            try {
                client.sendInput(
                    control.threadId,
                    control.surface,
                    control.tabId,
                    control.generation,
                    RemoteBrowserInput.Text(text),
                )
                _uiState.update { state -> if (state.textDraft == text) state.copy(textDraft = "") else state }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                val message = error.message?.trim().orEmpty()
                if (message.isNotEmpty()) _uiState.update { it.copy(errorMessage = message) }
            }
        }
    }

    fun emergencyStop() {
        val snap = _uiState.value
        if (!snap.showStop || snap.stopInFlight) return
        controlEpoch++
        val control = snap.control
        val surface = control.surface
        val reason = if (surface == RemoteBrowserSurface.DESKTOP) {
            "Emergency stop requested from mobile live view"
        } else {
            "Browser control stop requested from mobile live view"
        }
        _uiState.update {
            it.copy(
                stopInFlight = true,
                errorMessage = null,
                control = it.control.copy(
                    controller = RemoteBrowserController.NONE,
                    canOperate = false,
                ),
            )
        }
        viewModelScope.launch {
            var stopError: Throwable? = null
            var releaseError: Throwable? = null
            // RN runs stop and release independently (BrowserPreviewRouteScreen.tsx:420-452): a failed
            // stop must not cancel the release, so both run as supervised siblings.
            supervisorScope {
                val stopDeferred = async { client.emergencyStop(control.threadId, surface, reason) }
                val releaseDeferred = async { client.releaseControl(control.threadId, surface, control.tabId) }
                try {
                    stopDeferred.await()
                } catch (cancelled: CancellationException) {
                    releaseDeferred.cancel()
                    throw cancelled
                } catch (error: Exception) {
                    stopError = error
                }
                try {
                    releaseDeferred.await()
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (error: Exception) {
                    releaseError = error
                }
            }
            if (releaseError != null) startRelease(control, retry = true)
            _uiState.update { state ->
                val idle = state.copy(stopInFlight = false)
                if (stopError != null) {
                    idle.copy(
                        errorMessage = if (surface == RemoteBrowserSurface.DESKTOP) {
                            "Could not stop computer use."
                        } else {
                            "Could not stop browser control."
                        },
                    )
                } else if (surface == RemoteBrowserSurface.DESKTOP) {
                    idle.copy(
                        desktopStopped = true,
                        unavailableReason = "stopped",
                        frame = null,
                        stopAckAtMs = nowMs(),
                        errorMessage = if (releaseError != null) "Stopped, but control may still be held." else null,
                    )
                } else {
                    idle.copy(
                        browserStopped = true,
                        errorMessage = if (releaseError != null) "Stopped, but control may still be held." else null,
                    )
                }
            }
        }
    }

    private fun applyOpenedTab(openedTabId: String) {
        requestedTabId = openedTabId
        val snap = _uiState.value
        val resolved = selectRemoteBrowserTabs(snap.tabs, snap.ownersReady, openedTabId).selectedTabId
        if (resolved == snap.selectedTabId) return
        controlEpoch++
        if (snap.hasControlLease) startRelease(snap.control)
        _uiState.update { it.copy(selectedTabId = resolved, frame = null, unavailableReason = null) }
    }

    private fun dispatchCommand(input: RemoteBrowserInput) {
        if (!_uiState.value.canInteract) return
        dispatch(listOf(input))
    }

    private fun dispatch(inputs: List<RemoteBrowserInput>) {
        if (inputs.isEmpty()) return
        val control = _uiState.value.control
        viewModelScope.launch {
            try {
                for (input in inputs) {
                    client.sendInput(
                        control.threadId,
                        control.surface,
                        control.tabId,
                        control.generation,
                        input,
                    )
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                val message = error.message?.trim().orEmpty()
                if (message.isNotEmpty()) _uiState.update { it.copy(errorMessage = message) }
            }
        }
    }

    private fun startRelease(control: RemoteBrowserControlState, retry: Boolean = false) {
        val generation = releaseGeneration
        _uiState.update { state ->
            val current = if (state.control == control) state.control.copy(
                controller = RemoteBrowserController.NONE, canOperate = false,
            ) else state.control
            state.copy(control = current, pendingReleaseCount = state.pendingReleaseCount + 1)
        }
        releaseScope.launch {
            releaseMutex.withLock {
                var attempt = 0
                if (retry) delay(remoteBrowserReleaseRetryDelayMs(attempt++))
                while (isActive && generation == releaseGeneration) {
                    try {
                        client.releaseControl(control.threadId, control.surface, control.tabId)
                        if (generation == releaseGeneration) _uiState.update { it.copy(pendingReleaseCount = it.pendingReleaseCount - 1) }
                        break
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        delay(remoteBrowserReleaseRetryDelayMs(attempt++))
                    }
                }
            }
        }
    }

    private fun mediaSize(frame: RemoteBrowserFrame.Image): Pair<Double?, Double?> {
        val width = frame.width.toDouble().takeIf { frame.width > 0 }
        val height = frame.height.toDouble().takeIf { frame.height > 0 }
        return width to height
    }

    private fun isFrameAfterStop(frame: RemoteBrowserFrame.Image, stopAckAtMs: Long?): Boolean {
        val captured = frame.capturedAtMs
        return captured != null && stopAckAtMs != null && captured > stopAckAtMs
    }

    private fun userMessage(error: Throwable, fallback: String): String {
        val message = error.message?.trim().orEmpty()
        return message.ifEmpty { fallback }
    }
}
