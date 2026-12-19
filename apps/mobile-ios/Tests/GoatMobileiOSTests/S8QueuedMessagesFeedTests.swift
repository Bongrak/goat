import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// L8-09 in the feed: a queued message is a user message at the end of the thread with RN's queued footer
/// (renderMessageEntry.tsx:550-551, 584-585), and stays there across refreshes until the outbox sends it.
@MainActor
final class S8QueuedMessagesFeedTests: XCTestCase {
    func testAQueuedMessageEndsTheThreadWithItsStatus() async {
        let client = TestGoatCoreClient()
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: client)
        await viewModel.load()
        client.simulateOfflineForThreadIDs = ["thr-ios-scaffold"]
        viewModel.draftText = "Ship it when the host is back"
        await viewModel.sendDraft()

        let last = viewModel.messages.last
        XCTAssertEqual(last?.role, .user)
        XCTAssertEqual(last?.body, "Ship it when the host is back")
        guard case .queued(let entry)? = last?.localTime else { return XCTFail("the last message is not the queued one") }
        XCTAssertEqual(entry.id, viewModel.outboxEntries.first?.id)
        XCTAssertEqual(last.map { ThreadMessageTimestamp.label(for: $0) }, "Pending")

        await viewModel.refreshSilently()
        XCTAssertEqual(viewModel.messages.filter { if case .queued = $0.localTime { return true }; return false }.count, 1,
                       "a refresh keeps exactly one queued message")
    }
}
