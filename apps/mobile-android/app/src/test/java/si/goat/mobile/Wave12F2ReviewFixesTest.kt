package si.goat.mobile

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import si.goat.mobile.features.goatbotfull.GoatBotDraftAttachment
import si.goat.mobile.features.goatbotfull.GoatBotFullFixtures
import si.goat.mobile.features.goatbotfull.GoatBotFullService
import si.goat.mobile.features.goatbotfull.GoatBotFullViewModel
import si.goat.mobile.features.goatbotfull.PreviewGoatBotFullService
import si.goat.mobile.features.settings.M4CResult
import si.goat.mobile.features.settingssuite.PreviewSettingsSuiteService
import si.goat.mobile.features.settingssuite.ScheduledTaskEditorCatalog
import si.goat.mobile.features.settingssuite.SettingsScheduledTaskEditorViewModel
import si.goat.mobile.features.settingssuite.SettingsSuiteService

/** C-Gate round 1 fixes: stale scheduled-task loads and attachments staged while a send runs. */
@OptIn(ExperimentalCoroutinesApi::class)
class Wave12F2ReviewFixesTest {
    private val dispatcher = StandardTestDispatcher()

    @Before
    fun setUp() = Dispatchers.setMain(dispatcher)

    @After
    fun tearDown() = Dispatchers.resetMain()

    /** Answers each editor load only when the test completes its gate, in any order. */
    private class GatedEditorService(private val delegate: SettingsSuiteService = PreviewSettingsSuiteService()) :
        SettingsSuiteService by delegate {
        val gates = mutableListOf<CompletableDeferred<Unit>>()
        override suspend fun loadScheduledTaskEditorData(): M4CResult<ScheduledTaskEditorCatalog> {
            val gate = CompletableDeferred<Unit>().also { gates += it }
            gate.await()
            return delegate.loadScheduledTaskEditorData()
        }
    }

    @Test
    fun aLateLoadOfAnEarlierTaskNeverReplacesTheTaskOpenNow() = runTest(dispatcher) {
        val service = GatedEditorService()
        val vm = SettingsScheduledTaskEditorViewModel(service)
        vm.openEdit("task-daily-checks")
        runCurrent()
        vm.openEdit("task-webhook-triage")
        runCurrent()
        assertEquals(2, service.gates.size)

        service.gates[1].complete(Unit)
        advanceUntilIdle()
        assertEquals("task-webhook-triage", vm.uiState.value.draft?.task?.id)

        service.gates[0].complete(Unit)
        advanceUntilIdle()
        assertEquals("task-webhook-triage", vm.uiState.value.editingTaskId)
        assertEquals("task-webhook-triage", vm.uiState.value.draft?.task?.id)

        // Opening a new task after an edit drops the edit's late answer too.
        vm.openEdit("task-daily-checks")
        runCurrent()
        vm.openNew()
        runCurrent()
        service.gates[3].complete(Unit)
        advanceUntilIdle()
        service.gates[2].complete(Unit)
        advanceUntilIdle()
        assertEquals(null, vm.uiState.value.draft?.task?.id)
    }

    @Test
    fun aFinishedSendRemovesOnlyTheAttachmentsItCarried() = runTest(dispatcher) {
        val upload = CompletableDeferred<Unit>()
        val delegate = PreviewGoatBotFullService(initial = GoatBotFullFixtures.snapshot(0L), clock = { 0L })
        val service = object : GoatBotFullService by delegate {
            override suspend fun uploadAttachments(attachments: List<GoatBotDraftAttachment>): M4CResult<List<GoatBotDraftAttachment>> {
                upload.await()
                return delegate.uploadAttachments(attachments)
            }
        }
        val vm = GoatBotFullViewModel(service = service, clock = { 0L })
        vm.load()
        advanceUntilIdle()
        val a = GoatBotDraftAttachment("a", "a.png", "image/png", 10, uriString = "content://media/a")
        val b = GoatBotDraftAttachment("b", "b.pdf", "application/pdf", 20, uriString = "content://docs/b")
        vm.addAttachments(listOf(a))
        vm.updateComposer("Here is the screenshot")
        vm.send()
        runCurrent()
        vm.addAttachments(listOf(b))
        upload.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("b"), vm.uiState.value.attachments.map { it.id })
    }
}
