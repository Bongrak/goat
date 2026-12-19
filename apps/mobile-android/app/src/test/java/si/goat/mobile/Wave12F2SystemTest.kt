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
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import si.goat.mobile.core.PreviewGoatCoreClient
import si.goat.mobile.features.settings.M4CResult
import si.goat.mobile.features.settings.M4CServiceError
import si.goat.mobile.features.settingssuite.LegalDocumentUrl
import si.goat.mobile.features.settingssuite.PreviewSettingsSuiteService
import si.goat.mobile.features.settingssuite.SettingsActionEffect
import si.goat.mobile.features.settingssuite.SettingsControl
import si.goat.mobile.features.settingssuite.SettingsControlIds
import si.goat.mobile.features.settingssuite.SettingsCrashRecord
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsCopy
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsCrashState
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsSnapshot
import si.goat.mobile.features.settingssuite.SettingsDiagnosticsViewModel
import si.goat.mobile.features.settingssuite.SettingsEnvironment
import si.goat.mobile.features.settingssuite.SettingsEnvironmentKind
import si.goat.mobile.features.settingssuite.SettingsLegalCopy
import si.goat.mobile.features.settingssuite.SettingsLegalUiState
import si.goat.mobile.features.settingssuite.SettingsLicense
import si.goat.mobile.features.settingssuite.SettingsLicenseCatalog
import si.goat.mobile.features.settingssuite.SettingsLicenseCopy
import si.goat.mobile.features.settingssuite.SettingsLicensesLoadState
import si.goat.mobile.features.settingssuite.SettingsLicensesViewModel
import si.goat.mobile.features.settingssuite.SettingsPageUi
import si.goat.mobile.features.settingssuite.SettingsPages
import si.goat.mobile.features.settingssuite.SettingsProviderAccount
import si.goat.mobile.features.settingssuite.SettingsRoute
import si.goat.mobile.features.settingssuite.SettingsStartupCrashLogStatus
import si.goat.mobile.features.settingssuite.SettingsSuiteFixtures
import si.goat.mobile.features.settingssuite.SettingsSuiteService
import si.goat.mobile.features.settingssuite.SettingsTarget
import si.goat.mobile.features.settingssuite.UnconfiguredSettingsSuiteService
import si.goat.mobile.features.settingssuite.registerSettingsSuite
import si.goat.mobile.features.settingssuite.settingsActions
import si.goat.mobile.navigation.GoatDestinationRegistry
import si.goat.mobile.navigation.GoatNavigationState
import si.goat.mobile.navigation.GoatNavigator
import si.goat.mobile.navigation.GoatRoute
import si.goat.mobile.navigation.GoatRouteName
import si.goat.mobile.navigation.GoatRoutePresentation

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

    @Test
    fun n305LegalModalRegisteredFourLinkPageRemovedAndAboutOrderMatchesRn() = runTest(dispatcher) {
        val registry = GoatDestinationRegistry().apply { registerSettingsSuite(PreviewGoatCoreClient()) }
        assertTrue(registry.isRegistered(GoatRouteName.SettingsLegal))
        assertEquals(GoatRoutePresentation.FullScreenModal, GoatRoute.SettingsLegal.presentation)

        val navigator = GoatNavigator(GoatNavigationState(), registry, onUnregisteredRoute = {})
        val actions = settingsActions(navigator) {}
        assertTrue(actions.canOpen(SettingsTarget.Legal))
        assertTrue(actions.canOpen(SettingsTarget.Page(SettingsRoute.LEGAL)))
        actions.open(SettingsTarget.Page(SettingsRoute.LEGAL))
        advanceUntilIdle()
        assertEquals(listOf(GoatRoute.SettingsLegal), navigator.stack.map { it.route })

        val snapshot = SettingsSuiteFixtures.snapshot()
        val legalPage = SettingsPages.build(SettingsRoute.LEGAL, snapshot, SettingsPageUi())
        assertTrue("Invented 4-link legal page must be deleted", legalPage.sections.isEmpty())

        val about = SettingsPages.build(SettingsRoute.ABOUT, snapshot, SettingsPageUi())
        assertEquals(listOf("App"), about.sections.map { it.title })
        val labels = about.sections.single().controls.map { control ->
            when (control) {
                is SettingsControl.Navigate -> control.label
                is SettingsControl.Action -> control.label
                is SettingsControl.Info -> control.label
                else -> control.id
            }
        }
        assertEquals(
            listOf(
                "Storage on this device",
                "Diagnostics",
                "Open source licenses",
                "Legal",
                "Version",
            ),
            labels,
        )
        val diagnostics = about.sections.single().controls[1] as SettingsControl.Action
        assertEquals(SettingsControlIds.ABOUT_DIAGNOSTICS, diagnostics.id)
        assertEquals(SettingsActionEffect.External(SettingsControlIds.ABOUT_DIAGNOSTICS), diagnostics.effect)
    }

    @Test
    fun n305LegalUrlAllowListAndWebViewStateTransitionsMatchRn() {
        assertEquals("https://goat-si.github.io/goat/legal", LegalDocumentUrl.LEGAL_URL)
        assertTrue(LegalDocumentUrl.isLegalDocumentUrl("https://goat-si.github.io/goat/legal"))
        assertTrue(LegalDocumentUrl.isLegalDocumentUrl("https://goat-si.github.io/goat/privacy-policy/"))
        assertTrue(LegalDocumentUrl.isLegalDocumentUrl("https://goat-si.github.io/goat/terms-of-service?ref=app"))
        assertTrue(LegalDocumentUrl.isLegalDocumentUrl("https://goat-si.github.io/goat/security-policy#top"))
        assertFalse(LegalDocumentUrl.isLegalDocumentUrl("https://example.com/legal"))
        assertFalse(LegalDocumentUrl.isLegalDocumentUrl("javascript:alert(1)"))
        assertTrue(LegalDocumentUrl.isAllowedExternalScheme("https://example.com"))
        assertTrue(LegalDocumentUrl.isAllowedExternalScheme("mailto:support@trygoat.ai"))
        assertFalse(LegalDocumentUrl.isAllowedExternalScheme("javascript:alert(1)"))

        var ui = SettingsLegalUiState()
        assertTrue(ui.isInitialLoading)
        assertEquals(LegalDocumentUrl.LEGAL_URL, ui.safeExternalUrl)

        ui = ui.onLoadStart().onLoadProgress(0.4f)
        assertTrue(ui.showProgressStrip)
        ui = ui.onLoadEnd(LegalDocumentUrl.PRIVACY_POLICY_URL)
        assertFalse(ui.isInitialLoading)
        assertFalse(ui.showProgressStrip)
        assertEquals(LegalDocumentUrl.PRIVACY_POLICY_URL, ui.safeExternalUrl)

        // Non-legal HTTP error is ignored; legal HTTP error shows RN status copy.
        ui = ui.onHttpError(500, "https://example.com/other")
        assertEquals(null, ui.loadError)
        ui = ui.onHttpError(503, LegalDocumentUrl.LEGAL_URL)
        assertEquals("The server returned status 503.", ui.loadError)
        assertEquals("Couldn't load Legal", SettingsLegalCopy.errorTitle())

        val retried = ui.retry()
        assertEquals(null, retried.loadError)
        assertEquals(1, retried.reloadKey)
        assertTrue(retried.isInitialLoading)

        val fallbackErr = retried.onError("")
        assertEquals("The page could not be loaded.", fallbackErr.loadError)
    }

    @Test
    fun n311LicenseRoutesRegisteredSearchGroupingAndDetailLookupMatchRn() = runTest(dispatcher) {
        val registry = GoatDestinationRegistry().apply { registerSettingsSuite(PreviewGoatCoreClient()) }
        assertTrue(registry.isRegistered(GoatRouteName.SettingsOpenSourceLicenses))
        assertTrue(registry.isRegistered(GoatRouteName.SettingsOpenSourceLicense))

        val navigator = GoatNavigator(GoatNavigationState(), registry, onUnregisteredRoute = {})
        val actions = settingsActions(navigator) {}
        val demoEntries = SettingsSuiteFixtures.licenses()
        assertTrue(demoEntries.any { it.name.contains("androidx") })
        assertTrue(demoEntries.any { it.name.contains("compose") })
        assertTrue(demoEntries.any { it.name.contains("kotlin-stdlib") })
        assertTrue(demoEntries.any { it.name.contains("kotlinx-coroutines") })
        assertTrue(demoEntries.any { it.name.contains("jna") && it.license.contains("LGPL") })

        val targetKey = demoEntries.first().entryKey
        assertTrue(actions.canOpen(SettingsTarget.License(targetKey)))
        actions.open(SettingsTarget.License(targetKey))
        advanceUntilIdle()
        assertEquals(listOf(GoatRoute.SettingsOpenSourceLicense(targetKey)), navigator.stack.map { it.route })

        // Unconfigured service fails as not attached -> unavailable state
        val unconfigured = UnconfiguredSettingsSuiteService()
        val raw = unconfigured.loadLicenses()
        assertTrue(raw is M4CResult.Failure)
        assertTrue((raw as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)

        val unconfiguredVm = SettingsLicensesViewModel(unconfigured)
        unconfiguredVm.load()
        advanceUntilIdle()
        assertEquals(SettingsLicensesLoadState.Unavailable, unconfiguredVm.uiState.value.loadState)
        assertEquals(null, unconfiguredVm.uiState.value.entryFor(targetKey))

        // Preview service loads entries, filters by multi-term query, groups, and resolves detail
        val vm = SettingsLicensesViewModel(PreviewSettingsSuiteService())
        vm.load()
        advanceUntilIdle()
        assertTrue(vm.uiState.value.loadState is SettingsLicensesLoadState.Loaded)
        assertEquals(listOf("AndroidX", "Jetpack Compose", "Kotlin", "Native"), vm.uiState.value.groupedEntries.map { it.first })

        vm.setQuery("kotlin coroutines")
        assertEquals(listOf("org.jetbrains.kotlinx:kotlinx-coroutines-android"), vm.uiState.value.filteredEntries.map { it.name })

        vm.setQuery("no-such-package")
        assertTrue(vm.uiState.value.filteredEntries.isEmpty())
        assertTrue(vm.uiState.value.groupedEntries.isEmpty())

        vm.setQuery("")
        val found = vm.uiState.value.entryFor(targetKey)
        assertEquals(demoEntries.first(), found)
        assertEquals("1.15.0 \u00B7 Apache-2.0 \u00B7 Android", found!!.detailSubtitle)
        assertEquals("https://developer.android.com/jetpack/androidx/releases/core", found.safeSourceUrl)
        assertEquals(null, vm.uiState.value.entryFor("missing-entry-key"))

        assertEquals("Search packages", SettingsLicenseCopy.SEARCH_PLACEHOLDER)
        assertEquals("Search open-source licenses", SettingsLicenseCopy.SEARCH_A11Y)
        assertEquals("Clear package search", SettingsLicenseCopy.CLEAR_SEARCH_A11Y)
        assertEquals("No licenses match that search.", SettingsLicenseCopy.NO_MATCH)
        assertEquals("License notices are unavailable in this build.", SettingsLicenseCopy.BUILD_UNAVAILABLE)
        assertEquals("License notice", SettingsLicenseCopy.DETAIL_TITLE)
        assertEquals("This license notice is unavailable.", SettingsLicenseCopy.NOTICE_UNAVAILABLE)
        assertEquals("Project source", SettingsLicenseCopy.PROJECT_SOURCE)
        assertEquals("Device tools", SettingsLicenseCatalog.localizedBundle("device-tools"))
    }

    @Test
    fun n303SystemEmptyStatesExposeCopyWithoutEmptySectionSuppression() {
        val base = SettingsSuiteFixtures.snapshot()

        // Provider accounts: no connected V1 environment -> empty sections + RN empty copy
        val disconnectedProviders = SettingsPages.build(
            SettingsRoute.PROVIDER_ACCOUNTS,
            base.copy(environments = emptyList(), providers = emptyList()),
            SettingsPageUi(),
        )
        assertTrue(disconnectedProviders.sections.isEmpty())
        assertEquals("No connected environment", disconnectedProviders.emptyTitle)
        assertEquals("Select a connected environment.", disconnectedProviders.emptyDetail)

        // Provider accounts: connected V1 environment with no accounts -> empty sections + RN copy
        val connectedV1 = SettingsEnvironment("v1-1", "Dev Box", SettingsEnvironmentKind.V1, connected = true)
        val connectedEmptyProviders = SettingsPages.build(
            SettingsRoute.PROVIDER_ACCOUNTS,
            base.copy(environments = listOf(connectedV1), providers = emptyList()),
            SettingsPageUi(),
        )
        assertTrue(connectedEmptyProviders.sections.isEmpty())
        assertEquals("Other providers can be configured in web or desktop Settings.", connectedEmptyProviders.emptyTitle)
        assertNull(connectedEmptyProviders.emptyDetail)

        // Provider accounts: connected V1 environment with accounts -> titled section, no empty copy
        val populatedProviders = SettingsPages.build(
            SettingsRoute.PROVIDER_ACCOUNTS,
            base.copy(
                environments = listOf(connectedV1),
                providers = listOf(SettingsProviderAccount("codex", "Codex", "avery@example.com", signedIn = true)),
            ),
            SettingsPageUi(),
        )
        assertEquals(listOf("Dev Box"), populatedProviders.sections.map { it.title })
        assertNull(populatedProviders.emptyTitle)

        // Client storage: empty caches -> RN No cached data copy + disabled Clear caches action + footer
        val emptyStorage = SettingsPages.build(
            SettingsRoute.CLIENT_STORAGE,
            base.copy(caches = emptyList()),
            SettingsPageUi(),
        )
        assertEquals("No cached data", emptyStorage.emptyTitle)
        assertEquals("Offline cache records will appear here after environments are used.", emptyStorage.emptyDetail)
        val actionsSection = emptyStorage.sections.single()
        assertEquals("Actions", actionsSection.title)
        assertEquals(
            "Clearing caches never removes environment connections, credentials, account data, or appearance preferences.",
            actionsSection.footer,
        )
        val clearAll = actionsSection.controls.single() as SettingsControl.Action
        assertEquals("Clear caches", clearAll.label)
        assertFalse(clearAll.enabled)

        // Licenses: empty build vs no search match vs grouped match
        val unavailableLicenses = SettingsPages.build(
            SettingsRoute.OPEN_SOURCE_LICENSES,
            base.copy(licenses = emptyList()),
            SettingsPageUi(),
        )
        assertTrue(unavailableLicenses.sections.isEmpty())
        assertEquals("License notices are unavailable in this build.", unavailableLicenses.emptyTitle)

        val sampleLicenses = listOf(
            SettingsLicense("androidx.core:core-ktx", "Apache-2.0", "AndroidX"),
            SettingsLicense("net.java.dev.jna:jna", "Apache-2.0 OR LGPL-2.1-or-later", "Native"),
        )
        val noMatchLicenses = SettingsPages.build(
            SettingsRoute.OPEN_SOURCE_LICENSES,
            base.copy(licenses = sampleLicenses),
            SettingsPageUi(licenseQuery = "nonexistent-pkg"),
        )
        assertTrue(noMatchLicenses.sections.isEmpty())
        assertEquals("No licenses match that search.", noMatchLicenses.emptyTitle)

        val matchedLicenses = SettingsPages.build(
            SettingsRoute.OPEN_SOURCE_LICENSES,
            base.copy(licenses = sampleLicenses),
            SettingsPageUi(licenseQuery = "jna"),
        )
        assertEquals(listOf("Native"), matchedLicenses.sections.map { it.title })
        assertNull(matchedLicenses.emptyTitle)
    }
}
