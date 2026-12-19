package si.goat.mobile.features.voiceinput

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Snapshot of the process-wide dictation owner driving [GlobalVoiceInputControl] and
 * [EdgeDictationPill], aligned with RN VoiceInputProvider.tsx:156-169 and
 * GlobalVoiceInputControl.tsx:50-57.
 */
data class GlobalVoiceInputSnapshot(
    val state: VoiceInputState = VoiceInputState(),
    val ownerKey: String? = null,
    val label: String? = null,
    val isAvailable: Boolean = false,
    val focusedOwners: Set<String> = emptySet(),
    val activeOwnerId: Int? = null,
) {
    val presentation: VoicePresentation
        get() = voicePresentation(state, isAvailable = isAvailable)

    /**
     * RN GlobalVoiceInputControl.tsx:53-56:
     * visible = presentation.statusLabel !== null &&
     *           !(voice.ownerKey && voice.focusedOwners.has(voice.ownerKey))
     */
    val isEdgePillVisible: Boolean
        get() = presentation.status != null &&
            !(ownerKey != null && ownerKey in focusedOwners)
}

sealed interface EdgeDictationTrailingAction {
    data object Finish : EdgeDictationTrailingAction
    data object Retry : EdgeDictationTrailingAction
    data object OpenSettings : EdgeDictationTrailingAction
    data object Busy : EdgeDictationTrailingAction
    data object None : EdgeDictationTrailingAction
}

data class EdgeDictationPillPresentation(
    val visible: Boolean,
    val label: String,
    val destination: String?,
    val status: String?,
    val collapsedAccessibilityLabel: String,
    val collapsedAccessibilityHint: String,
    val expandedLabelAccessibilityLabel: String,
    val expandedLabelAccessibilityHint: String,
    val cancelAccessibilityLabel: String,
    val trailingAction: EdgeDictationTrailingAction,
)

/**
 * Pure presentation mapping for [EdgeDictationPill], matching RN EdgeDictationPill.tsx:74-224.
 */
fun edgeDictationPillPresentation(snapshot: GlobalVoiceInputSnapshot): EdgeDictationPillPresentation {
    val presentation = snapshot.presentation
    val phase = snapshot.state.phase
    val isError = phase == VoicePhase.ERROR
    val openSettings = isError && snapshot.state.errorAction == VoiceErrorAction.SETTINGS
    val label = snapshot.label?.takeIf { it.isNotBlank() } ?: "Draft"
    val destination = if (isError) null else voiceDestinationLabel(snapshot.state.location)
    val spokenLabel = if (destination != null) "$label, transcribed $destination" else label
    val status = presentation.status
    val trailingAction = when (phase) {
        VoicePhase.RECORDING -> EdgeDictationTrailingAction.Finish
        VoicePhase.ERROR -> when {
            !snapshot.isAvailable -> EdgeDictationTrailingAction.None
            openSettings -> EdgeDictationTrailingAction.OpenSettings
            else -> EdgeDictationTrailingAction.Retry
        }
        VoicePhase.PREPARING, VoicePhase.TRANSCRIBING -> EdgeDictationTrailingAction.Busy
        VoicePhase.IDLE -> EdgeDictationTrailingAction.None
    }
    return EdgeDictationPillPresentation(
        visible = snapshot.isEdgePillVisible,
        label = label,
        destination = destination,
        status = status,
        collapsedAccessibilityLabel = "${status.orEmpty()}, dictating into $label",
        collapsedAccessibilityHint = "Shows dictation controls",
        expandedLabelAccessibilityLabel = if (isError) (status ?: label) else spokenLabel,
        expandedLabelAccessibilityHint = "Hides dictation controls",
        cancelAccessibilityLabel = if (isError) "Dismiss voice input error" else "Cancel dictation",
        trailingAction = trailingAction,
    )
}

/**
 * Process-wide dictation session registry backing [VoiceInputViewModel]'s single-session lock
 * and exposing observable state and controls for [GlobalVoiceInputControl] / [EdgeDictationPill].
 */
class GlobalVoiceInputRegistry {
    private val lock = Any()
    private var activeOwner: VoiceInputViewModel? = null
    private var displayedOwner: VoiceInputViewModel? = null
    private val _snapshot = MutableStateFlow(GlobalVoiceInputSnapshot())
    val snapshot: StateFlow<GlobalVoiceInputSnapshot> = _snapshot.asStateFlow()

    internal fun acquire(
        vm: VoiceInputViewModel,
        state: VoiceInputState,
        ownerKey: String?,
        label: String?,
        isAvailable: Boolean,
    ): Boolean = synchronized(lock) {
        if (activeOwner != null) return false
        activeOwner = vm
        displayedOwner = vm
        val focused = _snapshot.value.focusedOwners
        _snapshot.value = GlobalVoiceInputSnapshot(
            state = state,
            ownerKey = ownerKey,
            label = label,
            isAvailable = isAvailable,
            focusedOwners = focused,
            activeOwnerId = System.identityHashCode(vm),
        )
        true
    }

    internal fun isAnotherSessionActive(vm: VoiceInputViewModel): Boolean = synchronized(lock) {
        val current = activeOwner
        current != null && current !== vm
    }

    internal fun publish(
        vm: VoiceInputViewModel,
        state: VoiceInputState,
        ownerKey: String?,
        label: String?,
        isAvailable: Boolean,
    ) {
        synchronized(lock) {
            if (displayedOwner !== vm) return
            val focused = _snapshot.value.focusedOwners
            if (state.phase == VoicePhase.IDLE) {
                if (activeOwner !== vm) {
                    displayedOwner = null
                }
                _snapshot.value = GlobalVoiceInputSnapshot(
                    focusedOwners = focused,
                    activeOwnerId = activeOwner?.let { System.identityHashCode(it) },
                )
            } else {
                _snapshot.value = GlobalVoiceInputSnapshot(
                    state = state,
                    ownerKey = ownerKey,
                    label = label,
                    isAvailable = isAvailable,
                    focusedOwners = focused,
                    activeOwnerId = activeOwner?.let { System.identityHashCode(it) },
                )
            }
        }
    }

    internal fun releaseActive(vm: VoiceInputViewModel) {
        synchronized(lock) {
            if (activeOwner !== vm) return
            activeOwner = null
            if (displayedOwner === vm && vm.state.value.phase == VoicePhase.IDLE) {
                displayedOwner = null
                _snapshot.value = GlobalVoiceInputSnapshot(focusedOwners = _snapshot.value.focusedOwners)
            } else {
                _snapshot.value = _snapshot.value.copy(activeOwnerId = null)
            }
        }
    }

    fun setOwnerFocused(ownerKey: String, focused: Boolean) {
        synchronized(lock) {
            val current = _snapshot.value.focusedOwners
            val next = if (focused) current + ownerKey else current - ownerKey
            if (next != current) {
                _snapshot.value = _snapshot.value.copy(focusedOwners = next)
            }
        }
    }

    fun stopActive() {
        val target = synchronized(lock) { displayedOwner }
        target?.stopAndCommit()
    }

    fun cancelActive() {
        val target = synchronized(lock) { displayedOwner }
        target?.cancel()
    }

    fun retryActive() {
        val target = synchronized(lock) { displayedOwner }
        target?.start()
    }

    fun onAppBackground() {
        val target = synchronized(lock) { activeOwner }
        target?.onAppBackground()
    }

    companion object {
        val Default = GlobalVoiceInputRegistry()
    }
}
