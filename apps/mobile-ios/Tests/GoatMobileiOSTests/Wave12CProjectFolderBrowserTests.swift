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
