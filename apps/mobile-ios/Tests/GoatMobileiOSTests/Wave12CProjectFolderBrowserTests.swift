import XCTest
@testable import GoatMobileiOSCore

@MainActor final class Wave12CProjectFolderBrowserTests: XCTestCase {
    func testReadyListingOffersNewFolderAndPrefillsUntakenName() async {
        let model = ProjectFolderBrowserViewModel(client: ProjectFolderBrowserPreviewClient(), canRead: true, canWrite: true, connected: true)
        await model.load("~/Developer/")
        model.openSheet(typed: "new-app")
        XCTAssertEqual(model.sheetName, "new-app")
    }
}

extension Wave12CProjectFolderBrowserTests {
    func testHostRefusalSentences() {
        XCTAssertEqual(ProjectFolderHostRefusal(reason: "already_exists").folderMessage, "A file or folder with this name already exists.")
        XCTAssertEqual(ProjectFolderHostRefusal(reason: "protected_location").folderMessage, "Folders cannot be created in this location.")
        XCTAssertEqual(ProjectFolderHostRefusal(reason: "unknown", message: "Try again").folderMessage, "Try again")
    }
}

private actor DelayedFolderClient: ProjectFolderBrowsingClient {
    private var continuation: CheckedContinuation<String, any Error>?
    private var started: CheckedContinuation<Void, Never>?
    func browse(path: String) async throws -> ProjectFolderListing { .init(parentPath: path, names: []) }
    func create(parent: String, name: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            started?.resume(); started = nil
        }
    }
    func waitForCreate() async {
        if continuation != nil { return }
        await withCheckedContinuation { started = $0 }
    }
    func finish() { continuation?.resume(returning: "first"); continuation = nil }
}

extension Wave12CProjectFolderBrowserTests {
    func testDismissedSheetDoesNotCloseReopenedSheet() async {
        let client = DelayedFolderClient()
        let model = ProjectFolderBrowserViewModel(client: client, canRead: true, canWrite: true, connected: true)
        await model.load("/home/")
        model.openSheet(typed: "first")
        let task = Task { await model.create(name: "first") }
        await client.waitForCreate()
        model.closeSheet()
        // Simulate a newer sheet without a new browse response.
        model.openSheet(typed: "second")
        await client.finish()
        await task.value
        XCTAssertEqual(model.sheetName, "second")
    }
}

private actor RecordingFolderClient: ProjectFolderBrowsingClient {
    var lastPath = ""
    func browse(path: String) async throws -> ProjectFolderListing {
        lastPath = path
        return .init(parentPath: path, names: ["docs", "src", ".hidden"])
    }
    func create(parent: String, name: String) async throws -> String { name }
    func recorded() -> String { lastPath }
}

extension Wave12CProjectFolderBrowserTests {
    func testTypedLeafBrowsesParent() async {
        let client = RecordingFolderClient()
        let model = ProjectFolderBrowserViewModel(client: client, canRead: true, canWrite: true, connected: true)
        await model.load("/home/do")
        let path = await client.recorded()
        XCTAssertEqual(path, "/home/")
    }
}
