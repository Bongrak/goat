package si.goat.mobile

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.Dispatchers
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import si.goat.mobile.features.settings.M4CResult
import si.goat.mobile.features.settings.M4CServiceError
import si.goat.mobile.features.settingssuite.PreviewSettingsSuiteService
import si.goat.mobile.features.settingssuite.SettingsAccountDeletion
import si.goat.mobile.features.settingssuite.SettingsAccountState
import si.goat.mobile.features.settingssuite.SettingsActionEffect
import si.goat.mobile.features.settingssuite.SettingsAppearancePrefs
import si.goat.mobile.features.settingssuite.SettingsChecklist
import si.goat.mobile.features.settingssuite.SettingsChecklistStep
import si.goat.mobile.features.settingssuite.SettingsColorScheme
import si.goat.mobile.features.settingssuite.SettingsConfirmation
import si.goat.mobile.features.settingssuite.SettingsControl
import si.goat.mobile.features.settingssuite.SettingsControlIds
import si.goat.mobile.features.settingssuite.SettingsDeletionForm
import si.goat.mobile.features.settingssuite.SettingsEnvironment
import si.goat.mobile.features.settingssuite.SettingsEnvironmentKind
import si.goat.mobile.features.settingssuite.SettingsFollowUpBehavior
import si.goat.mobile.features.settingssuite.SettingsHub
import si.goat.mobile.features.settingssuite.SettingsHubInputs
import si.goat.mobile.features.settingssuite.SettingsHubSection
import si.goat.mobile.features.settingssuite.SettingsHubSectionRows
import si.goat.mobile.features.settingssuite.SettingsLocale
import si.goat.mobile.features.settingssuite.SettingsMutation
import si.goat.mobile.features.settingssuite.SettingsPageUi
import si.goat.mobile.features.settingssuite.SettingsPages
import si.goat.mobile.features.settingssuite.SettingsProjectGroup
import si.goat.mobile.features.settingssuite.SettingsProjectGrouping
import si.goat.mobile.features.settingssuite.SettingsRoute
import si.goat.mobile.features.settingssuite.SettingsScope
import si.goat.mobile.features.settingssuite.SettingsScopeFilter
import si.goat.mobile.features.settingssuite.SettingsSearch
import si.goat.mobile.features.settingssuite.SettingsSuiteFixtures
import si.goat.mobile.features.settingssuite.SettingsSuiteLoadState
import si.goat.mobile.features.settingssuite.SettingsSuiteService
import si.goat.mobile.features.settingssuite.SettingsSuiteSnapshot
import si.goat.mobile.features.settingssuite.SettingsSuiteViewModel
import si.goat.mobile.features.settingssuite.SettingsSurface
import si.goat.mobile.features.settingssuite.SettingsThemePalette
import si.goat.mobile.features.settingssuite.SettingsToolCallVisibility
import si.goat.mobile.features.settingssuite.StorageBytes

@OptIn(ExperimentalCoroutinesApi::class)
class Wave12FSettingsSuiteTest {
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
    fun s1DefaultPhoneHubOmitsGatedRows() {
        val visibility = SettingsSurface.resolve(emptyList(), SettingsScope())
        assertTrue(visibility.hostMode)
        assertTrue(visibility.showGoat2AccountRow)
        assertFalse(visibility.showHubDevicesRow)
        assertFalse(visibility.showServerSettingsSection)
        assertFalse(visibility.showScheduledTasksRow)
        assertFalse(visibility.showGoatConnectComingSoonRow)
        assertFalse(visibility.goatBotHomeSupported)

        val sections = SettingsHub.build(visibility, SettingsHubInputs())
        assertEquals(
            listOf(
                SettingsHubSection.CONNECTIONS,
                SettingsHubSection.INTERFACE,
                SettingsHubSection.AUTOMATIONS,
                SettingsHubSection.PROJECTS_AND_THREADS,
                SettingsHubSection.APP,
            ),
            sections.map { it.section },
        )
        assertEquals(listOf("Account", "Paired hosts", "Notifications"), labels(sections, SettingsHubSection.CONNECTIONS))
        assertEquals(listOf("Appearance", "Language", "Microphone"), labels(sections, SettingsHubSection.INTERFACE))
        assertEquals(listOf("Decision inbox"), labels(sections, SettingsHubSection.AUTOMATIONS))
        assertEquals(
            listOf("Project grouping", "Thread behavior", "Follow-ups", "Archived threads"),
            labels(sections, SettingsHubSection.PROJECTS_AND_THREADS),
        )
        assertEquals(listOf("About GOAT 2"), labels(sections, SettingsHubSection.APP))
        assertEquals("None", row(sections, "SettingsEnvironments").value)
        assertEquals("System default", row(sections, "SettingsLanguage").value)
        val flat = sections.flatMap { it.rows }.map { it.label }
        listOf(
            "Keyboard",
            "Navigation tabs",
            "Hub devices",
            "Scheduled tasks",
            "GOAT Bot",
            "Channels",
            "Connectors",
        ).forEach { assertFalse(flat.contains(it)) }
        assertTrue(SettingsRoute.entries.none { it.title == "Library" })
        assertEquals(
            listOf(
                SettingsChecklistStep.PAIR_MACHINE,
                SettingsChecklistStep.VERIFY_CONNECTION,
                SettingsChecklistStep.NOTIFICATIONS,
            ),
            SettingsChecklist.steps(visibility, computerUsePlatform = null),
        )
        assertFalse(
            SettingsChecklist.steps(visibility, computerUsePlatform = "other")
                .contains(SettingsChecklistStep.COMPUTER_USE),
        )
        assertTrue(
            SettingsChecklist.steps(visibility, computerUsePlatform = "macos")
                .contains(SettingsChecklistStep.COMPUTER_USE),
        )
        assertEquals("All setup steps complete", SettingsChecklist.progress(3, 3))
        assertEquals("1 of 3 complete", SettingsChecklist.progress(1, 3))
        assertEquals("Show checklist", SettingsChecklist.SHOW)
        assertEquals("Hide checklist", SettingsChecklist.HIDE)
        assertEquals("Reset progress", SettingsChecklist.RESET)
        assertEquals("Setup checklist", SettingsChecklist.HEADER)
        assertNull(SettingsChecklist.routeFor(SettingsChecklistStep.PAIR_MACHINE))
        assertEquals(SettingsRoute.PAIRED_HOSTS, SettingsChecklist.routeFor(SettingsChecklistStep.COMPUTER_USE))
        assertFalse(SettingsChecklist.visibleWhenQuery(" theme "))
        assertTrue(SettingsChecklist.visibleWhenQuery("   "))
    }

