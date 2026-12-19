import Foundation
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

@MainActor
final class ThreadReviewPass7Tests: XCTestCase {
    private let sampleThread = GoatThreadRef(environmentId: "env-local", threadId: "thr-review-pass7")

    private func makePreferences() -> SettingsPreferences {
        SettingsPreferences(storage: MemoryPreferenceStorage())
    }

    // MARK: - P7T2a-03: Review Git Menu Gating, Compact Formatting & Trailing Toolbar Order

    func testReviewGitMenuGatingCompactFormattingAndTrailingToolbarOrder() async throws {
        let client = PreviewGoatCoreClient()
        let vm = ThreadReviewViewModel(
            thread: sampleThread,
            client: client,
            preferences: makePreferences(),
            reviewSelection: ThreadReviewSelection(),
            selectionStore: ThreadReviewSelectionStore(),
            commentStore: ThreadReviewCommentSelectionStore(),
            feedbackStore: ThreadGitActionFeedbackStore()
        )

        // 1. Not a git repo
        client.configurePreviewGitStatus(
            ThreadGitStatusSnapshot(isRepo: false, refName: nil),
            for: sampleThread.threadId
        )
        await vm.load()
        XCTAssertFalse(vm.isGitRepo)
        XCTAssertEqual(vm.gitStatusSummary, "Not a repo")
        XCTAssertEqual(vm.quickGitAction.label, "Git unavailable")
        XCTAssertTrue(vm.quickGitAction.disabled)
        XCTAssertEqual(vm.quickGitAction.hint, "This workspace is not a git repository.")

        // 2. Behind upstream with gitPullSupported == false
        client.configurePreviewGitStatus(
            ThreadGitStatusSnapshot(
                isRepo: true,
                refName: "feature/very-long-branch-name-for-truncation-check",
                behindCount: 3,
                capabilities: ThreadGitCapabilities(canWriteSourceControl: true, gitPullSupported: false)
            ),
            for: sampleThread.threadId
        )
        await vm.refresh()
        XCTAssertTrue(vm.isGitRepo)
        XCTAssertEqual(vm.gitBranchLabel.count, 24)
        XCTAssertTrue(vm.gitBranchLabel.contains("…"))
        XCTAssertEqual(vm.gitStatusSummary, "3 behind")
        XCTAssertTrue(vm.quickGitAction.disabled)
        XCTAssertEqual(vm.quickGitAction.hint, ThreadGitActionsLogic.pullUnavailableHint)

        // 3. Read-only source control gates commit/push quick actions
        client.configurePreviewGitStatus(
            ThreadGitStatusSnapshot(
                isRepo: true,
                refName: "feat/readonly",
                hasWorkingTreeChanges: true,
                workingTreeFiles: [
                    ThreadGitWorkingTreeFile(path: "A.swift", insertions: 2, deletions: 0),
                    ThreadGitWorkingTreeFile(path: "B.swift", insertions: 1, deletions: 1),
                ],
                aheadCount: 1,
                pr: ThreadGitPullRequestInfo(number: 12, state: "open", url: "https://github.com/goat-si/goat/pull/12"),
                capabilities: ThreadGitCapabilities(canWriteSourceControl: false, gitPullSupported: true)
            ),
            for: sampleThread.threadId
        )
        await vm.refresh()
        XCTAssertEqual(vm.gitStatusSummary, "2 changed · 1 ahead · PR #12")
        XCTAssertTrue(vm.quickGitAction.disabled)
        XCTAssertEqual(vm.quickGitAction.hint, ThreadGitActionsLogic.readOnlySourceControlReason)

        // 4. Trailing toolbar declares selectDiffMenu (ellipsis) before gitControlsMenu (git)
        let screenURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Features/Review/ThreadReviewScreen.swift")
        let source = try String(contentsOf: screenURL, encoding: .utf8)
        let toolbarRange = try XCTUnwrap(source.range(of: "private var toolbarContent"))
        let toolbarSource = String(source[toolbarRange.lowerBound...])
        let selectDiffIndex = try XCTUnwrap(toolbarSource.range(of: "selectDiffMenu")?.lowerBound)
        let gitMenuIndex = try XCTUnwrap(toolbarSource.range(of: "gitControlsMenu")?.lowerBound)
        XCTAssertLessThan(selectDiffIndex, gitMenuIndex)
    }

    // MARK: - P7T2a-04: Split-View Back to Chat & Per-File Viewed Toggle (Auto-Collapse)

    func testPerFileViewedToggleAutoCollapsesAndSplitViewBackToChatNavigatesToThread() async throws {
        let client = PreviewGoatCoreClient()
        let selectionStore = ThreadReviewSelectionStore()
        let vm = ThreadReviewViewModel(
            thread: sampleThread,
            client: client,
            preferences: makePreferences(),
            reviewSelection: ThreadReviewSelection(),
            selectionStore: selectionStore,
            commentStore: ThreadReviewCommentSelectionStore(),
            feedbackStore: ThreadGitActionFeedbackStore()
        )
        await vm.load()
        let firstFile = try XCTUnwrap(vm.visibleFiles.first)

        XCTAssertFalse(vm.isFileViewed(firstFile.id))
        XCTAssertTrue(vm.isFileExpanded(firstFile.id))

        // Marking a file viewed sets viewed=true AND auto-collapses it (RN reviewFileVisibility.ts:118-128).
        vm.toggleFileViewed(firstFile.id)
        XCTAssertTrue(vm.isFileViewed(firstFile.id))
        XCTAssertFalse(vm.isFileExpanded(firstFile.id))

        // Unmarking viewed keeps collapsed state until user expands manually.
        vm.toggleFileViewed(firstFile.id)
        XCTAssertFalse(vm.isFileViewed(firstFile.id))
        XCTAssertFalse(vm.isFileExpanded(firstFile.id))

        // Split-view Back to chat: pops when stack has a previous entry, else selects `.thread(.existing(thread))`.
        let registry = GoatDestinationRegistry()
        registry.register(.thread) { _ in EmptyView() }
        registry.register(.threadReview) { _ in EmptyView() }
        let nav = GoatNavigator(registry: registry)
        nav.usesColumns = true
        nav.selectDetail(.threadReview(sampleThread))
        XCTAssertEqual(nav.path, [.threadReview(sampleThread)])
        vm.returnToThread(navigator: nav)
        XCTAssertEqual(nav.path, [.thread(.existing(sampleThread))])

        // When pushed onto a thread, returnToThread pops back to that thread.
        nav.navigate(.threadReview(sampleThread))
        XCTAssertEqual(nav.path, [.thread(.existing(sampleThread)), .threadReview(sampleThread)])
        vm.returnToThread(navigator: nav)
        XCTAssertEqual(nav.path, [.thread(.existing(sampleThread))])
    }
}
