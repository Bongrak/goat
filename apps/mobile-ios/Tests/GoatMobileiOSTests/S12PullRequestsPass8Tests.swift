import Foundation
import XCTest
@testable import GoatMobileiOSCore

@MainActor
final class S12PullRequestsPass8Tests: XCTestCase {
    private final class FlakyStackClient: GoatCoreClientProtocol, @unchecked Sendable {
        let base = PreviewGoatCoreClient()
        var failNextStackLoad = true
        var stackCallCount = 0
        private func unused() -> GoatCoreError { .coreBindingNotAttached(operation: "unused") }

        func loadPullRequestDetailV2(target: GoatPullRequestTarget) async throws -> PullRequestDetailRecord {
            try await base.loadPullRequestDetailV2(target: target)
        }
        func loadPullRequestActivity(target: GoatPullRequestTarget) async throws -> PullRequestActivityRecord {
            try await base.loadPullRequestActivity(target: target)
        }
        func loadPullRequestDiff(target: GoatPullRequestTarget, commit: String?, cursor: String?) async throws -> PullRequestDiffPage {
            try await base.loadPullRequestDiff(target: target, commit: commit, cursor: cursor)
        }
        func loadPullRequestFilesViewed(target: GoatPullRequestTarget) async throws -> Set<String> {
            try await base.loadPullRequestFilesViewed(target: target)
        }
        func loadPullRequestChangeBreakdown(target: GoatPullRequestTarget) async throws -> [PullRequestChangeBreakdownItem] {
            try await base.loadPullRequestChangeBreakdown(target: target)
        }
        func loadPullRequestChecks(target: GoatPullRequestTarget) async throws -> [PrCheckRunItem] {
            try await base.loadPullRequestChecks(target: target)
        }
        func loadPullRequestLinkedThreads(target: GoatPullRequestTarget) async throws -> [PullRequestLinkedThread] {
            try await base.loadPullRequestLinkedThreads(target: target)
        }
        func loadPullRequestReviewGuide(target: GoatPullRequestTarget) async throws -> PullRequestReviewGuideEnvelope {
            try await base.loadPullRequestReviewGuide(target: target)
        }
        func loadPullRequestStack(target: GoatPullRequestTarget) async throws -> PullRequestStackRecord? {
            stackCallCount += 1
            if failNextStackLoad {
                failNextStackLoad = false
                throw NSError(domain: "S12Pass8Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Stack service temporarily unavailable."])
            }
            return try await base.loadPullRequestStack(target: target)
        }

