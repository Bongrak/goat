import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

/// The background status, its Stop and its composer card (RN `ThreadDetailScreen.tsx:641-756,885-912`,
/// `floating-working-control.tsx:96-99,494-517`, `ComposerStatusBanners.tsx:225-287`, `threadExecution.ts:773-790`).
@MainActor
final class ThreadBackgroundWorkMountTests: XCTestCase {
    private func work(canOperate: Bool = true, items: [ThreadBackgroundWork.Item]? = nil) -> ThreadBackgroundWork {
        ThreadBackgroundWork(items: items ?? [
            .init(taskID: "cmd", kind: .command, label: "pnpm test", description: "pnpm test", childThreadID: nil, waiting: false),
        ], parentBusy: false, canOperateThread: canOperate)
    }

    private func status(_ work: ThreadBackgroundWork?, width: Double = 390, pending: Bool = false, draft: Bool = false,
                        canOpen: Bool = true, stopping: Bool = false) -> FloatingWorkingStatus? {
        ThreadFloatingControlLogic.backgroundStatus(work: work, isDraft: draft, isReady: true, hasPendingRequest: pending,
                                                    stopping: stopping, availableWidth: width, control: FloatingControlState(),
                                                    canOpenSheet: canOpen)
    }

    func testAStopStaysPendingWhileItsTasksRemainForTenSeconds() {
        let now = Date(timeIntervalSince1970: 100)
        let items = work().items
        XCTAssertTrue(ThreadBackgroundStopRequest(threadID: "t", taskIDs: ["cmd"], retryAt: nil).isPending(threadID: "t", tasks: items, now: now))
        let sent = ThreadBackgroundStopRequest(threadID: "t", taskIDs: ["cmd"], retryAt: now.addingTimeInterval(10))
        XCTAssertTrue(sent.isPending(threadID: "t", tasks: items, now: now))
        XCTAssertFalse(sent.isPending(threadID: "t", tasks: [], now: now), "the work it named is gone")
        XCTAssertFalse(sent.isPending(threadID: "t", tasks: items, now: now.addingTimeInterval(10)), "the retry window ended")
        XCTAssertFalse(sent.isPending(threadID: "other", tasks: items, now: now))
    }

    func testTheStatusShowsInTheCapsuleWithItsStopWhenItFits() throws {
        let capsule = try XCTUnwrap(status(work()))
        XCTAssertEqual(capsule.kind, .background)
        XCTAssertEqual(capsule.placement, .capsule)
        XCTAssertEqual(capsule.label, "Running · pnpm test")
        let control = ThreadFloatingControlLogic.withBackgroundStop(FloatingControlState(), status: capsule)
        XCTAssertEqual(control.stop, FloatingStopAction(label: "Stop", accessibilityLabel: "Stop background work", disabled: false))
        XCTAssertEqual(control.visibleSegments, [.stop(try XCTUnwrap(control.stop))], "Stop is the capsule's trailing action")
    }

    func testANarrowComposerMovesTheWorkToTheCardWithoutACapsuleStop() throws {
        let card = try XCTUnwrap(status(work(), width: 150))
        XCTAssertEqual(card.placement, .composerCard)
        XCTAssertEqual(card.cardBackgroundItems.map(\.label), ["pnpm test"])
        XCTAssertNil(ThreadFloatingControlLogic.withBackgroundStop(FloatingControlState(), status: card).stop)
    }

    func testStopIsDisabledWithoutPermissionAndReadsStoppingWhilePending() throws {
        let denied = try XCTUnwrap(status(work(canOperate: false)))
        XCTAssertEqual(ThreadFloatingControlLogic.withBackgroundStop(FloatingControlState(), status: denied).stop?.disabled, true)
        let stopping = try XCTUnwrap(status(work(), stopping: true))
        XCTAssertEqual(ThreadFloatingControlLogic.withBackgroundStop(FloatingControlState(), status: stopping).stop?.label, "Stopping...")
    }

    func testNoStatusWithoutItsSheetOnADraftOrUnderAPendingRequest() {
        XCTAssertNil(status(work(), canOpen: false), "no status points at a sheet that cannot open")
        XCTAssertNil(status(work(), pending: true), "an approval or question takes the slot")
        XCTAssertNil(status(work(), draft: true))
        XCTAssertNil(status(nil))
        XCTAssertNil(status(work(items: [])))
    }

    func testStoppingCallsTheThreadAndReportsAFailure() async {
        let client = PreviewGoatCoreClient()
        let model = ThreadFloatingControlModel()
        model.backgroundWork = work()
        let stop = Task { await model.stopBackgroundWork(threadID: "thr-ios-scaffold", client: client) }
        // discipline-allow: test-fixed-sleep polls for the sent stop with a deadline; it never reads a result after a fixed wait
        for _ in 0..<250 where model.backgroundStop?.retryAt == nil { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertNotNil(model.backgroundStop?.retryAt, "a sent stop waits for the work to clear")
        XCTAssertTrue(model.isBackgroundStopPending(threadID: "thr-ios-scaffold"))
        XCTAssertNil(model.backgroundStopFailure)
        stop.cancel()

        let failing = PreviewGoatCoreClient()
        failing.forcedError = .rpcFailure(message: "host refused")
        let other = ThreadFloatingControlModel()
        other.backgroundWork = work()
        await other.stopBackgroundWork(threadID: "thr-ios-scaffold", client: failing)
        XCTAssertNotNil(other.backgroundStopFailure)
        XCTAssertFalse(other.isBackgroundStopPending(threadID: "thr-ios-scaffold"), "a failed stop gives Stop back")
    }

    func testWithoutPermissionNothingIsStopped() async {
        let model = ThreadFloatingControlModel()
        model.backgroundWork = work(canOperate: false)
        await model.stopBackgroundWork(threadID: "thr-ios-scaffold", client: PreviewGoatCoreClient())
        XCTAssertNil(model.backgroundStop)
    }

    func testTheSheetRouteGatesTheEntry() {
        let registry = GoatDestinationRegistry()
        let nav = GoatNavigator(registry: registry, onUnregisteredRoute: { _ in })
        let ref = GoatThreadRef(environmentId: "mac-1", threadId: "t1")
        XCTAssertNil(ThreadChromeDestinations.routed(through: nav, thread: ref).floating.openBackgroundWork)
        registry.register(.threadBackgroundWork) { _ in Text("Background work") }
        XCTAssertNotNil(ThreadChromeDestinations.routed(through: nav, thread: ref).floating.openBackgroundWork)
    }
}
