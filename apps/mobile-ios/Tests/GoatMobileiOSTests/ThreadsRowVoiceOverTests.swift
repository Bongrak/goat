import XCTest
@testable import GoatMobileiOSCore

/// P11O-08: RN's row VoiceOver label is the title, the status word, the time and the queued note
/// (`thread-list-v2-label.ts:6-21`, `thread-list-v2-items.tsx:538-555`), and a row reads as unread only while its
/// status is ready (`thread-list-v2-items.tsx:481-482`).
final class ThreadsRowVoiceOverTests: XCTestCase {
    private func row(status: ThreadListStatus, unread: Int = 0, pinned: Bool = false,
                     lifecycle: ThreadListLifecycle = ThreadListLifecycle()) -> ThreadListRowModel {
        let thread = ThreadSummary(id: "t", title: "Keychain Cutover Contract", projectName: "p1", machineName: "mac-studio",
                                   previewText: "", runState: .idle, unreadCount: unread, isPinned: pinned,
                                   machineID: "mac-studio", status: status, projectID: "p1",
                                   projectWorkspaceRoot: "/Users/j/dev/goat")
        return ThreadListRowModel(thread: thread, lifecycle: lifecycle, variant: .card, snoozed: false, pinned: pinned,
                                  canMoveUp: false, canMoveDown: false)
    }

    func testTheLabelNamesNeitherTheMachineNorTheProject() {
        XCTAssertEqual(ThreadRowVoiceOver.label(row(status: .ready), timeLabel: "4d"), "Keychain Cutover Contract, 4d")
        XCTAssertEqual(ThreadRowVoiceOver.label(row(status: .approval, pinned: true), timeLabel: "4d"),
                       "Keychain Cutover Contract, Approval, 4d", "RN's label carries no Pinned either")
    }

    func testAReadyRowTheLifecycleHoldsWaitingShowsAndSaysWaiting() {
        let waiting = row(status: .ready, lifecycle: ThreadListLifecycle(isWaiting: true))
        XCTAssertEqual(ThreadRowVoiceOver.status(waiting), .waiting)
        XCTAssertEqual(ThreadRowVoiceOver.label(waiting, timeLabel: "3m"), "Keychain Cutover Contract, Waiting, 3m")
    }

    func testUnreadIsOnlyAReadyRow() {
        XCTAssertTrue(ThreadRowVoiceOver.isUnread(row(status: .ready, unread: 2)))
        XCTAssertEqual(ThreadRowVoiceOver.label(row(status: .ready, unread: 2), timeLabel: "3m"),
                       "Keychain Cutover Contract, Unread, 3m")
        let working = row(status: .working, unread: 2)
        XCTAssertFalse(ThreadRowVoiceOver.isUnread(working), "RN bolds only ready rows")
        XCTAssertEqual(ThreadRowVoiceOver.label(working, timeLabel: "3m"), "Keychain Cutover Contract, Working, 3m")
        XCTAssertFalse(ThreadRowVoiceOver.isUnread(row(status: .ready, unread: 1,
                                                       lifecycle: ThreadListLifecycle(isWaiting: true))))
    }

    func testAWokeReadyRowSaysWokeAndAQueuedSendIsNamed() {
        let woke = row(status: .ready, unread: 1, lifecycle: ThreadListLifecycle(isWoke: true, hasQueuedSend: true))
        XCTAssertEqual(ThreadRowVoiceOver.label(woke, timeLabel: "1h"),
                       "Keychain Cutover Contract, Woke, 1h, messages queued to send")
        let wokeWorking = row(status: .working, lifecycle: ThreadListLifecycle(isWoke: true))
        XCTAssertEqual(ThreadRowVoiceOver.label(wokeWorking, timeLabel: "1h"), "Keychain Cutover Contract, Working, 1h",
                       "RN shows Woke only on a ready row")
    }
}