    @Test
    fun s2GatesScopeFilterMemoryAndDisabledServerRows() {
        val goat = env("studio", "Studio Mac", SettingsEnvironmentKind.GOAT2, connected = true, penTarget = "pen")
        val offlineV1 = env("legacy", "Legacy", SettingsEnvironmentKind.V1, connected = false)
        val mixed = SettingsSurface.resolve(
            listOf(goat, offlineV1),
            SettingsScope(selectedEnvironmentIds = setOf("legacy")),
        )
        assertFalse(mixed.hostMode)
        assertEquals(0, mixed.serverTargetCount)
        assertTrue(mixed.showServerSettingsSection)
        val disabled = SettingsHub.build(mixed, SettingsHubInputs())
        assertTrue(labels(disabled, SettingsHubSection.CONNECTIONS).contains("Hub devices"))
        assertTrue(labels(disabled, SettingsHubSection.AUTOMATIONS).contains("Scheduled tasks"))
        val provider = row(disabled, "SettingsProviderAccounts")
        assertTrue(provider.disabled)
        listOf(
            "SettingsEnvironmentNewThreads",
            "SettingsEnvironmentSourceControl",
            "SettingsEnvironmentAgentBehavior",
            "SettingsEnvironmentMaintenance",
        ).forEach { assertTrue(row(disabled, it).disabled) }

        val home = env("home", "Studio Mac", SettingsEnvironmentKind.GOAT2, supportsHome = true, connected = true)
        val withBot = SettingsSurface.resolve(listOf(home), SettingsScope())
        assertTrue(withBot.goatBotHomeSupported)
        assertEquals(
            listOf("GOAT Bot", "Channels", "Connectors", "Decision inbox"),
            labels(SettingsHub.build(withBot, SettingsHubInputs()), SettingsHubSection.AUTOMATIONS),
        )
        val legacy = SettingsSurface.resolve(listOf(home), SettingsScope(), legacyPrimarySelection = true)
        assertFalse(legacy.goatBotHomeSupported)

        val tabs = listOf("Bots", "Threads", "Inbox", "Library", "Archive")
        val overflow = SettingsHub.build(withBot, SettingsHubInputs(registeredTabs = tabs))
        assertEquals(SettingsHubSection.OVERFLOW, overflow.first().section)
        assertEquals(listOf("Archive"), overflow.first().rows.map { it.label })
        assertTrue(labels(overflow, SettingsHubSection.INTERFACE).contains("Navigation tabs"))
        val split = SettingsHub.build(withBot, SettingsHubInputs(registeredTabs = tabs, splitView = true))
        assertFalse(split.any { it.section == SettingsHubSection.OVERFLOW })
        assertTrue(labels(split, SettingsHubSection.INTERFACE).contains("Navigation tabs"))

        val project = SettingsHub.build(withBot, SettingsHubInputs(selectedProjectLabel = "goat2"))
        assertEquals("goat2", row(project, "SettingsProjectOverview").value)
        assertEquals("Overview", row(project, "SettingsProjectOverview").label)

        val blank = env("blank", "  ", SettingsEnvironmentKind.GOAT2, memoryReachable = true, connected = true)
        val hidden = env("hidden", "Hidden", SettingsEnvironmentKind.GOAT2, memoryReachable = false, connected = true)
        val v1 = env("v1", "Legacy Box", SettingsEnvironmentKind.V1, memoryReachable = true, connected = true)
        val memoryVisibility = SettingsSurface.resolve(listOf(goat.copy(memoryReachable = true), blank, hidden, v1), SettingsScope())
        val memoryHub = SettingsHub.build(memoryVisibility, SettingsHubInputs())
        val projectLabels = labels(memoryHub, SettingsHubSection.PROJECTS_AND_THREADS)
        assertTrue(projectLabels.contains("Memory · Studio Mac"))
        assertTrue(projectLabels.contains("Memory · Unknown device"))
        assertFalse(projectLabels.any { it.contains("Hidden") })
        assertEquals("memory-studio", row(memoryHub, "memory-studio").id)
        assertEquals("memory-blank", row(memoryHub, "memory-blank").id)
        val serverLabels = labels(memoryHub, SettingsHubSection.SERVER_SETTINGS)
        assertEquals("Memory · Legacy Box", serverLabels.first())
        assertEquals("memory-v1", row(memoryHub, "memory-v1").id)

        val cloud = SettingsSurface.resolve(listOf(v1), SettingsScope(), hasCloudConfig = true)
        assertTrue(cloud.showAccountRow)
        assertFalse(cloud.hostMode)
        val checklist = SettingsChecklist.steps(cloud, computerUsePlatform = null)
        assertTrue(checklist.contains(SettingsChecklistStep.ACCOUNT))
        assertTrue(checklist.contains(SettingsChecklistStep.PROVIDERS))
        assertEquals(SettingsRoute.PROVIDER_ACCOUNTS, SettingsChecklist.routeFor(SettingsChecklistStep.PROVIDERS))
        assertEquals(SettingsRoute.PAIRED_HOSTS, SettingsChecklist.routeFor(SettingsChecklistStep.ACCOUNT))

        val connect = SettingsSurface.resolve(listOf(v1), SettingsScope())
        assertTrue(connect.showGoatConnectComingSoonRow)
        val connectRow = row(SettingsHub.build(connect, SettingsHubInputs()), "goat-connect")
        assertEquals("GOAT Connect · Unavailable", connectRow.label)
        assertEquals("Connect with Tailscale for now.", connectRow.value)
        assertEquals("https://tailscale.com/kb/1017/install", connectRow.externalUrl)

        assertEquals("Settings scope", SettingsScopeFilter.MENU_TITLE)
        assertEquals("Filter settings environments and projects", SettingsScopeFilter.A11Y)
        assertEquals("All environments", SettingsScopeFilter.environmentsActionTitle(null, 2))
        assertEquals("1 environment", SettingsScopeFilter.environmentsActionTitle(1, 2))
        assertEquals("2 environments", SettingsScopeFilter.environmentsActionTitle(2, 3))
        val all = setOf("a", "b")
        assertNull(SettingsScopeFilter.select(SettingsScope(), setOf("a", "b", "nope"), all).selectedEnvironmentIds)
        assertEquals(setOf("a"), SettingsScopeFilter.select(SettingsScope(), setOf("a", "nope"), all).selectedEnvironmentIds)
        val groups = listOf(SettingsProjectGroup("app", "App", archived = true), SettingsProjectGroup("web", "Web"))
        assertEquals("All projects", SettingsScopeFilter.projectTitle(null, groups))
        assertEquals("Unavailable project", SettingsScopeFilter.projectTitle("missing", groups))
        assertEquals("App · Archived", SettingsScopeFilter.projectTitle("app", groups))
        assertEquals("Web", SettingsScopeFilter.projectTitle("web", groups))
    }

