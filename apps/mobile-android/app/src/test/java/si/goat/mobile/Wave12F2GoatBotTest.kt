package si.goat.mobile

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import si.goat.mobile.features.goatbotfull.GoatBotDelivery
import si.goat.mobile.features.goatbotfull.GoatBotEntry
import si.goat.mobile.features.goatbotfull.GoatBotFullFixtures
import si.goat.mobile.features.goatbotfull.GoatBotFullService
import si.goat.mobile.features.goatbotfull.GoatBotFullSnapshot
import si.goat.mobile.features.goatbotfull.GoatBotFullViewModel
import si.goat.mobile.features.goatbotfull.GoatBotHeaderVisibility
import si.goat.mobile.features.goatbotfull.GoatBotHomeTab
import si.goat.mobile.features.goatbotfull.PreviewGoatBotFullService
import si.goat.mobile.features.goatbotfull.UnconfiguredGoatBotFullService
import si.goat.mobile.features.settings.M4CResult
import si.goat.mobile.features.settings.M4CServiceError

/**
 * Wave 12F follow-up worker w3 tests: GOAT Bot chat header, Home/Library sheet, composer, and empty states.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class Wave12F2GoatBotTest {
    private val dispatcher = StandardTestDispatcher()

    @Before fun setUp() { Dispatchers.setMain(dispatcher) }

    @After fun tearDown() { Dispatchers.resetMain() }

    private fun TestScope.loaded(service: GoatBotFullService): GoatBotFullViewModel {
        val vm = GoatBotFullViewModel(service = service, clock = { 1_700_000_000_000L })
        vm.load()
        advanceUntilIdle()
        return vm
    }

    @Test
    fun n2_09_n3_08_headerVisibilityGatesControlsByRnAvailability() {
        val offline = GoatBotFullSnapshot(
            botName = "GOAT Bot",
            machineName = "Studio Mac",
            isOnline = false,
            entries = emptyList(),
            routines = emptyList(),
            chatTabsSupported = false,
            canReopenClosedChat = true,
            canFindInChat = false,
        )
        val hiddenVis = GoatBotHeaderVisibility.resolve(offline, hasEditBotDestination = false)
        assertFalse("New chat stays hidden when host does not support chat tabs", hiddenVis.showNewChat)
        assertFalse("Reopen stays hidden when chat tabs are unsupported", hiddenVis.showReopen)
        assertFalse("Find stays hidden when unavailable", hiddenVis.showFind)
        assertFalse("Edit bot stays hidden when its destination does not exist", hiddenVis.showEditBot)

        val full = offline.copy(
            isOnline = true,
            chatTabsSupported = true,
            canReopenClosedChat = true,
            canFindInChat = true,
        )
        val shownVis = GoatBotHeaderVisibility.resolve(full, hasEditBotDestination = true)
        assertTrue(shownVis.showNewChat)
        assertTrue(shownVis.showReopen)
        assertTrue(shownVis.showFind)
        assertTrue(shownVis.showEditBot)
    }

    @Test
    fun n2_09_n3_08_homeSheetTabsAndNewChatReopenHostCalls() = runTest(dispatcher) {
        val unconfigured = UnconfiguredGoatBotFullService()
        assertTrue(unconfigured.openNewChat() is M4CResult.Failure)
        assertTrue(
            ((unconfigured.openNewChat() as M4CResult.Failure).error) is M4CServiceError.CoreBindingNotAttached,
        )
        assertTrue(
            ((unconfigured.reopenClosedChat() as M4CResult.Failure).error) is M4CServiceError.CoreBindingNotAttached,
        )

        val preview = PreviewGoatBotFullService(
            initial = GoatBotFullFixtures.snapshot(1_700_000_000_000L).copy(
                chatTabsSupported = true,
                canReopenClosedChat = false,
            ),
            clock = { 1_700_000_000_000L },
        )
        val vm = loaded(preview)

        // Home sheet opens on Home, switches to Library, closes cleanly.
        assertFalse(vm.uiState.value.homeSheetOpen)
        vm.openHomeSheet()
        assertTrue(vm.uiState.value.homeSheetOpen)
        assertEquals(GoatBotHomeTab.HOME, vm.uiState.value.homeTab)
        vm.selectHomeTab(GoatBotHomeTab.LIBRARY)
        assertEquals(GoatBotHomeTab.LIBRARY, vm.uiState.value.homeTab)
        vm.closeHomeSheet()
        assertFalse(vm.uiState.value.homeSheetOpen)

        // New chat starts a fresh conversation and allows reopening the previous chat.
        assertTrue(vm.uiState.value.snapshot!!.entries.isNotEmpty())
        vm.openNewChat()
        advanceUntilIdle()
        assertTrue("Fresh chat starts empty", vm.uiState.value.snapshot!!.entries.isEmpty())
        assertTrue("Previous chat can be reopened", vm.uiState.value.snapshot!!.canReopenClosedChat)

        // Reopen brings the closed chat back.
        vm.reopenClosedChat()
        advanceUntilIdle()
        assertTrue(vm.uiState.value.snapshot!!.entries.isNotEmpty())
        assertFalse(vm.uiState.value.snapshot!!.canReopenClosedChat)
    }

    @Test
    fun n2_09_n3_08_findInChatMatchesAndStepsAcrossEntries() = runTest(dispatcher) {
        val snap = GoatBotFullSnapshot(
            botName = "GOAT Bot",
            machineName = "Studio Mac",
            isOnline = true,
            entries = listOf(
                GoatBotEntry.User("u1", "Deploy beta build", 1_000L, GoatBotDelivery.SENT),
                GoatBotEntry.Bot("b1", "Starting deploy now", 2_000L),
                GoatBotEntry.Bot("b2", "All green", 3_000L),
            ),
            routines = emptyList(),
            canFindInChat = true,
        )
        val vm = loaded(PreviewGoatBotFullService(initial = snap, clock = { 4_000L }))
        vm.openFind()
        assertTrue(vm.uiState.value.findOpen)
        vm.updateFindQuery("deploy")
        assertEquals(listOf("u1", "b1"), vm.uiState.value.findMatchEntryIds)
        // Opens on newest match (index 1 = "b1") per RN ConversationFindBar.tsx:99.
        assertEquals(1, vm.uiState.value.findSelectedIndex)
        vm.stepFind(-1)
        assertEquals(0, vm.uiState.value.findSelectedIndex)
        vm.stepFind(1)
        assertEquals(1, vm.uiState.value.findSelectedIndex)
        vm.closeFind()
        assertFalse(vm.uiState.value.findOpen)
        assertEquals("", vm.uiState.value.findQuery)
        assertTrue(vm.uiState.value.findMatchEntryIds.isEmpty())
    }
}