        // Unused protocol stubs
        func loadWorkspaceSnapshot() async throws -> WorkspaceSnapshot { throw unused() }
        func selectMachine(id: String) async throws -> WorkspaceSnapshot { throw unused() }
        func reconnectMachine(id: String) async throws -> MachineSummary { throw unused() }
        func removeMachine(id: String) async throws -> WorkspaceSnapshot { throw unused() }
        func pairMachine(input: PairingMethodInput) async throws -> MachineSummary { throw unused() }
        func launchBotPrompt(botID: String, prompt: String, modelID: String?) async throws -> ThreadSummary { throw unused() }
        func searchThreads(query: ThreadSearchQuery) async throws -> ThreadPageResult { throw unused() }
        func setThreadPinned(threadID: String, isPinned: Bool) async throws -> ThreadSummary { throw unused() }
        func setThreadArchived(threadID: String, isArchived: Bool) async throws -> ThreadSummary { throw unused() }
        func resolveDecision(decisionID: String, action: InboxDecisionAction) async throws { throw unused() }
        func answerDecision(decisionID: String, answer: String) async throws { throw unused() }
        func snoozeInboxItem(itemID: String, durationLabel: String) async throws { throw unused() }
        func unsnoozeInboxItem(itemID: String) async throws { throw unused() }
        func markInboxItemRead(itemID: String) async throws { throw unused() }
        func markAllInboxRead() async throws { throw unused() }
        func loadThreadDetail(threadID: String, machineID: String?) async throws -> ThreadDetailSnapshot { throw unused() }
        func sendMessage(threadID: String, text: String, attachments: [ComposerAttachmentItem], configuration: ComposerConfiguration?) async throws -> ThreadMessageItem { throw unused() }
        func stopThreadRun(threadID: String) async throws -> ThreadDetailSnapshot { throw unused() }
        func updateComposerConfiguration(threadID: String, configuration: ComposerConfiguration) async throws -> ComposerConfiguration { throw unused() }
        func queueOutboxMessage(threadID: String, text: String, attachments: [ComposerAttachmentItem]) async throws -> OutboxMessageEntry { throw unused() }
        func retryOutboxMessage(entryID: String) async throws -> ThreadMessageItem { throw unused() }
        func cancelOutboxMessage(entryID: String) async throws { throw unused() }
        func loadLibrarySettings(identity: GoatAppIdentity) async throws -> LibrarySettingsSnapshot { throw unused() }
        func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async throws -> NotificationPrivacyMode { throw unused() }
        func updateAppearancePreference(_ preference: AppearancePreference) async throws -> AppearancePreference { throw unused() }
        func clearVolatileCache() async throws -> StorageCacheBreakdown { throw unused() }
        func loadDiffSnapshot(threadID: String?, scope: DiffScope) async throws -> DiffSnapshot { throw unused() }
        func loadDiffFile(threadID: String?, scope: DiffScope, path: String) async throws -> DiffFileDetail { throw unused() }
        func toggleDiffFileReviewed(threadID: String?, scope: DiffScope, path: String) async throws -> Bool { throw unused() }
        func loadDiffReviewComments(threadID: String?, path: String) async throws -> [PrReviewCommentItem] { throw unused() }
        func loadFilesSnapshot(threadID: String?, dirPath: String) async throws -> FilesSnapshot { throw unused() }
        func setDirectoryExpanded(threadID: String?, dirPath: String, expanded: Bool) async throws -> FilesSnapshot { throw unused() }
        func loadFilePreview(threadID: String?, path: String, startLine: Int, endLine: Int) async throws -> FilePreviewResult { throw unused() }
        func searchFiles(threadID: String?, query: String, limit: Int) async throws -> [FileSearchMatchItem] { throw unused() }
        func invalidateFilePath(threadID: String?, path: String) async throws -> FilesSnapshot { throw unused() }
        func loadTerminalSnapshot(threadID: String?) async throws -> TerminalSnapshot { throw unused() }
        func selectTerminalSession(sessionID: String) async throws -> TerminalSnapshot { throw unused() }
        func createTerminalSession(threadID: String?, cwd: String?, title: String?) async throws -> TerminalSessionItem { throw unused() }
        func sendTerminalInput(sessionID: String, input: String) async throws -> TerminalSessionItem { throw unused() }
        func clearTerminalScrollback(sessionID: String) async throws -> TerminalSessionItem { throw unused() }
        func reconnectTerminalSession(sessionID: String) async throws -> TerminalSessionItem { throw unused() }
        func closeTerminalSession(sessionID: String) async throws -> TerminalSnapshot { throw unused() }
        func loadPullRequests(filter: PrFilter) async throws -> PrSnapshot { throw unused() }
        func loadPullRequestDetail(prID: String) async throws -> PrDetailItem { throw unused() }
        func setPullRequestWatched(prID: String, watched: Bool) async throws -> PrSummaryItem { throw unused() }
        func performPullRequestAction(prID: String, action: PrActionKind) async throws -> PrDetailItem { throw unused() }
    }

    private func sourcesURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Features/PullRequests", isDirectory: true)
    }

    /// P8B2-01: Stack layers with `state == .draft` report draft-ready copy instead of closed-layer copy.
    func testStackMergeEvaluatorTreatsDraftStateLayerAsDraftNotClosed() {
        let stack = PullRequestStackRecord(
            number: 11,
            baseBranch: "main",
            layers: [
                PullRequestStackLayer(
                    number: 101,
                    projectId: "proj-a",
                    repository: "goat-si/goat",
                    title: "Base layer",
                    headBranch: "feat/base",
                    headSha: "sha-101",
                    state: .draft,
                    isDraft: false,
                    position: 1,
                    total: 2,
                    isCurrent: false
                ),
                PullRequestStackLayer(
                    number: 102,
                    projectId: "proj-a",
                    repository: "goat-si/goat",
                    title: "Top layer",
                    headBranch: "feat/top",
                    headSha: "sha-102",
                    state: .open,
                    isDraft: false,
                    position: 2,
                    total: 2,
                    isCurrent: true
                ),
            ],
            isFresh: true
        )

        let eval = PullRequestStackMergeEvaluator.evaluate(
            stack: stack,
            number: 102,
            singular: "pull request",
            supportsStackActions: true,
            isStackLoaded: true,
            stackLoadError: nil
        )
        XCTAssertEqual(eval.blockedReason, "Mark every layer being merged ready for review.")

        // A genuinely closed layer still reports closed-layer copy.
        let closedStack = PullRequestStackRecord(
            number: 11,
            baseBranch: "main",
            layers: [
                PullRequestStackLayer(
                    number: 101,
                    projectId: "proj-a",
                    repository: "goat-si/goat",
                    title: "Closed base",
                    headBranch: "feat/base",
                    headSha: "sha-101",
                    state: .closed,
                    isDraft: false,
                    position: 1,
                    total: 2,
                    isCurrent: false
                ),
                stack.layers[1],
            ],
            isFresh: true
        )
        let closedEval = PullRequestStackMergeEvaluator.evaluate(
            stack: closedStack,
            number: 102,
            singular: "pull request",
            supportsStackActions: true,
            isStackLoaded: true,
            stackLoadError: nil
        )
        XCTAssertEqual(closedEval.blockedReason, "Reopen the closed layers before merging this stack.")
    }

    /// P8B2-02: `reloadStack()` recovers cleanly from a failed stack lookup.
    func testReloadStackRecoversFromFailedStackLoad() async {
        let client = FlakyStackClient()
        let prefs = PullRequestPreferencesStore(
            storage: MemoryPullRequestStorage(),
            settingsPreferences: SettingsPreferences(storage: MemoryPreferenceStorage())
        )
        let coordinator = PullRequestCoordinatorStore(client: client, preferences: prefs)
        let target = GoatPullRequestTarget(
            environmentId: "mac-studio",
            projectId: "proj-goat",
            repository: "goat-si/goat",
            number: 6528
        )
        let vm = PullRequestDetailViewModel(target: target, coordinator: coordinator)

        await vm.loadAll()
        XCTAssertFalse(vm.isStackLoaded)
        XCTAssertNotNil(vm.stackLoadError)
        XCTAssertNil(vm.stack)

        await vm.reloadStack()
        XCTAssertTrue(vm.isStackLoaded)
        XCTAssertNil(vm.stackLoadError)
        XCTAssertEqual(vm.stack?.number, 1)
        XCTAssertEqual(client.stackCallCount, 2)
    }

    /// P8B2-01, P8B2-02, P8B2-03 source parity checks on Overview, Detail, File, Reviewers, and DetailViewModel.
    func testPass8OverviewMergeDraftAndTerminologyGuards() throws {
        let dir = sourcesURL()
        let overview = try String(contentsOf: dir.appendingPathComponent("PullRequestOverviewContentView.swift"), encoding: .utf8)
        let detail = try String(contentsOf: dir.appendingPathComponent("PullRequestDetailView.swift"), encoding: .utf8)
        let fileScreen = try String(contentsOf: dir.appendingPathComponent("PullRequestFileScreenView.swift"), encoding: .utf8)
        let reviewers = try String(contentsOf: dir.appendingPathComponent("PullRequestReviewersView.swift"), encoding: .utf8)
        let vm = try String(contentsOf: dir.appendingPathComponent("PullRequestDetailViewModel.swift"), encoding: .utf8)

        // P8B2-02: auto-merge disables primary merge button, offline shows "Reconnect to merge", error offers "Retry stack lookup"
        XCTAssertTrue(overview.contains("detail.autoMergeMethod == nil"))
        XCTAssertTrue(overview.contains("\"Reconnect to merge\""))
        XCTAssertTrue(overview.contains("\"Retry stack lookup\""))

        // P8B2-03: stack footer & changeRequestSingular terminology
        XCTAssertTrue(overview.contains("Open a layer to review it or merge the stack through that layer."))
        XCTAssertTrue(overview.contains("Reopen \\(entry.changeRequestSingular)"))
        XCTAssertTrue(detail.contains("Close \\(singular)"))
        XCTAssertTrue(detail.contains("Reopen \\(singular)"))
        XCTAssertTrue(detail.contains("Work on \\(singular)"))
        XCTAssertTrue(fileScreen.contains("detail?.entry.changeRequestSingular ?? \"pull request\""))

        // P8B2-01: draft state treated as open in Reviewers & live checks refresh
        XCTAssertTrue(reviewers.contains("detail.entry.state == .open || detail.entry.state == .draft"))
        XCTAssertTrue(vm.contains("current.entry.state == .open || current.entry.state == .draft"))
    }

    /// Terra R2 P2: URL-target label mutation persists across subsequent detail and label-candidate reads.
    func testPreviewURLTargetLabelMutationPersistsAcrossReads() async throws {
        let client = PreviewGoatCoreClient()
        let urlTarget = GoatPullRequestTarget(
            environmentId: "mac-studio",
            projectId: "",
            repository: "goat-si/goat",
            number: 6528
        )
        _ = try await client.setPullRequestLabels(target: urlTarget, labels: ["docs"], applied: true)
        let refreshedDetail = try await client.loadPullRequestDetailV2(target: urlTarget)
        XCTAssertTrue(refreshedDetail.entry.labels.contains(where: { $0.name == "docs" }))

        let refreshedCandidates = try await client.loadPullRequestLabelCandidates(target: urlTarget)
        let docsCandidate = try XCTUnwrap(refreshedCandidates.labels.first(where: { $0.name == "docs" }))
        XCTAssertTrue(docsCandidate.isApplied)
    }
}
