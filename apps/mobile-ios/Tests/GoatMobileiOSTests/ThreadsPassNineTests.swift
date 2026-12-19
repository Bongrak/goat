import XCTest
@testable import GoatMobileiOSCore

/// Pass 9 rows on the Threads tab (P9T1-02, P9T1-03) and the row-origin order found while answering it.
@MainActor
final class ThreadsPassNineTests: XCTestCase {
    private func fleetStore() -> FleetUIStore {
        let suite = "threads-fleet-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return FleetUIStore(defaults: defaults)
    }

    /// P9T1-02: RN keeps the window only for the scope it grew in (`usePagedThreadList.ts:79-83`), so a Machines sheet
    /// pick, which changes the shared selection without `selectMachine`, starts again at 10 rows.
    func testAMachinesSheetPickResetsTheWindow() async {
        let host = ThreadsHostDouble { _ in ThreadPageResult(items: [], nextCursor: nil, hasMore: false, totalCount: 0) }
        let vm = ThreadListFixtures.viewModel()
        let fleet = fleetStore()
        vm.fleetUI = fleet
        await vm.loadPage(fetch: host.fetch)
        vm.showMore()
        XCTAssertEqual(vm.pageLimit, 30)
        _ = fleet.recordPick("mbp", from: .threads)
        XCTAssertEqual(vm.pageLimit, 10)
        XCTAssertFalse(vm.showLessAvailable)
        vm.syncPageWindow() // the tab does this when it sees the new scope
        _ = fleet.recordPick(nil, from: .threads)
        XCTAssertEqual(vm.pageLimit, 10, "a window grown in one scope is not restored by returning to it")
    }

    /// P9T1-03: the tab's view model reads the shared pick from its first fetch, not the stale list preference.
    func testTheTabsViewModelStartsOnTheSharedPick() {
        let workspace = WorkspaceViewModel(client: PreviewGoatCoreClient(), identity: .preview)
        _ = workspace.fleetUI.recordPick("cc-linux-01", from: .threads)
        defer { _ = workspace.fleetUI.recordPick(nil, from: .threads) }
        let vm = ThreadsTabView.makeViewModel(for: workspace)
        XCTAssertTrue(vm.fleetUI === workspace.fleetUI)
        XCTAssertEqual(vm.pagerScope.machineID, "cc-linux-01")
    }
}
