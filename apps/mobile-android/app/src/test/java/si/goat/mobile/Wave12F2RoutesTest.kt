package si.goat.mobile

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import si.goat.mobile.core.PreviewGoatCoreClient
import si.goat.mobile.features.settings.M4CResult
import si.goat.mobile.features.settings.M4CServiceError
import si.goat.mobile.features.settingssuite.EnvironmentCapabilities
import si.goat.mobile.features.settingssuite.EnvironmentDetailSummary
import si.goat.mobile.features.settingssuite.EnvironmentProviderAdvisory
import si.goat.mobile.features.settingssuite.EnvironmentProviderInfo
import si.goat.mobile.features.settingssuite.EnvironmentProviderUpdateState
import si.goat.mobile.features.settingssuite.MobileHubDisabledReason
import si.goat.mobile.features.settingssuite.PreviewSettingsSuiteService
import si.goat.mobile.features.settingssuite.SettingsEnvironmentDetailViewModel
import si.goat.mobile.features.settingssuite.UnconfiguredSettingsSuiteService
import si.goat.mobile.features.settingssuite.WORKTREE_CLEANUP_OFF
import si.goat.mobile.features.settingssuite.canUpdateEnvironmentProvider
import si.goat.mobile.features.settingssuite.evaluateMobileHubCandidate
import si.goat.mobile.features.settingssuite.hubConfirmDialogCopy
import si.goat.mobile.features.settingssuite.hubDisabledReasonCopy
import si.goat.mobile.features.settingssuite.isSleepProneMachine
import si.goat.mobile.features.settingssuite.parseWorktreeCleanupNumber
import si.goat.mobile.features.settingssuite.registerSettingsSuite
import si.goat.mobile.features.settingssuite.sessionPermissionsUnavailableMessage
import si.goat.mobile.features.settingssuite.supportsEnvironmentUpdate
import si.goat.mobile.navigation.GoatDestinationRegistry
import si.goat.mobile.navigation.GoatRoute
import si.goat.mobile.navigation.GoatRouteName

