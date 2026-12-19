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

    /// P14C-06: Stack card rows show layer title (or headBranch) as title and `#number · i of n` as detail (RN `PullRequestStackCard.tsx:68-73`).
    func testStackCardRowShowsLayerTitleAndPositionDetail() throws {
        XCTAssertEqual(
            PullRequestNumberFormatting.stackLayerPrimaryTitle(title: "Thread chrome & Git menu", headBranch: "feat/chrome"),
            "Thread chrome & Git menu"
        )
        XCTAssertEqual(
            PullRequestNumberFormatting.stackLayerPrimaryTitle(title: nil, headBranch: "feat/chrome"),
            "feat/chrome"
        )
        XCTAssertEqual(
            PullRequestNumberFormatting.stackLayerDetail(number: 6528, position: 2, total: 3),
            "#6528 \u{00B7} 2 of 3"
        )
        let overview = try String(
            contentsOf: sourcesRoot().appendingPathComponent("Features/PullRequests/PullRequestOverviewContentView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(overview.contains("PullRequestNumberFormatting.stackLayerPrimaryTitle(title: layer.title, headBranch: layer.headBranch)"))
        XCTAssertTrue(overview.contains("PullRequestNumberFormatting.stackLayerDetail(number: layer.number, position: index + 1, total: stack.layers.count)"))
    }
}
