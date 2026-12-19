import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// Terminal's Attach output stages the session output on its thread's draft (RN TerminalOverlayControls.tsx:245-251).
@MainActor
final class S8TerminalAttachOutputTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("s8-term-attach-\(UUID().uuidString)")

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testAttachOutputPutsTheSessionOutputOnTheThreadsDraft() throws {
        let store = ComposerDraftStore(fileURL: directory.appendingPathComponent("drafts.json"), scheduler: { _, work in work() })
        let thread = GoatThreadRef(environmentId: "mac-studio", threadId: "thr-term")
        let attached = try XCTUnwrap(TerminalAttachOutput.attach(
            sessionID: "term-1", label: "Terminal 1", lines: ["$ make", "FAIL: test_x"], thread: thread, store: store
        ))
        let fileURL = try XCTUnwrap(URL(string: attached.localURI))
        XCTAssertEqual(try String(contentsOf: fileURL, encoding: .utf8), "$ make\nFAIL: test_x")
        let draft = try XCTUnwrap(store.draft(for: ComposerDraftStore.key(environmentID: "mac-studio", threadID: "thr-term")))
        XCTAssertEqual(draft.attachmentItems.map(\.id), [attached.id])
    }
}
