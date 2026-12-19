import XCTest
@testable import GoatMobileiOSCore

/// iOS parity pass 10 rows on the Threads tab.
@MainActor
final class ThreadsPassTenTests: XCTestCase {
    private let uuid = "0b9a3f1e-7c2d-4e8a-9f10-2b3c4d5e6f70"

    /// P10T2-01: a persisted or machine-switched project key (`<machine>:<project id>`) with no listed thread never
    /// prints; the id part is checked like any project title (`folderPlacement.ts:58-71`).
    func testAStaleProjectKeyNeverPrintsAnID() {
        let vm = ThreadListFixtures.viewModel()
        vm.selectProject("mac-studio:\(uuid)")
        let label = vm.selectedProjectLabel(in: [])
        XCTAssertEqual(label, "Project")
        XCTAssertFalse(label?.contains(uuid) ?? false)
        vm.selectProject("mac-studio:pen-node")
        XCTAssertEqual(vm.selectedProjectLabel(in: []), "pen-node")
        vm.selectProject("pen-node")
        XCTAssertEqual(vm.selectedProjectLabel(in: []), "pen-node", "an older name key still reads as itself")
    }
}