    @Test
    fun s3PairedHostsValue() {
        assertEquals("None", SettingsHub.pairedHostsValue(0, 0))
        assertEquals("2", SettingsHub.pairedHostsValue(2, 2))
        assertEquals("2 · 5 in fleet", SettingsHub.pairedHostsValue(2, 5))
    }

    @Test
    fun s4SearchFoldAndFilters() {
        assertEquals(SettingsSearch.fold("espanol"), SettingsSearch.fold("Español"))
        assertEquals(SettingsSearch.fold("espanol"), SettingsSearch.fold("\"Español\""))
        val visibility = SettingsSurface.resolve(emptyList(), SettingsScope())
        val hub = SettingsHub.build(visibility, SettingsHubInputs())
        assertEquals(hub.map { it.section }, SettingsSearch.filter(hub, "").map { it.section })
        assertEquals(listOf("Appearance"), labels(SettingsSearch.filter(hub, "APPEARANCE"), SettingsHubSection.INTERFACE))
        assertEquals("SettingsEnvironments", row(SettingsSearch.filter(hub, "machines"), "SettingsEnvironments").id)
        assertEquals("SettingsEnvironments", row(SettingsSearch.filter(hub, "tailscale"), "SettingsEnvironments").id)
        assertTrue(SettingsSearch.filter(hub, "cron").isEmpty())
        assertTrue(SettingsSearch.filter(hub, "zzznonexistentquery999").isEmpty())
        assertEquals("No results", SettingsSearch.EMPTY_TITLE)
        assertEquals("No settings match \u201Cfoo\u201D.", SettingsSearch.emptyDetail("  foo "))

        val v1 = env("v1", "Legacy", SettingsEnvironmentKind.V1, connected = true)
        val gated = SettingsHub.build(SettingsSurface.resolve(listOf(v1), SettingsScope()), SettingsHubInputs())
        assertEquals("Scheduled tasks", row(SettingsSearch.filter(gated, "cron"), "SettingsScheduledTasks").label)

        val labelScore = SettingsSearch.score("appearance", "Appearance", emptyList())
        val keywordScore = SettingsSearch.score("appearance", "Other row", listOf("appearance"))
        assertNotNull(labelScore)
        assertNotNull(keywordScore)
        assertTrue(labelScore!! > keywordScore!!)
        assertNull(SettingsSearch.score("co", "Provider accounts", listOf("codex", "connectors")))
        assertNotNull(SettingsSearch.score("bot", "Channels", listOf("bot")))
    }

