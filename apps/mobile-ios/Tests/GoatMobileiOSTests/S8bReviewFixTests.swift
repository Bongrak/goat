import XCTest
@testable import GoatMobileiOSCore

/// Regressions for the S8b C-Gate round 1 findings.
final class S8bReviewFixTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("s8b-fix-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// P1: a saved draft keeps its attachments after the staging cache is purged.
    @MainActor
    func testDraftAttachmentsSurviveCachePurge() throws {
        let staged = directory.appendingPathComponent("cache/report.txt")
        try FileManager.default.createDirectory(at: staged.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("report".utf8).write(to: staged)
        let fileURL = directory.appendingPathComponent("drafts/composer-drafts/drafts.json")
        let store = ComposerDraftStore(fileURL: fileURL, scheduler: ManualDraftScheduler().schedule)
        let vm = ThreadDetailViewModel(threadID: "thr-ios-scaffold", machineID: "mac-studio", client: PreviewGoatCoreClient(), draftStore: store)
        vm.stagedAttachments = [ComposerAttachmentItem(id: "r1", fileName: "report.txt", mimeType: "text/plain", sizeLabel: "6 B", localURI: staged.absoluteString)]
        store.flush()
        try FileManager.default.removeItem(at: staged.deletingLastPathComponent())

        let restarted = ComposerDraftStore(fileURL: fileURL, scheduler: ManualDraftScheduler().schedule)
        let reopened = ThreadDetailViewModel(threadID: "thr-ios-scaffold", machineID: "mac-studio", client: PreviewGoatCoreClient(), draftStore: restarted)
        let restored = try XCTUnwrap(reopened.stagedAttachments.first)
        let url = try XCTUnwrap(URL(string: restored.localURI))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "report")
    }

    /// P1: a draft store failure is visible on the composer.
    @MainActor
    func testUnreadableDraftFileIsSurfaced() throws {
        let fileURL = directory.appendingPathComponent("composer-drafts/drafts.json")
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{".utf8).write(to: fileURL)
        let vm = ThreadDetailViewModel(
            threadID: "thr-ios-scaffold",
            client: PreviewGoatCoreClient(),
            draftStore: ComposerDraftStore(fileURL: fileURL, scheduler: ManualDraftScheduler().schedule)
        )
        XCTAssertNotNil(vm.draftPersistenceError)
    }

    /// P1: without a way to open the side chat the commands stay dormant and /side sends as a message.
    @MainActor
    func testSideCommandsNeedAnOpener() async {
        let client = PreviewGoatCoreClient()
        let vm = ThreadDetailViewModel(threadID: "thr-ios-scaffold", machineID: "mac-studio", client: client)
        await vm.load()
        vm.draftText = "/"
        XCTAssertFalse(vm.autocompleteSuggestions.contains { $0.title == "/side" })
        vm.draftText = "/side hello"
        await vm.sendDraft()
        XCTAssertTrue(client.recordedSideChatPrompts.isEmpty)
        XCTAssertEqual(client.recordedDispatchModes.count, 1)
    }

    /// P2: finishing a streamed message keeps side chat eligibility.
    @MainActor
    func testStreamingCompletionKeepsSideChatEligibility() async {
        let vm = ThreadDetailViewModel(threadID: "thr-ios-scaffold", machineID: "mac-studio", client: PreviewGoatCoreClient())
        vm.canOpenSideChat = true
        await vm.load()
        XCTAssertTrue(vm.sideChatAllowed)
        vm.appendStreamingChunk("partial", for: vm.messages.last?.id ?? "")
        vm.finalizeStreamingTail()
        XCTAssertTrue(vm.sideChatAllowed)
    }
}
