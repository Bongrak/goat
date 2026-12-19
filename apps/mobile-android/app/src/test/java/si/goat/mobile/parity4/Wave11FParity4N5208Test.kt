package si.goat.mobile.parity4

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import si.goat.mobile.features.voiceinput.EdgeDictationTrailingAction
import si.goat.mobile.features.voiceinput.GlobalVoiceInputRegistry
import si.goat.mobile.features.voiceinput.VoiceDraftBinding
import si.goat.mobile.features.voiceinput.VoiceDraftSnapshot
import si.goat.mobile.features.voiceinput.VoiceInputMessages
import si.goat.mobile.features.voiceinput.VoiceInputViewModel
import si.goat.mobile.features.voiceinput.VoiceLocation
import si.goat.mobile.features.voiceinput.VoicePermission
import si.goat.mobile.features.voiceinput.VoicePhase
import si.goat.mobile.features.voiceinput.VoiceTranscriber
import si.goat.mobile.features.voiceinput.edgeDictationPillPresentation

@OptIn(ExperimentalCoroutinesApi::class)
class Wave11FParity4N5208Test {

    private class FakeTranscriber(
        var transcript: String = "from pill",
        var permission: VoicePermission = VoicePermission(granted = true, canAskAgain = true),
        var prepareGate: CompletableDeferred<Unit>? = null,
        var transcribeGate: CompletableDeferred<Unit>? = null,
        var recordError: Throwable? = null,
    ) : VoiceTranscriber {
        val released = mutableListOf<String?>()
        var stopCount = 0

        override suspend fun requestPermission(): VoicePermission = permission
        override suspend fun prepare(locale: String) {
            prepareGate?.await()
        }
        override suspend fun record(forDurationSeconds: Int) {
            recordError?.let { throw it }
        }
        override suspend fun stop(): String? {
            stopCount += 1
            return "rec://global-1"
        }
        override suspend fun transcribe(uri: String, locale: String): String {
            transcribeGate?.await()
            return transcript
        }
        override fun release(uri: String?) {
            released += uri
        }
    }

    private class MutableDraft(
        var text: String = "Hello",
        var caret: Int = text.length,
        var revision: Long = 1L,
        val ownerKey: String = "thread-42",
    ) : VoiceDraftBinding {
        val commits = mutableListOf<Pair<String, Int>>()

        override fun capture(): VoiceDraftSnapshot = VoiceDraftSnapshot(
            ownerKey = ownerKey,
            text = text,
            selectionStart = caret,
            selectionEnd = caret,
            revision = revision,
        )

        override fun commit(text: String, caret: Int) {
            commits += text to caret
            this.text = text
            this.caret = caret
            this.revision += 1L
        }
    }

    private fun testScope(): TestScope = TestScope(UnconfinedTestDispatcher())

    @Test
    fun n5_208_edgePillHiddenWhenIdleOrOwnerFocusedAndVisibleWhenOffScreen() {
        val registry = GlobalVoiceInputRegistry()
        val draft = MutableDraft("Hello", ownerKey = "thread-42")
        val vm = VoiceInputViewModel(
            transcriber = FakeTranscriber(),
            draft = draft,
            locale = "en",
            location = VoiceLocation.ThisDevice,
            teardownScope = testScope(),
            label = "Fix auth flow",
            registry = registry,
        )
        try {
            // Idle: pill is hidden even when unfocused
            assertFalse(registry.snapshot.value.isEdgePillVisible)

            // Focused owner starts recording: pill stays hidden while composer is on screen
            vm.setOwnerFocused(focused = true, ownerKey = "thread-42")
            vm.start()
            assertEquals(VoicePhase.RECORDING, registry.snapshot.value.state.phase)
            assertEquals("thread-42", registry.snapshot.value.ownerKey)
            assertEquals("Fix auth flow", registry.snapshot.value.label)
            assertFalse(registry.snapshot.value.isEdgePillVisible)

            // User leaves thread screen: owner loses focus -> edge pill appears
            vm.setOwnerFocused(focused = false, ownerKey = "thread-42")
            assertTrue(registry.snapshot.value.isEdgePillVisible)

            val pill = edgeDictationPillPresentation(registry.snapshot.value)
            assertTrue(pill.visible)
            assertEquals("Fix auth flow", pill.label)
            assertEquals("on this device", pill.destination)
            assertEquals("Recording 0:00 · on this device, dictating into Fix auth flow", pill.collapsedAccessibilityLabel)
            assertEquals("Shows dictation controls", pill.collapsedAccessibilityHint)
            assertEquals("Fix auth flow, transcribed on this device", pill.expandedLabelAccessibilityLabel)
            assertEquals("Hides dictation controls", pill.expandedLabelAccessibilityHint)
            assertEquals("Cancel dictation", pill.cancelAccessibilityLabel)
            assertEquals(EdgeDictationTrailingAction.Finish, pill.trailingAction)

            // Navigating back focuses owner -> edge pill hides again
            vm.setOwnerFocused(focused = true, ownerKey = "thread-42")
            assertFalse(registry.snapshot.value.isEdgePillVisible)
        } finally {
            vm.cancel()
        }
    }