    @Test
    fun s5DeletionCanSubmitMatrix() {
        val account = signedIn()
        val ready = SettingsDeletionForm(
            acknowledged = true,
            email = "avery@example.com",
            phrase = SettingsAccountDeletion.REQUIRED_PHRASE,
        )
        assertFalse(SettingsAccountDeletion.canSubmit(account, SettingsDeletionForm(), true, true, false))
        assertTrue(SettingsAccountDeletion.canSubmit(account, ready, true, true, false))
        assertFalse(SettingsAccountDeletion.canSubmit(account, ready.copy(phrase = "DELETE MY ACCOUNT"), true, true, false))
        assertFalse(SettingsAccountDeletion.canSubmit(account, ready.copy(phrase = "delete account"), true, true, false))
        assertFalse(SettingsAccountDeletion.canSubmit(account, ready.copy(phrase = " DELETE ACCOUNT"), true, true, false))
        assertTrue(
            SettingsAccountDeletion.canSubmit(
                account,
                ready.copy(email = " AVERY@EXAMPLE.COM "),
                true,
                true,
                false,
            ),
        )
        assertFalse(SettingsAccountDeletion.canSubmit(account, ready.copy(email = "other@example.com"), true, true, false))
        assertTrue(
            SettingsAccountDeletion.canSubmit(
                account.copy(deletionPending = true),
                ready.copy(email = "wrong@example.com"),
                true,
                true,
                false,
            ),
        )
        assertFalse(
            SettingsAccountDeletion.canSubmit(
                account.copy(signedIn = false, deletionPending = false),
                ready,
                true,
                true,
                false,
            ),
        )
        assertFalse(SettingsAccountDeletion.canSubmit(account, ready, true, true, true))
        assertFalse(SettingsAccountDeletion.canSubmit(account, ready, false, false, false))
        assertFalse(SettingsAccountDeletion.canSubmit(account, ready, true, false, false))
        val disconnected = env("g", "Studio Mac", SettingsEnvironmentKind.GOAT2, connected = false, penTarget = "pen-studio")
        val primary = SettingsAccountDeletion.primaryEnvironment(listOf(disconnected))
        assertEquals("g", primary?.id)
        assertTrue(
            SettingsAccountDeletion.canSubmit(
                account,
                ready,
                hasPrimaryEnvironment = primary != null,
                hasTarget = primary?.penTarget != null,
                inFlight = false,
            ),
        )
        val preferred = SettingsAccountDeletion.primaryEnvironment(
            listOf(
                disconnected,
                env("live", "Build Box", SettingsEnvironmentKind.GOAT2, connected = true, penTarget = "pen-live"),
            ),
        )
        assertEquals("live", preferred?.id)
        assertEquals("Delete account", SettingsAccountDeletion.title(pending = false))
        assertEquals("Complete account deletion", SettingsAccountDeletion.title(pending = true))
        assertEquals("Permanently delete account", SettingsAccountDeletion.buttonLabel(pending = false, submitting = false, checking = false))
        assertEquals("Retry completing deletion", SettingsAccountDeletion.buttonLabel(pending = true, submitting = false, checking = false))
        assertEquals("Deleting account…", SettingsAccountDeletion.buttonLabel(pending = false, submitting = true, checking = false))
        assertEquals("Checking deletion status…", SettingsAccountDeletion.buttonLabel(pending = true, submitting = false, checking = true))
        assertEquals("Cloud account", SettingsAccountDeletion.stepLabel("cloud_account"))
        assertEquals("In progress", SettingsAccountDeletion.stepStatus("in_progress"))
    }

