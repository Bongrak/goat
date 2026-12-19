import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// Review P2s: the send follow-up runs only after a send went out, and a cancelled first load returns to idle.
@MainActor
final class S8SendFollowUpTests: XCTestCase {
    func testASendThatCouldNotGoOutDoesNotScrollOrCloseTheKeyboard() async {
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: TestGoatCoreClient())
        viewModel.draftText = "Not loaded yet"
        await viewModel.sendDraft()
        XCTAssertFalse(ThreadComposerBarView.sendSucceeded(viewModel))
    }

    func testASendThatWentOutFollowsUp() async {
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: TestGoatCoreClient())
        await viewModel.load()
        viewModel.draftText = "Hello"
        await viewModel.sendDraft()
        XCTAssertTrue(ThreadComposerBarView.sendSucceeded(viewModel))
    }

    /// Review round 2 P2: typing while the send is on its way must not cancel the follow-up of a send that went out.
    func testTypingWhileTheSendIsInFlightStillFollowsUp() async {
        let client = TestGoatCoreClient()
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: client)
        await viewModel.load()
        viewModel.draftText = "First"
        client.pauseNextSend = true
        let send = Task { await viewModel.sendDraft() }
        await client.waitUntilSendPaused()
        viewModel.draftText = "Typed meanwhile"
        client.resumePausedSend()
        await send.value
        XCTAssertNil(viewModel.sendErrorMessage)
        XCTAssertEqual(viewModel.draftText, "Typed meanwhile")
        XCTAssertTrue(ThreadComposerBarView.sendSucceeded(viewModel), "the send went out, so the feed follows the end")
    }

    func testACancelledFirstLoadReturnsToIdle() async {
        let client = TestGoatCoreClient()
        client.detailLoadError = CancellationError()
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: client)
        await viewModel.load()
        guard case .idle = viewModel.loadState else { return XCTFail("stuck in \(viewModel.loadState)") }
    }
}