    @Test
    fun n5_208_edgePillControlsStopAndCancelAndPropagatesMeterAndElapsed() {
        val registry = GlobalVoiceInputRegistry()
        val draft = MutableDraft("Hello", ownerKey = "thread-7")
        val transcriber = FakeTranscriber(transcript = "world")
        val vm = VoiceInputViewModel(
            transcriber = transcriber,
            draft = draft,
            locale = "en",
            location = VoiceLocation.Remote("Mac Studio"),
            teardownScope = testScope(),
            label = null,
            registry = registry,
        )
        try {
            vm.start()
            vm.onElapsed(65.0)
            vm.onMeter(-20.0)

            val snap = registry.snapshot.value
            assertTrue(snap.isEdgePillVisible)
            assertEquals(65.0, snap.state.elapsedSeconds, 0.0)
            assertTrue(snap.state.level > 0.0)
            val pill = edgeDictationPillPresentation(snap)
            assertEquals("Draft", pill.label)
            assertEquals("on Mac Studio", pill.destination)
            assertEquals("Recording 1:05 · on Mac Studio, dictating into Draft", pill.collapsedAccessibilityLabel)

            // Finish dictation from the global edge pill commits transcript and hides pill
            registry.stopActive()
            assertEquals(listOf("Hello world" to 11), draft.commits)
            assertEquals(VoicePhase.IDLE, vm.state.value.phase)
            assertFalse(registry.snapshot.value.isEdgePillVisible)

            // Cancel dictation from the global edge pill discards recording and hides pill
            vm.start()
            assertTrue(registry.snapshot.value.isEdgePillVisible)
            registry.cancelActive()
            assertEquals(VoicePhase.IDLE, vm.state.value.phase)
            assertFalse(registry.snapshot.value.isEdgePillVisible)
        } finally {
            vm.cancel()
        }
    }

    @Test
    fun n5_208_edgePillShowsBusyAndErrorRecoveryActionsAndRejectsSecondOwnerClobber() {
        val registry = GlobalVoiceInputRegistry()
        val prepareGate = CompletableDeferred<Unit>()
        val firstTranscriber = FakeTranscriber(prepareGate = prepareGate)
        val first = VoiceInputViewModel(
            transcriber = firstTranscriber,
            draft = MutableDraft("First", ownerKey = "t1"),
            locale = "en",
            teardownScope = testScope(),
            label = "Thread One",
            registry = registry,
        )
        val second = VoiceInputViewModel(
            transcriber = FakeTranscriber(),
            draft = MutableDraft("Second", ownerKey = "t2"),
            locale = "en",
            teardownScope = testScope(),
            label = "Thread Two",
            registry = registry,
        )
        try {
            // Preparing shows Busy trailing action on the edge pill
            first.start()
            assertEquals(VoicePhase.PREPARING, registry.snapshot.value.state.phase)
            assertEquals(
                EdgeDictationTrailingAction.Busy,
                edgeDictationPillPresentation(registry.snapshot.value).trailingAction,
            )

            // Second VM attempting to start fails with ALREADY_ACTIVE and does NOT clobber first's pill
            second.start()
            assertEquals(VoiceInputMessages.ALREADY_ACTIVE, second.state.value.error)
            assertEquals("t1", registry.snapshot.value.ownerKey)
            assertEquals(VoicePhase.PREPARING, registry.snapshot.value.state.phase)

            // Permission permanently denied -> OpenSettings action on edge pill; dismiss clears pill
            prepareGate.complete(Unit)
            first.cancel()
            firstTranscriber.prepareGate = null
            firstTranscriber.permission = VoicePermission(granted = false, canAskAgain = false)
            first.start()
            val settingsPill = edgeDictationPillPresentation(registry.snapshot.value)
            assertTrue(settingsPill.visible)
            assertEquals("Dismiss voice input error", settingsPill.cancelAccessibilityLabel)
            assertEquals(EdgeDictationTrailingAction.OpenSettings, settingsPill.trailingAction)
            assertNull(settingsPill.destination)

            // Retryable error -> Retry action restarts recording via registry.retryActive()
            first.cancel()
            firstTranscriber.permission = VoicePermission(granted = true, canAskAgain = true)
            firstTranscriber.recordError = IllegalStateException("mic busy")
            first.start()
            val retryPill = edgeDictationPillPresentation(registry.snapshot.value)
            assertTrue(retryPill.visible)
            assertEquals(EdgeDictationTrailingAction.Retry, retryPill.trailingAction)

            firstTranscriber.recordError = null
            registry.retryActive()
            assertEquals(VoicePhase.RECORDING, first.state.value.phase)
            assertEquals(VoicePhase.RECORDING, registry.snapshot.value.state.phase)

            // App background via global control interrupts recording
            registry.onAppBackground()
            assertEquals(VoicePhase.ERROR, first.state.value.phase)
            assertEquals(VoiceInputMessages.INTERRUPTED, registry.snapshot.value.state.error)
        } finally {
            first.cancel()
            second.cancel()
        }
    }

    @Test
    fun n5_208_edgePillHidesRetryWhenTranscriberUnavailable() {
        val registry = GlobalVoiceInputRegistry()
        val vm = VoiceInputViewModel(
            transcriber = null,
            draft = MutableDraft("Hello", ownerKey = "t-unavail"),
            teardownScope = testScope(),
            registry = registry,
        )
        try {
            vm.start()
            assertEquals(VoicePhase.ERROR, registry.snapshot.value.state.phase)
            val pill = edgeDictationPillPresentation(registry.snapshot.value)
            assertTrue(pill.visible)
            assertEquals(EdgeDictationTrailingAction.None, pill.trailingAction)
            registry.cancelActive()
            assertFalse(registry.snapshot.value.isEdgePillVisible)
        } finally {
            vm.cancel()
        }
    }
}
