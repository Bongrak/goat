import Foundation
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

@MainActor
final class ThreadGitPass7Tests: XCTestCase {
    private let thread = GoatThreadRef(environmentId: "env-local", threadId: "thr-git-pass7")

    // MARK: - P7T2a-06 & P7T1b-05: Thread Chrome Git Bridge & Inert Menu Guard

    func testThreadGitChromeBridgeWiresConfirmRunPullAndInAppPullRequestOnly() async throws {
        let client = PreviewGoatCoreClient()
        let feedback = ThreadGitActionFeedbackStore()

        // Unregistered navigator -> confirmGitAction & openChangeRequest stay nil (no dead buttons).
        let emptyNav = GoatNavigator(registry: GoatDestinationRegistry())
        let emptyActions = ThreadGitChromeBridge.actions(
            for: thread,
            projectId: "proj-goat",
            navigator: emptyNav,
            client: client,
            feedbackStore: feedback
        )
        XCTAssertNil(emptyActions.confirmGitAction)
        XCTAssertNil(emptyActions.openChangeRequest)
        XCTAssertNotNil(emptyActions.runGitAction)
        XCTAssertNotNil(emptyActions.pullBranch)

        // Registered `.gitConfirm` & `.pullRequest` -> routes cleanly to both, never Safari.
        let registry = GoatDestinationRegistry()
        registry.register(.gitConfirm) { _ in EmptyView() }
        registry.register(.pullRequest) { _ in EmptyView() }
        let nav = GoatNavigator(registry: registry)
        let actions = ThreadGitChromeBridge.actions(
            for: thread,
            projectId: "proj-goat",
            navigator: nav,
            client: client,
            feedbackStore: feedback
        )

        let confirm = try XCTUnwrap(actions.confirmGitAction)
        confirm(.commitPushPR)
        XCTAssertEqual(nav.presentations.last?.root, .gitConfirm(thread, confirmAction: .commitPushPR))

        let openPR = try XCTUnwrap(actions.openChangeRequest)
        XCTAssertFalse(openPR("https://example.com/not-a-pr"))
        XCTAssertTrue(openPR("https://github.com/goat-si/goat/pull/77"))
        XCTAssertEqual(
            nav.presentations.last?.path.last,
            .pullRequest(
                environmentId: thread.environmentId,
                projectId: "proj-goat",
                repository: "goat-si/goat",
                number: 77
            )
        )

        // Inert Git toolbar guard (P7T1b-05)
        XCTAssertFalse(
            ThreadGitChromeBridge.hasActionableGitMenuEntry(
                isRepo: false,
                quickActionDisabled: true,
                canOpenQuickAction: false,
                canOpenReview: true,
                canOpenGitOverview: false,
                mergeBackAvailable: false,
                canMergeBack: false
            )
        )
        XCTAssertTrue(
            ThreadGitChromeBridge.hasActionableGitMenuEntry(
                isRepo: true,
                quickActionDisabled: true,
                canOpenQuickAction: false,
                canOpenReview: true,
                canOpenGitOverview: false,
                mergeBackAvailable: false,
                canMergeBack: false
            )
        )
    }
}