    @Test
    fun s6UnloadedDeletionDoesNotCallService() = runTest(dispatcher) {
        val service = RecordingSuiteService()
        val viewModel = SettingsSuiteViewModel(service)
        viewModel.submitDeletion()
        advanceUntilIdle()
        assertEquals(0, service.deleteCalls)
        assertEquals("Could not reach your paired computer.", viewModel.uiState.value.actionErrorMessage)
        assertNull(viewModel.uiState.value.statusBannerMessage)
    }

    @Test
    fun s6BlockedDeletionIsSilent() = runTest(dispatcher) {
        val service = RecordingSuiteService()
        val viewModel = loadedModel(service)
        viewModel.submitDeletion()
        advanceUntilIdle()
        assertEquals(0, service.deleteCalls)
        assertNull(viewModel.uiState.value.actionErrorMessage)
        assertNull(viewModel.uiState.value.statusBannerMessage)
    }

    @Test
    fun s6DeletionFailureKeepsForm() = runTest(dispatcher) {
        val service = RecordingSuiteService(deleteResult = M4CResult.Failure(M4CServiceError.RpcFailure("down")))
        val viewModel = readyDeletion(service)
        viewModel.submitDeletion()
        advanceUntilIdle()
        assertEquals(1, service.deleteCalls)
        assertEquals("Could not finish deleting your account. Please try again.", viewModel.uiState.value.actionErrorMessage)
        assertTrue(viewModel.uiState.value.deletionForm.acknowledged)
        assertNull(viewModel.uiState.value.statusBannerMessage)
    }

    @Test
    fun s6OfflineDeletionUsesReachableCopy() = runTest(dispatcher) {
        val service = RecordingSuiteService(deleteResult = M4CResult.Failure(M4CServiceError.Offline("offline")))
        val viewModel = readyDeletion(service)
        viewModel.submitDeletion()
        advanceUntilIdle()
        assertEquals("Could not reach your paired computer.", viewModel.uiState.value.actionErrorMessage)
    }

    @Test
    fun s6PendingDeletionDoesNotBanner() = runTest(dispatcher) {
        val pending = SettingsSuiteFixtures.snapshot().let { snapshot ->
            snapshot.copy(account = snapshot.account.copy(deletionPending = true, deleted = false, signedIn = true))
        }
        val service = RecordingSuiteService(deleteResult = M4CResult.Success(pending))
        val viewModel = readyDeletion(service)
        viewModel.submitDeletion()
        advanceUntilIdle()
        assertEquals("Account deletion is still finishing. Checking live status…", viewModel.uiState.value.actionErrorMessage)
        assertNull(viewModel.uiState.value.statusBannerMessage)
        val loaded = viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded
        assertTrue(loaded.snapshot.account.deletionPending)
    }

