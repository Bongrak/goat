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

    /// Review round 2: many long queued messages are feed entries after the host's messages, and the pending slot
    /// above the composer (capped at the screen height) never mounts them.
    func testManyLongQueuedMessagesAreFeedEntriesNotPendingSlotRows() async throws {
        let client = TestGoatCoreClient()
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: client)
        await viewModel.load()
        let hostCount = viewModel.messages.count
        client.simulateOfflineForThreadIDs = ["thr-ios-scaffold"]
        let long = String(repeating: "A long line that wraps on a phone. ", count: 40)
        for index in 0..<6 {
            viewModel.draftText = "\(index) \(long)"
            await viewModel.sendDraft()
        }
        XCTAssertEqual(viewModel.outboxEntries.count, 6)

        let detail = try XCTUnwrap(viewModel.feedDetail)
        let source = ThreadFeedSourceResolver.resolve(
            feed: detail.feed, messages: detail.messages, isStreamingActive: detail.isStreamingActive
        ).source
        let feedMessageIDs = source.entries.compactMap { entry -> String? in
            if case .message(let message) = entry { return message.item.id }
            return nil
        }
        let queuedIDs = viewModel.outboxEntries.map { ThreadQueuedMessages.messageIDPrefix + $0.id }
        XCTAssertEqual(Array(feedMessageIDs.suffix(6)), queuedIDs, "queued messages end the feed in send order")
        XCTAssertEqual(viewModel.messages.count, hostCount + 6)

        let viewSource = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/Features/Thread/ThreadDetailView.swift"),
            encoding: .utf8
        )
        let pendingSlot = try XCTUnwrap(viewSource.range(of: "} pending: {")).upperBound
        let composerSlot = try XCTUnwrap(viewSource.range(of: "} composer: {")).lowerBound
        let pendingCode = viewSource[pendingSlot..<composerSlot]
            .split(separator: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        XCTAssertFalse(pendingCode.contains("Queued"), "the capped pending slot holds only the cards")
        XCTAssertTrue(pendingCode.contains("ThreadPendingRequestsView"))
    }
}
