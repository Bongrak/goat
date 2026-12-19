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

    func testACancelledFirstLoadReturnsToIdle() async {
        let client = TestGoatCoreClient()
        client.detailLoadError = CancellationError()
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: client)
        await viewModel.load()
        guard case .idle = viewModel.loadState else { return XCTFail("stuck in \(viewModel.loadState)") }
    }
}
