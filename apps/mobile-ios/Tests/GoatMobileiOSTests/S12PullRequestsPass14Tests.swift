import Foundation
import XCTest
@testable import GoatMobileiOSCore

@MainActor
final class S12PullRequestsPass14Tests: XCTestCase {
    private func sourcesRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources", isDirectory: true)
    }

    /// P14C-05: PR list & Thread linked PR context menus title with `#number · repository` (RN `PullRequestListRow.tsx:68`, `LinkedPullRequestList.tsx:171`),
    /// while row headers keep `{repository} #{number}` (RN `PullRequestListRow.tsx:113`, `LinkedPullRequestList.tsx:116-119`).
    func testPullRequestAndLinkedRowContextMenusUseTargetSubtitle() throws {
        let root = sourcesRoot()
        let listComponents = try String(
            contentsOf: root.appendingPathComponent("Features/PullRequests/PullRequestsComponents.swift"),
            encoding: .utf8
        )
        let linkedSheet = try String(
            contentsOf: root.appendingPathComponent("Features/PullRequests/ThreadPullRequestsSheetView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(
            listComponents.contains("Section(PullRequestNumberFormatting.targetSubtitle(number: entry.number, repository: entry.repository))")
        )
        XCTAssertTrue(
            linkedSheet.contains("Section(PullRequestNumberFormatting.targetSubtitle(number: link.number, repository: link.repository))")
        )
    }
}
