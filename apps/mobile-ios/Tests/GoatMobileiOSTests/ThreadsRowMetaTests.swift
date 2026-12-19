import XCTest
@testable import GoatMobileiOSCore

/// RN's meta line (`thread-list-v2-items.tsx:987-1262`): the project origin takes the flexible leading space
/// (`flex-1`, :999-1004), then the pull request badge (:1199-1238), then the environment label (:1240-1262), so the
/// badge sits at the trailing edge of the second line, never inline after a short origin in the middle of the row.
final class ThreadsRowMetaTests: XCTestCase {
    private func thread(remote: Bool = false) -> ThreadSummary {
        ThreadSummary(id: "t", title: "Keychain Cutover Contract", projectName: "p1", machineName: "mac-studio",
                      previewText: "", runState: .idle, unreadCount: 0, isPinned: false, machineID: "mac-studio",
                      projectID: "p1", projectWorkspaceRoot: "/Users/j/dev/goat")
    }

    func testTheOriginLeadsAndTheMachineFollowsTheBadge() {
        let meta = ThreadRowOrigin.meta(for: thread(), remoteMachineName: nil)
        XCTAssertEqual(meta.origin, "goat")
        XCTAssertEqual(meta.environment, "mac-studio")
        let remote = ThreadRowOrigin.meta(for: thread(), remoteMachineName: "macbookpro2")
        XCTAssertEqual(remote.environment, "mac-studio · macbookpro2")
    }

    func testAnUnknownProjectStillLeavesTheFlexibleOrigin() {
        let unknown = ThreadSummary(id: "u", title: "U", projectName: "", machineName: "mac-studio", previewText: "",
                                    runState: .idle, unreadCount: 0, isPinned: false, machineID: "mac-studio")
        let meta = ThreadRowOrigin.meta(for: unknown, remoteMachineName: nil)
        XCTAssertEqual(meta.origin, "", "RN keeps the empty flex-1 origin, so the badge still sits at the trailing edge")
        XCTAssertEqual(meta.environment, "mac-studio")
    }
}