    @Test
    fun s6StillSignedInDeletionFails() = runTest(dispatcher) {
        val still = SettingsSuiteFixtures.snapshot()
        val service = RecordingSuiteService(deleteResult = M4CResult.Success(still))
        val viewModel = readyDeletion(service)
        viewModel.submitDeletion()
        advanceUntilIdle()
        assertEquals("Could not finish deleting your account. Please try again.", viewModel.uiState.value.actionErrorMessage)
        assertNull(viewModel.uiState.value.statusBannerMessage)
        assertTrue((viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot.account.signedIn)
    }

    @Test
    fun s6DeletedAccountResetsFormAndReturns() = runTest(dispatcher) {
        val deleted = SettingsSuiteFixtures.snapshot().let { snapshot ->
            snapshot.copy(account = snapshot.account.copy(signedIn = false, meshBound = false, deleted = true, deletionPending = false))
        }
        val service = RecordingSuiteService(deleteResult = M4CResult.Success(deleted))
        val viewModel = readyDeletion(service)
        viewModel.open(SettingsRoute.ACCOUNT)
        viewModel.open(SettingsRoute.ACCOUNT_DELETE)
        viewModel.submitDeletion()
        advanceUntilIdle()
        assertEquals("Account deleted.", viewModel.uiState.value.statusBannerMessage)
        assertNull(viewModel.uiState.value.actionErrorMessage)
        assertEquals(SettingsDeletionForm(), viewModel.uiState.value.deletionForm)
        assertEquals(listOf(SettingsRoute.ACCOUNT), viewModel.uiState.value.backStack)
        assertFalse((viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot.account.signedIn)
    }

    @Test
    fun s7ConfirmationsMatchRnAndRevokeOnSameValue() = runTest(dispatcher) {
        val signOut = SettingsConfirmation.SignOut("Avery Chen", "Studio Mac")
        assertEquals("Sign out", signOut.title)
        assertEquals("Sign out", signOut.confirmLabel)
        assertEquals("Cancel", signOut.cancelLabel)
        assertTrue(signOut.destructive)
        assertEquals(
            "Sign out of Avery Chen on Studio Mac? Local projects and thread history stay on that computer, while cloud relay and account sync disconnect.",
            signOut.message,
        )
        val unbind = SettingsConfirmation.UnbindMesh("Studio Mac")
        assertEquals("Unbind mesh from account", unbind.title)
        assertEquals("Unbind mesh", unbind.confirmLabel)
        assertEquals(
            "Detach this mesh from your GOAT Cloud account and sign out Studio Mac? Local files stay on each computer, but other machines will stop syncing with this account.",
            unbind.message,
        )
        val revokeCopy = SettingsConfirmation.RevokeDevice("phone-1", "Avery Phone")
        assertEquals("Revoke Avery Phone", revokeCopy.title)
        assertEquals("Revoke", revokeCopy.confirmLabel)
        assertEquals(
            "Immediately revoke Avery Phone's keys and disconnect its active sessions? You can pair it again later if needed.",
            revokeCopy.message,
        )
        val clearOne = SettingsConfirmation.ClearEnvironmentCache("env-studio", "Studio Mac")
        assertEquals("Clear cache for Studio Mac?", clearOne.title)
        assertEquals("Clear Cache", clearOne.confirmLabel)
        assertEquals(
            "This removes offline threads, server metadata, and cached branches for this environment. The saved connection and credentials stay intact.",
            clearOne.message,
        )
        val clearAll = SettingsConfirmation.ClearAllCaches
        assertEquals("Clear all client caches?", clearAll.title)
        assertEquals("Clear All Caches", clearAll.confirmLabel)
        assertEquals(
            "This removes offline data for every environment. Connections, credentials, account data, and app preferences stay intact.",
            clearAll.message,
        )
        val forget = SettingsConfirmation.ForgetMemory("mem-1")
        assertEquals("Forget this memory?", forget.title)
        assertEquals("Confirm forget", forget.confirmLabel)
        assertEquals("Forget this memory and its derived content?", forget.message)

        val viewModel = loadedModel(PreviewSettingsSuiteService())
        val device = (viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot.devices.first()
        val pending = SettingsConfirmation.RevokeDevice(device.id, device.name)
        viewModel.request(pending)
        advanceUntilIdle()
        assertEquals(pending, viewModel.uiState.value.pendingConfirmation)
        assertFalse(deviceRevoked(viewModel, device.id))
        viewModel.confirm(SettingsConfirmation.RevokeDevice("other", "Other"))
        advanceUntilIdle()
        assertEquals(pending, viewModel.uiState.value.pendingConfirmation)
        assertFalse(deviceRevoked(viewModel, device.id))
        viewModel.cancelConfirmation()
        assertNull(viewModel.uiState.value.pendingConfirmation)
        viewModel.request(pending)
        viewModel.confirm(SettingsConfirmation.RevokeDevice(device.id, device.name))
        advanceUntilIdle()
        assertNull(viewModel.uiState.value.pendingConfirmation)
        assertTrue(deviceRevoked(viewModel, device.id))
    }

    @Test
    fun s8StorageClearAndFormat() = runTest(dispatcher) {
        assertEquals("0 B", StorageBytes.format(0))
        assertEquals("512 B", StorageBytes.format(512))
        assertEquals("2.0 KB", StorageBytes.format(2048))
        assertEquals("5.0 MB", StorageBytes.format(5_242_880))
        val viewModel = loadedModel(PreviewSettingsSuiteService())
        val before = (viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot
        val target = before.caches.first()
        val clearOne = SettingsConfirmation.ClearEnvironmentCache(target.id, target.label)
        viewModel.request(clearOne)
        viewModel.confirm(clearOne)
        advanceUntilIdle()
        val cleared = (viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot
        assertEquals(0L, cleared.caches.first { it.id == target.id }.bytes)
        assertTrue(cleared.caches.first { it.id != target.id }.bytes > 0L)
        assertEquals(before.account, cleared.account)
        assertEquals(before.appearance, cleared.appearance)
        assertEquals(before.machines, cleared.machines)
        assertEquals(before.providers, cleared.providers)
        viewModel.request(SettingsConfirmation.ClearAllCaches)
        viewModel.confirm(SettingsConfirmation.ClearAllCaches)
        advanceUntilIdle()
        val all = (viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot
        assertTrue(all.caches.all { it.bytes == 0L })
        assertEquals(before.account, all.account)
        assertEquals(before.appearance, all.appearance)
        assertEquals(before.machines, all.machines)
        assertEquals(before.providers, all.providers)
    }

    @Test
    fun s9LocalesAndPaletteContrast() {
        assertEquals(
            listOf("system", "en", "es", "zh", "pt-BR", "fr", "de", "ja", "ko", "ru"),
            SettingsLocale.entries.map { it.code },
        )
        assertEquals(
            listOf("en", "es", "zh", "pt-BR", "fr", "de", "ja", "ko", "ru"),
            SettingsLocale.SHIPPING.map { it.code },
        )
        assertEquals("中文（简体）", SettingsLocale.ZH.nativeName)
        assertEquals(
            listOf("goat-code", "goat-chat", "grove", "ocean", "ember", "iris"),
            SettingsThemePalette.entries.map { it.id },
        )
        SettingsThemePalette.entries.forEach { palette ->
            assertTrue(palette.light.inkOnCanvas() >= 4.5)
            assertTrue(palette.dark.inkOnCanvas() >= 4.5)
            assertEquals(0x15171BL, palette.light.foreground)
            assertEquals(0xF1F2F5L, palette.dark.foreground)
        }
    }

    @Test
    fun s10Defaults() {
        val snapshot = SettingsSuiteSnapshot(account = SettingsSuiteFixtures.account())
        assertEquals(SettingsProjectGrouping.REPOSITORY, snapshot.grouping)
        assertEquals(SettingsFollowUpBehavior.STEER, snapshot.followUp)
        assertEquals(SettingsToolCallVisibility.SHOW_ALL, snapshot.threadBehavior.toolCalls)
        assertEquals(SettingsColorScheme.SYSTEM, snapshot.appearance.colorScheme)
        assertEquals(SettingsThemePalette.GOAT, snapshot.appearance.palette)
        assertEquals(16, snapshot.appearance.textSizePt)
        assertEquals(SettingsAppearancePrefs(), snapshot.appearance)
    }

    @Test
    fun s11OverlappingMutationsDropStaleResults() = runTest(dispatcher) {
        val initial = SettingsSuiteFixtures.snapshot()
        val service = DeferredApplyService(initial)
        val viewModel = SettingsSuiteViewModel(service)
        viewModel.load()
        advanceUntilIdle()
        viewModel.apply(SettingsMutation.Toggle(SettingsControlIds.THREAD_USE_LAST_PROJECT, false))
        viewModel.apply(SettingsMutation.Toggle(SettingsControlIds.THREAD_SHOW_GOAT_BOT, true))
        advanceUntilIdle()
        assertEquals(2, service.applies.size)
        assertTrue(viewModel.uiState.value.isMutating)
        val older = service.applies.removeFirst()
        val newer = service.applies.removeFirst()
        val newerSnapshot = initial.copy(
            threadBehavior = initial.threadBehavior.copy(showGoatBotThreads = true),
        )
        newer.complete(M4CResult.Success(newerSnapshot))
        advanceUntilIdle()
        assertTrue(viewModel.uiState.value.isMutating)
        assertTrue(threadOf(viewModel).showGoatBotThreads)
        assertTrue(threadOf(viewModel).useLastProject)
        older.complete(
            M4CResult.Success(
                initial.copy(threadBehavior = initial.threadBehavior.copy(useLastProject = false)),
            ),
        )
        advanceUntilIdle()
        assertFalse(viewModel.uiState.value.isMutating)
        assertTrue(threadOf(viewModel).showGoatBotThreads)
        assertTrue(threadOf(viewModel).useLastProject)

        viewModel.apply(SettingsMutation.Toggle(SettingsControlIds.THREAD_USE_LAST_PROJECT, false))
        advanceUntilIdle()
        service.applies.removeFirst().complete(M4CResult.Failure(M4CServiceError.ValidationFailed("nope")))
        advanceUntilIdle()
        assertEquals("nope", viewModel.uiState.value.actionErrorMessage)
        assertTrue(threadOf(viewModel).showGoatBotThreads)
        assertTrue(threadOf(viewModel).useLastProject)

        viewModel.apply(SettingsMutation.Toggle(SettingsControlIds.THREAD_SHOW_GOAT_BOT, true))
        advanceUntilIdle()
        service.applies.removeFirst().complete(M4CResult.Success(newerSnapshot))
        advanceUntilIdle()
        assertNull(viewModel.uiState.value.actionErrorMessage)
        assertTrue(threadOf(viewModel).showGoatBotThreads)
    }

    @Test
    fun s12UnconfiguredLoadFailsClosed() = runTest(dispatcher) {
        val viewModel = SettingsSuiteViewModel()
        viewModel.load()
        advanceUntilIdle()
        val failed = viewModel.uiState.value.loadState as SettingsSuiteLoadState.Failed
        assertTrue(failed.message.contains("not attached"))
    }

    @Test
    fun s13PagesBuildAndThreadTogglePersists() = runTest(dispatcher) {
        val snapshot = SettingsSuiteFixtures.snapshot()
        SettingsRoute.entries.filter { it != SettingsRoute.ACCOUNT_DELETE }.forEach { route ->
            val page = SettingsPages.build(route, snapshot, SettingsPageUi())
            assertTrue(page.title.isNotBlank())
            assertEquals(route, page.route)
        }
        val page = SettingsPages.build(SettingsRoute.THREAD_BEHAVIOR, snapshot, SettingsPageUi())
        val toggle = page.sections.flatMap { it.controls }.filterIsInstance<SettingsControl.Toggle>().first {
            it.id == SettingsControlIds.THREAD_USE_LAST_PROJECT
        }
        assertTrue(toggle.checked)
        assertEquals(SettingsControlIds.THREAD_USE_LAST_PROJECT, "thread.useLastProject")
        val viewModel = loadedModel(PreviewSettingsSuiteService(snapshot))
        viewModel.apply(SettingsMutation.Toggle(SettingsControlIds.THREAD_USE_LAST_PROJECT, false))
        advanceUntilIdle()
        val updated = (viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot
        assertFalse(updated.threadBehavior.useLastProject)
        val rebuilt = SettingsPages.build(SettingsRoute.THREAD_BEHAVIOR, updated, SettingsPageUi())
        val rebuiltToggle = rebuilt.sections.flatMap { it.controls }.filterIsInstance<SettingsControl.Toggle>().first {
            it.id == SettingsControlIds.THREAD_USE_LAST_PROJECT
        }
        assertFalse(rebuiltToggle.checked)
        val about = SettingsPages.build(SettingsRoute.ABOUT, snapshot, SettingsPageUi())
        val diagnostics = about.sections.flatMap { it.controls }.filterIsInstance<SettingsControl.Action>().first {
            it.id == SettingsControlIds.ABOUT_DIAGNOSTICS
        }
        assertEquals(SettingsActionEffect.External("about.diagnostics"), diagnostics.effect)
    }

    private fun labels(sections: List<SettingsHubSectionRows>, section: SettingsHubSection): List<String> =
        sections.first { it.section == section }.rows.map { it.label }

    private fun row(sections: List<SettingsHubSectionRows>, id: String) =
        sections.flatMap { it.rows }.first { it.id == id }

    private fun env(
        id: String,
        label: String,
        kind: SettingsEnvironmentKind,
        connected: Boolean = true,
        supportsHome: Boolean = false,
        memoryReachable: Boolean = false,
        penTarget: String? = null,
    ) = SettingsEnvironment(
        id = id,
        label = label,
        kind = kind,
        supportsHome = supportsHome,
        memoryReachable = memoryReachable,
        connected = connected,
        penTarget = penTarget,
    )

    private fun signedIn() = SettingsAccountState(
        signedIn = true,
        displayName = "Avery Chen",
        email = "avery@example.com",
        accountId = "acct_avery",
        providerLabel = "Google",
        plan = si.goat.mobile.features.settingssuite.SettingsAccountPlan.PRO,
        meshBound = true,
        machineName = "Studio Mac",
        deletionPending = false,
        activeRunsCount = 0,
    )

    private fun TestScope.loadedModel(service: SettingsSuiteService): SettingsSuiteViewModel {
        val viewModel = SettingsSuiteViewModel(service)
        viewModel.load()
        advanceUntilIdle()
        return viewModel
    }

    private fun TestScope.readyDeletion(service: RecordingSuiteService): SettingsSuiteViewModel {
        val viewModel = loadedModel(service)
        viewModel.updateDeletionForm(
            SettingsDeletionForm(
                acknowledged = true,
                email = "avery@example.com",
                phrase = SettingsAccountDeletion.REQUIRED_PHRASE,
            ),
        )
        return viewModel
    }

    private fun deviceRevoked(viewModel: SettingsSuiteViewModel, id: String): Boolean {
        val snapshot = (viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot
        return snapshot.devices.first { it.id == id }.revoked
    }

    private fun threadOf(viewModel: SettingsSuiteViewModel) =
        (viewModel.uiState.value.loadState as SettingsSuiteLoadState.Loaded).snapshot.threadBehavior

    private class RecordingSuiteService(
        initial: SettingsSuiteSnapshot = SettingsSuiteFixtures.snapshot(),
        private val deleteResult: M4CResult<SettingsSuiteSnapshot>? = null,
    ) : SettingsSuiteService {
        var deleteCalls: Int = 0
        private var current = initial

        override suspend fun loadSnapshot(): M4CResult<SettingsSuiteSnapshot> = M4CResult.Success(current)

        override suspend fun apply(mutation: SettingsMutation): M4CResult<SettingsSuiteSnapshot> =
            M4CResult.Success(current)

        override suspend fun deleteAccount(email: String, phrase: String): M4CResult<SettingsSuiteSnapshot> {
            deleteCalls += 1
            return deleteResult ?: M4CResult.Success(current)
        }
    }

    private class DeferredApplyService(
        private val initial: SettingsSuiteSnapshot,
    ) : SettingsSuiteService {
        val applies = ArrayDeque<CompletableDeferred<M4CResult<SettingsSuiteSnapshot>>>()

        override suspend fun loadSnapshot(): M4CResult<SettingsSuiteSnapshot> = M4CResult.Success(initial)

        override suspend fun apply(mutation: SettingsMutation): M4CResult<SettingsSuiteSnapshot> {
            val gate = CompletableDeferred<M4CResult<SettingsSuiteSnapshot>>()
            applies.addLast(gate)
            return gate.await()
        }

        override suspend fun deleteAccount(email: String, phrase: String): M4CResult<SettingsSuiteSnapshot> =
            M4CResult.Success(initial)
    }
}