/**
 * Wave 12F follow-up worker w6: SettingsEnvironmentDetail and SettingsScheduledTask* routes
 * (parity report P3-C, backing N3-14 and U4-16).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class Wave12F2RoutesTest {
    private val dispatcher = StandardTestDispatcher()

    @Before fun setUp() { Dispatchers.setMain(dispatcher) }

    @After fun tearDown() { Dispatchers.resetMain() }

    @Test
    fun registersEnvironmentDetailTypedRoute() {
        val registry = GoatDestinationRegistry().apply {
            registerSettingsSuite(PreviewGoatCoreClient())
        }
        assertTrue(registry.isRegistered(GoatRouteName.SettingsEnvironmentDetail))
        assertTrue(registry.canDraw(GoatRoute.SettingsEnvironmentDetail("env-studio")))
    }

    @Test
    fun hubCandidateEvaluationMatchesRnPolicyAndCopy() {
        val studio = EnvironmentDetailSummary(
            environmentId = "env-studio",
            label = "Studio Mac",
            connected = true,
            enabled = true,
            machineKind = "desktop",
            outdated = false,
        )
        val macbook = EnvironmentDetailSummary(
            environmentId = "env-air",
            label = "MacBook Air",
            connected = true,
            enabled = true,
            machineKind = "laptop",
            outdated = false,
        )
        val disabledBox = studio.copy(environmentId = "env-off", label = "Build Box", enabled = false)
        val outdatedBox = studio.copy(environmentId = "env-old", label = "Old Box", outdated = true)
        val offlineBox = studio.copy(environmentId = "env-down", label = "Down Box", connected = false)

        val currentEval = evaluateMobileHubCandidate(studio, studio)
        assertTrue(currentEval.isCurrentHub)
        assertFalse(currentEval.canSetAsHub)
        assertEquals(MobileHubDisabledReason.ALREADY_HUB, currentEval.disabledReason)

        val laptopEval = evaluateMobileHubCandidate(macbook, studio)
        assertFalse(laptopEval.isCurrentHub)
        assertTrue(laptopEval.canSetAsHub)
        assertTrue(laptopEval.sleepProne)
        assertTrue(isSleepProneMachine("MacBook Air", null))
        assertFalse(isSleepProneMachine("Studio Mac", "desktop"))

        val confirmOnline = hubConfirmDialogCopy(macbook.label, studio.label, laptopEval)
        assertEquals("Set MacBook Air as Hub?", confirmOnline.title)
        assertTrue(confirmOnline.message.contains("Move primary Hub routing from Studio Mac to MacBook Air?"))
        assertTrue(confirmOnline.message.contains("Laptops sleep when closed."))

        val offlineHubEval = evaluateMobileHubCandidate(macbook, studio.copy(connected = false))
        assertTrue(offlineHubEval.currentHubOffline)
        val confirmOffline = hubConfirmDialogCopy(macbook.label, studio.label, offlineHubEval)
        assertTrue(confirmOffline.message.contains("Studio Mac is currently offline. Make MacBook Air your primary Hub?"))

        assertEquals("Enable this machine before setting it as Hub.", hubDisabledReasonCopy(evaluateMobileHubCandidate(disabledBox, studio).disabledReason!!))
        assertEquals("Update GOAT on this machine before setting it as Hub.", hubDisabledReasonCopy(evaluateMobileHubCandidate(outdatedBox, studio).disabledReason!!))
        assertEquals("Connect this machine before setting it as Hub.", hubDisabledReasonCopy(evaluateMobileHubCandidate(offlineBox, studio).disabledReason!!))
        assertEquals(
            "This environment did not accept your session. Reconnect to try again.",
            sessionPermissionsUnavailableMessage(connected = true, failed = false, rejected = true),
        )
    }

    @Test
    fun worktreeCleanupNumberValidationAndTurnOffMatchRn() {
        assertEquals(null, parseWorktreeCleanupNumber("", 1000).getOrThrow())
        assertEquals(null, parseWorktreeCleanupNumber("   ", 1000).getOrThrow())
        assertEquals(10, parseWorktreeCleanupNumber("10", 1000).getOrThrow())
        assertTrue(parseWorktreeCleanupNumber("0", 1000).isFailure)
        assertTrue(parseWorktreeCleanupNumber("1001", 1000).isFailure)
        assertTrue(parseWorktreeCleanupNumber("3.5", 1000).isFailure)
        assertTrue(parseWorktreeCleanupNumber("abc", 1000).isFailure)

        assertNull(WORKTREE_CLEANUP_OFF.worktreeKeepRecent)
        assertNull(WORKTREE_CLEANUP_OFF.worktreeAfterDays)
        assertEquals(false, WORKTREE_CLEANUP_OFF.worktreeOnArchive)
    }

    @Test
    fun hostUpdateAndProviderMaintenanceRulesMatchRn() {
        assertTrue(supportsEnvironmentUpdate(EnvironmentCapabilities(serverSelfUpdate = "binary")))
        assertFalse(supportsEnvironmentUpdate(EnvironmentCapabilities(serverSelfUpdate = "desktop-managed", desktopAppUpdate = false)))
        assertTrue(supportsEnvironmentUpdate(EnvironmentCapabilities(serverSelfUpdate = "desktop-managed", desktopAppUpdate = true)))
        assertFalse(supportsEnvironmentUpdate(EnvironmentCapabilities(serverSelfUpdate = null)))

        val updatable = EnvironmentProviderInfo(
            instanceId = "codex",
            driver = "codex",
            displayName = "Codex",
            enabled = true,
            installed = true,
            version = "1.0.0",
            status = "ready",
            versionAdvisory = EnvironmentProviderAdvisory(status = "behind_latest", latestVersion = "1.1.0", canUpdate = true),
        )
        assertTrue(canUpdateEnvironmentProvider(updatable))
        assertFalse(canUpdateEnvironmentProvider(updatable.copy(installed = false)))
        assertFalse(canUpdateEnvironmentProvider(updatable.copy(updateState = EnvironmentProviderUpdateState(status = "running"))))
        assertFalse(canUpdateEnvironmentProvider(updatable.copy(compatibilityLatestStatus = "broken")))
    }

    @Test
    fun environmentDetailViewModelLoadsPromotesHubUpdatesCleanupChecksHostAndRefreshesProviders() = runTest(dispatcher) {
        val service = PreviewSettingsSuiteService()
        val missingVm = SettingsEnvironmentDetailViewModel("env-missing", service)
        missingVm.load()
        advanceUntilIdle()
        assertEquals("Environment", missingVm.uiState.value.title)
        assertTrue(missingVm.uiState.value.isMissing)

        val studioVm = SettingsEnvironmentDetailViewModel("env-studio", service)
        studioVm.load()
        advanceUntilIdle()
        assertEquals("Studio Mac", studioVm.uiState.value.title)
        assertTrue(studioVm.uiState.value.hubCandidate!!.isCurrentHub)
        assertNotNull("Preview is marked seen on load", studioVm.uiState.value.detail?.worktreePreview?.seenAt)
        studioVm.confirmWorktreeCleanupNow()
        advanceUntilIdle()
        assertNull(studioVm.uiState.value.detail?.worktreePreview)

        val codex = studioVm.uiState.value.detail!!.providers.first { it.instanceId == "codex" }
        assertTrue(canUpdateEnvironmentProvider(codex))
        studioVm.updateProvider(codex)
        advanceUntilIdle()
        assertEquals("1.3.0", studioVm.uiState.value.detail!!.providers.first { it.instanceId == "codex" }.version)

        val buildVm = SettingsEnvironmentDetailViewModel("env-build", service)
        buildVm.load()
        advanceUntilIdle()
        assertEquals("Build Box", buildVm.uiState.value.title)
        assertFalse(buildVm.uiState.value.hubCandidate!!.isCurrentHub)
        assertTrue(buildVm.uiState.value.hubCandidate!!.canSetAsHub)

        buildVm.requestSetAsHub()
        assertEquals("Set Build Box as Hub?", buildVm.uiState.value.pendingHubConfirm?.title)
        buildVm.confirmSetAsHub()
        advanceUntilIdle()
        assertTrue(buildVm.uiState.value.hubCandidate!!.isCurrentHub)
        assertEquals("Build Box is now your Hub.", buildVm.uiState.value.notice)

        buildVm.updateWorktreeKeepRecent("12")
        advanceUntilIdle()
        assertEquals(12, buildVm.uiState.value.detail?.worktreeCleanup?.worktreeKeepRecent)
        buildVm.turnOffWorktreeCleanup()
        advanceUntilIdle()
        assertNull(buildVm.uiState.value.detail?.worktreeCleanup?.worktreeKeepRecent)
        assertEquals(false, buildVm.uiState.value.detail?.worktreeCleanup?.worktreeOnArchive)

        buildVm.checkForUpdates()
        advanceUntilIdle()
        val available = buildVm.uiState.value.checkedRelease?.targetVersion
        assertEquals("2.0.1", available)
        buildVm.requestServerUpdate()
        assertEquals("Update Build Box?", buildVm.uiState.value.pendingServerUpdateConfirm?.title)
        buildVm.confirmServerUpdate()
        advanceUntilIdle()
        assertEquals("Updated to 2.0.1.", buildVm.uiState.value.notice)
        assertEquals("2.0.1", buildVm.uiState.value.detail?.serverVersion)

        buildVm.refreshProviders()
        advanceUntilIdle()
        assertEquals("Provider status refreshed.", buildVm.uiState.value.notice)
    }

    @Test
    fun unconfiguredServiceFailsAsNotAttachedForEnvironmentDetailCalls() = runTest(dispatcher) {
        val service = UnconfiguredSettingsSuiteService()
        assertTrue((service.loadEnvironmentDetail("env-studio") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.setEnvironmentAsHub("env-build") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.reconnectEnvironment("env-studio") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.setEnvironmentEnabled("env-studio", false) as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.removeEnvironment("env-studio") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.updateWorktreeCleanup("env-studio", WORKTREE_CLEANUP_OFF) as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.respondWorktreeCleanupPreview("env-studio", "p1", "seen") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.checkEnvironmentUpdate("env-studio") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.updateEnvironmentServer("env-studio", "2.0.1") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.refreshEnvironmentProviders("env-studio") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
        assertTrue((service.updateEnvironmentProvider("env-studio", "codex", "codex") as M4CResult.Failure).error is M4CServiceError.CoreBindingNotAttached)
    }
}
