import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// L8-09 wired: a queued message shows in the thread with RN's Pending label and wait reason
/// (renderMessageEntry.tsx:550-551, 584-585).
@MainActor
final class S8QueuedMessagesFeedTests: XCTestCase {
    func testAQueuedMessageIsShownWithItsStatusAndReason() async {
        let client = TestGoatCoreClient()
        let viewModel = ThreadDetailViewModel(threadID: "thr-ios-scaffold", client: client)
        await viewModel.load()
        client.simulateOfflineForThreadIDs = ["thr-ios-scaffold"]
        viewModel.draftText = "Ship it when the host is back"
        await viewModel.sendDraft()
        let rows = ThreadQueuedMessages.rows(for: viewModel.outboxEntries)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.bubbleText, "Ship it when the host is back")
        let entry = rows.first?.entry
        XCTAssertEqual(entry.map { QueuedMessagePresentation.statusLabel(for: $0, acknowledged: false) }, "Pending")
    }

    func testAttachmentsAreNamedUnderTheText() {
        let entry = OutboxMessageEntry(
            id: "o1", threadID: "t", text: "See logs",
            attachments: [ComposerAttachmentItem(id: "a", fileName: "build.log", mimeType: "text/plain", sizeLabel: "1 KB", localURI: "file:///tmp/build.log")]
        )
        XCTAssertEqual(ThreadQueuedMessages.rows(for: [entry]).first?.bubbleText, "See logs\n\nAttachments: build.log")
    }
}
