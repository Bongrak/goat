import XCTest
@testable import GoatMobileiOSCore

/// Review round 1 P2s: projects are keyed by environment and id (`threadListV2.ts:476-500`), and the row time changes
/// exactly when its label does (`msUntilRelativeTimeChange`, `lib/time.ts:32-44`).
@MainActor
final class ThreadsRowReviewTests: XCTestCase {
    private func thread(_ id: String, machine: String, projectID: String, root: String) -> ThreadSummary {
        ThreadSummary(id: id, title: "T", projectName: projectID, machineName: machine, previewText: "", runState: .idle,
                      unreadCount: 0, isPinned: false, machineID: machine, projectID: projectID, projectWorkspaceRoot: root)
    }

    func testTheSameProjectIDOnTwoMachinesIsTwoProjects() {
        let vm = ThreadListFixtures.viewModel()
        let threads = [
            thread("a", machine: "mac-studio", projectID: "p1", root: "/Users/j/goat"),
            thread("b", machine: "mbp", projectID: "p1", root: "/Users/j/pen"),
        ]
        let options = vm.projectOptions(from: threads)
        XCTAssertEqual(options.map(\.key), ["mac-studio:p1", "mbp:p1"])
        vm.selectProject("mbp:p1")
        XCTAssertEqual(vm.layout(threads: threads, selectedThreadID: nil).rows.map(\.thread.id), ["b"])
    }

    func testTheTimeChangesExactlyWhenItsLabelDoes() {
        let updated = Date(timeIntervalSince1970: 1_000)
        let next = { (elapsed: TimeInterval) in
            ThreadRelativeTime.nextChange(since: updated, now: updated.addingTimeInterval(elapsed))?
                .timeIntervalSince(updated)
        }
        XCTAssertEqual(next(10), 60)
        XCTAssertEqual(next(61), 120)
        XCTAssertEqual(next(3_600 + 5), 7_200, "hours change on the hour after the update")
        XCTAssertEqual(next(86_400 * 3 + 5), 86_400 * 4)
        XCTAssertNil(ThreadRelativeTime.nextChange(since: nil, now: updated))
    }
}
