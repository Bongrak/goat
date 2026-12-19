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
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import si.goat.mobile.core.PreviewGoatCoreClient
import si.goat.mobile.features.settings.M4CResult
import si.goat.mobile.features.settings.M4CServiceError
import si.goat.mobile.features.settingssuite.PreviewSettingsSuiteService
import si.goat.mobile.features.settingssuite.SettingsCrashRecord
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsCopy
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsCrashState
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsSnapshot
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsViewModel
import si.goat.mobile.features.settingssuite.SettingsStartupCrashLogStatus
import si.goat.mobile.features.settingssuite.SettingsSuiteService
import si.goat.mobile.features.settingssuite.SettingsTarget
import si.goat.mobile.features.settingssuite.UnconfiguredSettingsSuiteService
import si.goat.mobile.features.settingssuite.registerSettingsSuite
import si.goat.mobile.features.settingssuite.settingsActions
import si.goat.mobile.navigation.GoatDestinationRegistry
import si.goat.mobile.navigation.GoatNavigationState
import si.goat.mobile.navigation.GoatNavigator
import si.goat.mobile.navigation.GoatRouteName

/** Wave 12F2 worker w2 system tests: N3-04/U4-23, N3-05, N3-11 (licenses), N3-03 (system empty states). */
@OptIn(ExperimentalCoroutinesApi::class)
class Wave12F2SystemTest {
    private val dispatcher = StandardTestDispatcher()

    @Before
    fun setUp() {
        Dispatchers.setMain(dispatcher)
    }

    @After
    fun tearDown() {
        Dispatchers.resetMain()
    }

    @Test
    fun n304DiagnosticsRouteRegisteredAndOpenableFromAbout() = runTest(dispatcher) {
        val registry = GoatDestinationRegistry().apply { registerSettingsSuite(PreviewGoatCoreClient()) }
        assertTrue(registry.isRegistered(GoatRouteName.SettingsDiagnostics))
        val navigator = GoatNavigator(GoatNavigationState(), registry, onUnregisteredRoute = {})
        val actions = settingsActions(navigator) {}
        assertTrue(actions.canOpen(SettingsTarget.Diagnostics))
        actions.open(SettingsTarget.Diagnostics)
        advanceUntilIdle()
        assertEquals(listOf(GoatRouteName.SettingsDiagnostics), navigator.stack.map { it.route.name })
    }

    @Test
    fun n304UnconfiguredDiagnosticsFailsAsNotAttachedAndShowsUnavailable() = runTest(dispatcher) {
        val unconfigured = UnconfiguredSettingsSuiteService()
        val raw = unconfigured.loadDiagnostics()
        assertTrue(raw is M4CResult.Failure)
        assertTrue((raw as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)

        val vm = SettingsDiagnosticsViewModel(unconfigured)
        vm.load()
        advanceUntilIdle()
        assertEquals(SettingsDiagnosticsCrashState.Unavailable, vm.uiState.value.crashState)
        assertFalse(vm.uiState.value.canCopyCrashReport)
        assertFalse(vm.uiState.value.canCopyStreamReport)
    }

    @Test
    fun n304DiagnosticsStatesCopyReportsAndLabelsMatchRn() = runTest(dispatcher) {
        val gate = CompletableDeferred<M4CResult<SettingsDiagnosticsSnapshot>>()
        val delegate = PreviewSettingsSuiteService()
        val deferredService = object : SettingsSuiteService by delegate {
            override suspend fun loadDiagnostics(): M4CResult<SettingsDiagnosticsSnapshot> = gate.await()
        }
        val vm = SettingsDiagnosticsViewModel(deferredService)
        vm.load()
        runCurrent()
        assertEquals(SettingsDiagnosticsCrashState.Loading, vm.uiState.value.crashState)
        assertFalse(vm.uiState.value.canCopyCrashReport)
        assertEquals("Copy crash report", vm.uiState.value.copyCrashLabel)
        assertEquals("Copy stream report", vm.uiState.value.copyStreamLabel)

        val preview = delegate.loadDiagnostics() as M4CResult.Success
        gate.complete(preview)
        advanceUntilIdle()

        val emptyState = vm.uiState.value.crashState as SettingsDiagnosticsCrashState.Empty
        assertEquals("No JavaScript error has closed the app in the last 7 days.", emptyState.detail)
        assertEquals(preview.value.streamLines, vm.uiState.value.streamLines)
        assertTrue(vm.uiState.value.canCopyCrashReport)
        assertTrue(vm.uiState.value.canCopyStreamReport)

        val copied = mutableListOf<String>()
        assertTrue(vm.copyCrashReport { copied += it; true })
        assertEquals("Copied", vm.uiState.value.copyCrashLabel)
        assertEquals("Copy stream report", vm.uiState.value.copyStreamLabel)
        assertTrue(vm.copyStreamReport { copied += it; true })
        assertEquals("Copied", vm.uiState.value.copyStreamLabel)
        assertEquals(listOf(preview.value.crashReportText, preview.value.streamReportText), copied)

        // Populated records + unavailable recordedLog + empty detail variants
        val record = SettingsCrashRecord(
            timestampMillis = 1_700_000_000_000L,
            timestampLabel = "Nov 14, 2023",
            description = "TypeError: undefined is not a function",
            frames = listOf("render (App.js:12)", "commit (React.js:99)"),
            detail = "Description: TypeError: undefined is not a function",
        )
        val formatted = SettingsDiagnosticsCopy.formatCrashReport(listOf(record), "2.0.0", "42")
        assertTrue(formatted.startsWith("GOAT 2.0.0 (42)"))
        assertTrue(formatted.contains("2023-11-14T22:13:20.000Z"))
        assertTrue(formatted.contains(record.detail))

        val recordsVm = SettingsDiagnosticsViewModel(
            PreviewSettingsSuiteService(
                diagnosticsSnapshot = SettingsDiagnosticsSnapshot(
                    records = listOf(record),
                    startupLog = SettingsStartupCrashLogStatus.KEPT,
                    recordedLog = true,
                    streamLines = emptyList(),
                    crashReportText = formatted,
                    streamReportText = "stream",
                ),
            ),
        )
        recordsVm.load()
        advanceUntilIdle()
        assertEquals(SettingsDiagnosticsCrashState.Records(listOf(record)), recordsVm.uiState.value.crashState)

        val unreadableVm = SettingsDiagnosticsViewModel(
            PreviewSettingsSuiteService(
                diagnosticsSnapshot = SettingsDiagnosticsSnapshot(
                    records = emptyList(),
                    startupLog = SettingsStartupCrashLogStatus.UNREADABLE,
                    recordedLog = false,
                    streamLines = emptyList(),
                    crashReportText = "empty",
                    streamReportText = "stream",
                ),
            ),
        )
        unreadableVm.load()
        advanceUntilIdle()
        assertEquals(SettingsDiagnosticsCrashState.Unavailable, unreadableVm.uiState.value.crashState)
        assertTrue(unreadableVm.uiState.value.canCopyCrashReport)

        assertEquals(
            "No JavaScript error has closed the app in the last 7 days. Errors during launch are kept only in store and TestFlight builds.",
            SettingsDiagnosticsCopy.emptyCrashLogDetail(SettingsStartupCrashLogStatus.DISABLED),
        )
        assertEquals(
            "No JavaScript error has closed the app in the last 7 days. The launch crash log could not be read.",
            SettingsDiagnosticsCopy.emptyCrashLogDetail(SettingsStartupCrashLogStatus.UNREADABLE),
        )
    }
}
