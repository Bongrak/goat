package si.goat.mobile

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import si.goat.mobile.features.settingssuite.SettingsActions
import si.goat.mobile.features.settingssuite.SettingsControl
import si.goat.mobile.features.settingssuite.SettingsControlIds
import si.goat.mobile.features.settingssuite.SettingsPageUi
import si.goat.mobile.features.settingssuite.SettingsPages
import si.goat.mobile.features.settingssuite.SettingsRoute
import si.goat.mobile.features.settingssuite.SettingsSuiteFixtures
import si.goat.mobile.features.settingssuite.SettingsTarget
import si.goat.mobile.features.settingssuite.shouldShowEmptyState
import si.goat.mobile.features.settingssuite.visibleControls

/**
 * Wave 12F follow-up worker w1 (Account, Deletion, Machines, Hub devices, Setup checklist):
 * N3-03, N3-06, U4-16, N3-07, N3-14, U4-18, U4-19.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class Wave12F2AccountTest {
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
    fun n303EmptyStateRendersWheneverSuppliedAndNoDataRowsExist() {
        val base = SettingsSuiteFixtures.snapshot()

        // Machines unpaired: has Pair a machine action (not a data row), still shows empty state.
        val unpaired = base.copy(machines = emptyList(), environments = emptyList())
        val machinesPage = SettingsPages.build(SettingsRoute.PAIRED_HOSTS, unpaired, SettingsPageUi())
        assertEquals("No machine paired", machinesPage.emptyTitle)
        assertEquals(
            "Pair this phone with a computer running GOAT to reach its bots, threads, and approvals here.",
            machinesPage.emptyDetail,
        )
        assertTrue(shouldShowEmptyState(machinesPage))
        val pairAction = machinesPage.sections.flatMap { it.controls }
            .filterIsInstance<SettingsControl.Action>()
            .firstOrNull { it.id == SettingsControlIds.PAIR_MACHINE }
        assertNotNull(pairAction)
        assertEquals("Pair a machine", pairAction?.label)

        // Pair a machine action is gated on SettingsTarget.PairMachine (rule c).
        val closedActions = SettingsActions(canOpen = { false }, open = {}, back = {})
        val openActions = SettingsActions(canOpen = { it == SettingsTarget.PairMachine }, open = {}, back = {})
        assertTrue(visibleControls(machinesPage.sections.first(), closedActions).isEmpty())
        assertEquals(1, visibleControls(machinesPage.sections.first(), openActions).size)

        // Hub devices empty: disconnected vs connected hub detail copy.
        val hubDisconnected = SettingsPages.build(SettingsRoute.HUB_DEVICES, unpaired.copy(hubDevices = emptyList()), SettingsPageUi())
        assertEquals("No devices added yet.", hubDisconnected.emptyTitle)
        assertEquals("Select a connected hub in Settings to see its devices.", hubDisconnected.emptyDetail)
        assertTrue(shouldShowEmptyState(hubDisconnected))

        val hubConnectedEmpty = SettingsPages.build(SettingsRoute.HUB_DEVICES, base.copy(hubDevices = emptyList()), SettingsPageUi())
        assertEquals("No devices added yet.", hubConnectedEmpty.emptyTitle)
        assertEquals("Add devices from the hub's Settings on desktop or web.", hubConnectedEmpty.emptyDetail)
        assertTrue(shouldShowEmptyState(hubConnectedEmpty))

        // Decision inbox empty has a Toggle control but 0 data rows -> still shows empty state.
        val decisionsEmpty = SettingsPages.build(SettingsRoute.DECISION_INBOX, base.copy(decisions = emptyList()), SettingsPageUi())
        assertEquals("No open decisions.", decisionsEmpty.emptyTitle)
        assertTrue(shouldShowEmptyState(decisionsEmpty))

        // Scheduled tasks and Licenses empty sections -> show empty state.
        val scheduledEmpty = SettingsPages.build(SettingsRoute.SCHEDULED_TASKS, base.copy(scheduledTasks = emptyList()), SettingsPageUi())
        assertTrue(shouldShowEmptyState(scheduledEmpty))
        val licensesEmpty = SettingsPages.build(SettingsRoute.OPEN_SOURCE_LICENSES, base.copy(licenses = emptyList()), SettingsPageUi())
        assertTrue(shouldShowEmptyState(licensesEmpty))

        // Non-empty page with data rows -> never shows empty state.
        val pairedMachines = SettingsPages.build(SettingsRoute.PAIRED_HOSTS, base, SettingsPageUi())
        assertFalse(shouldShowEmptyState(pairedMachines))
    }
}
