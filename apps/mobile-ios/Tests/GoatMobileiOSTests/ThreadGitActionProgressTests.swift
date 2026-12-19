import Foundation
import XCTest
@testable import GoatMobileiOSCore

@MainActor
final class ThreadGitActionProgressTests: XCTestCase {
    private let threadA = GoatThreadRef(environmentId: "env-local", threadId: "thr-progress-a")
    private let threadB = GoatThreadRef(environmentId: "env-local", threadId: "thr-progress-b")

    /// Controlled timer driver so 5-second auto-dismiss tests stay deterministic with zero sleeps.
    @MainActor
    private final class ManualTimerDriver {
        struct Entry {
            let duration: Duration
            let fire: @MainActor () -> Void
            var cancelled: Bool = false
        }

        var entries: [Entry] = []

        func schedule(duration: Duration, fire: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
            let index = entries.count
            entries.append(Entry(duration: duration, fire: fire))
            return { [weak self] in
                self?.entries[index].cancelled = true
            }
        }

        func fireAllUncancelled() {
            for idx in entries.indices where !entries[idx].cancelled {
                entries[idx].fire()
            }
        }
    }

    func testRunningSuccessAutoDismissAndElapsedFormatting() {
        let driver = ManualTimerDriver()
        let store = ThreadGitActionFeedbackStore(
            successAutoDismissDuration: .seconds(5),
            autoDismissScheduler: driver.schedule
        )
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        XCTAssertEqual(store.progress(for: threadA), .idle)
        XCTAssertFalse(store.isRunning(for: threadA))

        let token = store.beginRunning(label: "Committing, pushing & creating PR", startedAt: start, for: threadA)
        XCTAssertTrue(store.isRunning(for: threadA))
        XCTAssertEqual(
            store.progress(for: threadA),
            .running(label: "Committing, pushing & creating PR", startedAt: start, lastOutputLine: nil)
        )
        XCTAssertEqual(store.progress(for: threadB), .idle)

        store.updateRunningOutput("remote: Create a pull request", for: threadA, actionToken: token)
        XCTAssertEqual(
            store.progress(for: threadA),
            .running(
                label: "Committing, pushing & creating PR",
                startedAt: start,
                lastOutputLine: "remote: Create a pull request"
            )
        )

        store.recordSuccess(
            title: "Created pull request #42",
            prUrl: "https://github.com/goat-si/goat/pull/42",
            for: threadA,
            actionToken: token
        )
        XCTAssertFalse(store.isRunning(for: threadA))
        XCTAssertNil(store.failure(for: threadA))
        XCTAssertEqual(
            store.progress(for: threadA),
            .success(
                title: "Created pull request #42",
                description: nil,
                prUrl: "https://github.com/goat-si/goat/pull/42"
            )
        )
        XCTAssertEqual(driver.entries.count, 1)
        XCTAssertEqual(driver.entries[0].duration, .seconds(5))

        // 5s auto-dismiss clears success back to .idle.
        driver.fireAllUncancelled()
        XCTAssertEqual(store.progress(for: threadA), .idle)

        // Elapsed formatter matches RN use-vcs-action-state.ts:104-109.
        XCTAssertNil(ThreadGitActionFeedbackStore.formatElapsedDescription(startedAt: start, now: start.addingTimeInterval(1.9)))
        XCTAssertEqual(
            ThreadGitActionFeedbackStore.formatElapsedDescription(startedAt: start, now: start.addingTimeInterval(2.0)),
            "Running for 2s"
        )
        XCTAssertEqual(
            ThreadGitActionFeedbackStore.formatElapsedDescription(startedAt: start, now: start.addingTimeInterval(12.8)),
            "Running for 12s"
        )
    }

    func testSecondActionWhileFirstIsRunningIgnoresStaleCompletion() {
        let driver = ManualTimerDriver()
        let store = ThreadGitActionFeedbackStore(autoDismissScheduler: driver.schedule)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let t1 = t0.addingTimeInterval(1)

        let firstToken = store.beginRunning(label: "Pushing changes", startedAt: t0, for: threadA)
        let secondToken = store.beginRunning(label: "Pulling latest changes", startedAt: t1, for: threadA)
        XCTAssertNotEqual(firstToken, secondToken)
        XCTAssertEqual(
            store.progress(for: threadA),
            .running(label: "Pulling latest changes", startedAt: t1, lastOutputLine: nil)
        )

        // Stale output, success, failure, and cancel from action #1 must be ignored.
        store.updateRunningOutput("stale line", for: threadA, actionToken: firstToken)
        store.recordSuccess(title: "Pushed", prUrl: nil, for: threadA, actionToken: firstToken)
        store.recordFailure(title: "Push failed", description: "stale", for: threadA, actionToken: firstToken)
        store.dismissIfCurrent(for: threadA, actionToken: firstToken)
        XCTAssertEqual(
            store.progress(for: threadA),
            .running(label: "Pulling latest changes", startedAt: t1, lastOutputLine: nil)
        )
        XCTAssertNil(store.failure(for: threadA))
        XCTAssertTrue(driver.entries.isEmpty)

        // Action #2 finishing transitions cleanly to success.
        store.recordSuccess(title: "Pulled latest on main", for: threadA, actionToken: secondToken)
        XCTAssertEqual(
            store.progress(for: threadA),
            .success(title: "Pulled latest on main", description: nil, prUrl: nil)
        )
    }

    func testFailureAfterSuccessCancelsAutoDismissAndStaysUntilDismissed() {
        let driver = ManualTimerDriver()
        let store = ThreadGitActionFeedbackStore(autoDismissScheduler: driver.schedule)

        store.recordSuccess(title: "Pushed feat/x", for: threadA)
        XCTAssertEqual(driver.entries.count, 1)
        XCTAssertFalse(driver.entries[0].cancelled)

        store.recordFailure(title: "Git action failed", description: "Non-fast-forward", for: threadA)
        XCTAssertTrue(driver.entries[0].cancelled)
        let expected = ThreadGitActionFailureMessage(title: "Git action failed", description: "Non-fast-forward")
        XCTAssertEqual(store.failure(for: threadA), expected)
        XCTAssertEqual(store.progress(for: threadA), .failure(expected))

        // Even if the stale timer callback fires, failure stays until explicitly dismissed.
        driver.entries[0].fire()
        XCTAssertEqual(store.progress(for: threadA), .failure(expected))
        XCTAssertEqual(store.failure(for: threadA), expected)

        store.dismiss(for: threadA)
        XCTAssertEqual(store.progress(for: threadA), .idle)
        XCTAssertNil(store.failure(for: threadA))
    }

    func testBridgeRunGitActionAndPullBranchDriveRunningSuccessAndFailureProgress() async throws {
        let driver = ManualTimerDriver()
        let store = ThreadGitActionFeedbackStore(autoDismissScheduler: driver.schedule)
        let client = ControlledGitProgressClient()
        let nav = GoatNavigator(registry: GoatDestinationRegistry())
        let actions = ThreadGitChromeBridge.actions(
            for: threadA,
            projectId: "proj-goat",
            navigator: nav,
            client: client,
            feedbackStore: store
        )

        // 1. runGitAction enters .running while awaiting host, then .success with prUrl.
        let runAction = try XCTUnwrap(actions.runGitAction)
        runAction(.commitPushPR)
        await waitUntil { store.isRunning(for: self.threadA) && client.hasPendingAction }
        guard case .running(let runLabel, _, _) = store.progress(for: threadA) else {
            return XCTFail("Expected .running state while runGitAction is in flight")
        }
        XCTAssertFalse(runLabel.isEmpty)

        client.resumeNextAction(
            .success(
                ThreadGitActionOutcome(
                    summary: "Opened pull request #99",
                    updatedStatus: ThreadGitStatusSnapshot(isRepo: true, refName: "feat/x"),
                    prURL: "https://github.com/goat-si/goat/pull/99"
                )
            )
        )
        await waitUntil {
            if case .success = store.progress(for: self.threadA) { return true }
            return false
        }
        XCTAssertEqual(
            store.progress(for: threadA),
            .success(
                title: "Opened pull request #99",
                description: nil,
                prUrl: "https://github.com/goat-si/goat/pull/99"
            )
        )

        // 2. pullBranch failure after success cancels auto-dismiss and persists failure.
        let pullBranch = try XCTUnwrap(actions.pullBranch)
        pullBranch()
        await waitUntil { store.isRunning(for: self.threadA) && client.hasPendingPull }
        XCTAssertTrue(driver.entries[0].cancelled)
        client.resumeNextPull(.failure(TestGitError("Merge conflict")))
        await waitUntil { store.failure(for: self.threadA) != nil }
        let failure = try XCTUnwrap(store.failure(for: threadA))
        XCTAssertEqual(failure.title, ThreadGitActionFeedbackStore.defaultFailureTitle)
        XCTAssertEqual(store.progress(for: threadA), .failure(failure))

        // 3. CancellationError dismisses current running state without posting a failure.
        runAction(.push)
        await waitUntil { store.isRunning(for: self.threadA) && client.hasPendingAction }
        client.resumeNextAction(.failure(CancellationError()))
        await waitUntil { store.progress(for: self.threadA) == .idle }
        XCTAssertNil(store.failure(for: threadA))
    }

    func testClearAllDoesNotReuseTokensAndRefreshOrBranchesGuardActiveActions() async throws {
        let driver = ManualTimerDriver()
        let store = ThreadGitActionFeedbackStore(autoDismissScheduler: driver.schedule)
        let firstToken = store.beginRunning(label: "Pushing changes", for: threadA)
        store.clearAll()
        let postClearToken = store.beginRunning(label: "Pulling latest changes", for: threadA)
        XCTAssertNotEqual(firstToken, postClearToken)

        // Pre-clearAll stale token must be ignored after clearAll().
        store.recordSuccess(title: "Stale push", for: threadA, actionToken: firstToken)
        store.recordFailure(title: "Stale fail", description: "old", for: threadA, actionToken: firstToken)
        store.dismissIfCurrent(for: threadA, actionToken: firstToken)
        XCTAssertTrue(store.isRunning(for: threadA))
        XCTAssertNil(store.failure(for: threadA))

        // GitOverviewViewModel.refresh() ignores CancellationError and does not clobber active progress.
        let statusClient = ControlledGitProgressClient()
        statusClient.statusResult = .success(ThreadGitStatusSnapshot(isRepo: true, refName: "feat/x"))
        let overviewVM = GitOverviewViewModel(thread: threadA, client: statusClient, feedbackStore: store)
        await overviewVM.load()
        XCTAssertNotNil(overviewVM.status)
        statusClient.statusResult = .failure(CancellationError())
        await overviewVM.refresh()
        XCTAssertTrue(store.isRunning(for: threadA))
        XCTAssertNil(store.failure(for: threadA))

        statusClient.statusResult = .failure(TestGitError("Transient refresh error"))
        await overviewVM.refresh()
        XCTAssertTrue(store.isRunning(for: threadA))
        XCTAssertNil(store.failure(for: threadA))

        // GitBranchesViewModel checkout drives .running and returns to .idle on success.
        let previewClient = PreviewGoatCoreClient()
        store.dismiss(for: threadA)
        let branchesVM = GitBranchesViewModel(thread: threadA, client: previewClient, feedbackStore: store)
        await branchesVM.load()
        let targetBranch = try XCTUnwrap(branchesVM.branches.first(where: { !branchesVM.isBranchDisabled($0) }))
        let switched = await branchesVM.checkoutBranch(targetBranch)
        XCTAssertTrue(switched)
        XCTAssertEqual(store.progress(for: threadA), .idle)
        XCTAssertNil(store.failure(for: threadA))
    }

    // MARK: - P11O-02: Manual Refresh Running + Connection Error, Outcome Description, Phase & Hook Progress

    func testManualRefreshEntersRunningAndShowsConnectionErrorWithoutFailureBanner() async {
        let driver = ManualTimerDriver()
        let store = ThreadGitActionFeedbackStore(autoDismissScheduler: driver.schedule)
        let client = ControlledGitProgressClient()
        client.statusResult = .success(ThreadGitStatusSnapshot(isRepo: true, refName: "feat/x"))

        let vm = GitOverviewViewModel(thread: threadA, client: client, feedbackStore: store)
        await vm.load()
        XCTAssertNotNil(vm.status)
        XCTAssertNil(vm.connectionErrorMessage)

        // Manual refresh enters .running("Refreshing source control status") while in flight.
        client.suspendNextStatusLoad()
        let refreshTask = Task { await vm.refresh() }
        await waitUntil { store.isRunning(for: self.threadA) && client.hasPendingStatusLoad }
        guard case .running(let label, _, _) = store.progress(for: threadA) else {
            return XCTFail("Expected .running state during manual refresh")
        }
        XCTAssertEqual(label, "Refreshing source control status")

        // On refresh error with existing status, record sheet-local connectionErrorMessage, NOT feedbackStore failure.
        client.resumeNextStatusLoad(.failure(TestGitError("Host offline")))
        await refreshTask.value
        XCTAssertEqual(store.progress(for: threadA), .idle)
        XCTAssertNil(store.failure(for: threadA))
        XCTAssertEqual(vm.connectionErrorMessage, "Host offline")

        // Subsequent successful refresh clears connectionErrorMessage and returns to .idle.
        client.statusResult = .success(ThreadGitStatusSnapshot(isRepo: true, refName: "feat/x"))
        await vm.refresh()
        XCTAssertNil(vm.connectionErrorMessage)
        XCTAssertEqual(store.progress(for: threadA), .idle)
    }

    func testStackedActionPropagatesOutcomeDescriptionAndStreamingPhaseHookEvents() async throws {
        let driver = ManualTimerDriver()
        let store = ThreadGitActionFeedbackStore(autoDismissScheduler: driver.schedule)
        let client = ControlledGitProgressClient()
        let nav = GoatNavigator(registry: GoatDestinationRegistry())
        let actions = ThreadGitChromeBridge.actions(
            for: threadA,
            projectId: "proj-goat",
            navigator: nav,
            client: client,
            feedbackStore: store
        )

        let runAction = try XCTUnwrap(actions.runGitAction)
        runAction(.commitPushPR)
        await waitUntil { store.isRunning(for: self.threadA) && client.hasPendingAction }

        client.emitActionProgress(.phaseStarted(label: "Committing..."))
        guard case .running(let p1Label, _, let p1Line) = store.progress(for: threadA) else {
            return XCTFail("Expected .running after phaseStarted")
        }
        XCTAssertEqual(p1Label, "Committing...")
        XCTAssertNil(p1Line)

        client.emitActionProgress(.hookStarted(hookName: "pre-commit"))
        guard case .running(let h1Label, _, let h1Line) = store.progress(for: threadA) else {
            return XCTFail("Expected .running after hookStarted")
        }
        XCTAssertEqual(h1Label, "Running pre-commit...")
        XCTAssertNil(h1Line)

        client.emitActionProgress(.hookOutput(text: "swiftlint passed"))
        guard case .running(let h2Label, _, let h2Line) = store.progress(for: threadA) else {
            return XCTFail("Expected .running after hookOutput")
        }
        XCTAssertEqual(h2Label, "Running pre-commit...")
        XCTAssertEqual(h2Line, "swiftlint passed")

        client.emitActionProgress(.hookFinished)
        guard case .running(let p2Label, _, let p2Line) = store.progress(for: threadA) else {
            return XCTFail("Expected .running after hookFinished")
        }
        XCTAssertEqual(p2Label, "Committing...")
        XCTAssertNil(p2Line)

        client.resumeNextAction(
            .success(
                ThreadGitActionOutcome(
                    summary: "Created PR #99",
                    description: "Pushed feat/x to origin",
                    updatedStatus: ThreadGitStatusSnapshot(isRepo: true, refName: "feat/x"),
                    prURL: "https://github.com/goat-si/goat/pull/99"
                )
            )
        )
        await waitUntil {
            if case .success = store.progress(for: self.threadA) { return true }
            return false
        }
        XCTAssertEqual(
            store.progress(for: threadA),
            .success(
                title: "Created PR #99",
                description: "Pushed feat/x to origin",
                prUrl: "https://github.com/goat-si/goat/pull/99"
            )
        )
    }

    // MARK: - P11O-03: Uniform "Git action failed" Title Across All Git & Review Failures

    func testAllGitAndReviewFailuresUseUniformGitActionFailedTitle() async throws {
        let store = ThreadGitActionFeedbackStore()
        let preview = PreviewGoatCoreClient()
        preview.configurePreviewGitStatus(
            ThreadGitStatusSnapshot(
                isRepo: true,
                refName: "feat/x",
                hasPrimaryRemote: true,
                hasUpstream: true,
                hasWorkingTreeChanges: true,
                workingTreeFiles: [ThreadGitWorkingTreeFile(path: "A.swift", insertions: 1, deletions: 0)],
                behindCount: 1,
                capabilities: ThreadGitCapabilities(canWriteSourceControl: true, gitPullSupported: true)
            ),
            for: threadA.threadId
        )

        let overview = GitOverviewViewModel(thread: threadA, client: preview, feedbackStore: store)
        await overview.load()
        let commit = GitCommitViewModel(thread: threadA, client: preview, feedbackStore: store)
        await commit.load()
        let branches = GitBranchesViewModel(thread: threadA, client: preview, feedbackStore: store)
        await branches.load()
        let targetBranch = try XCTUnwrap(branches.branches.first(where: { !branches.isBranchDisabled($0) }))

        preview.forcedError = .rpcFailure(message: "pull-err")
        _ = await overview.pullLatest()
        XCTAssertEqual(store.failure(for: threadA), .init(title: "Git action failed", description: "pull-err"))
        store.dismiss(for: threadA)

        preview.forcedError = .rpcFailure(message: "push-err")
        _ = await overview.runAction(ThreadGitActionRequest(action: .push))
        XCTAssertEqual(store.failure(for: threadA), .init(title: "Git action failed", description: "push-err"))
        store.dismiss(for: threadA)

        preview.forcedError = .rpcFailure(message: "commit-err")
        _ = await commit.submitCommit(featureBranch: false)
        XCTAssertEqual(store.failure(for: threadA), .init(title: "Git action failed", description: "commit-err"))
        store.dismiss(for: threadA)

        preview.forcedError = .rpcFailure(message: "branch-err")
        _ = await branches.checkoutBranch(targetBranch)
        XCTAssertEqual(store.failure(for: threadA), .init(title: "Git action failed", description: "branch-err"))
        store.dismiss(for: threadA)

        let review = ThreadReviewViewModel(
            thread: threadA,
            client: preview,
            preferences: SettingsPreferences(storage: MemoryPreferenceStorage()),
            reviewSelection: ThreadReviewSelection(),
            selectionStore: ThreadReviewSelectionStore(),
            commentStore: ThreadReviewCommentSelectionStore(),
            feedbackStore: store
        )
        preview.forcedError = nil
        await review.load()
        preview.forcedError = .rpcFailure(message: "review-commit-err")
        await review.runQuickGitAction(navigator: nil)
        XCTAssertEqual(store.failure(for: threadA), .init(title: "Git action failed", description: "review-commit-err"))
        store.dismiss(for: threadA)

        // Clean behind branch exercises Review's .runPull quick action.
        preview.forcedError = nil
        preview.configurePreviewGitStatus(
            ThreadGitStatusSnapshot(
                isRepo: true,
                refName: "feat/x",
                hasPrimaryRemote: true,
                hasUpstream: true,
                hasWorkingTreeChanges: false,
                behindCount: 2,
                capabilities: ThreadGitCapabilities(canWriteSourceControl: true, gitPullSupported: true)
            ),
            for: threadA.threadId
        )
        await review.refresh()
        preview.forcedError = .rpcFailure(message: "review-pull-err")
        await review.runQuickGitAction(navigator: nil)
        XCTAssertEqual(store.failure(for: threadA), .init(title: "Git action failed", description: "review-pull-err"))
    }

    private func waitUntil(
        maxTicks: Int = 200,
        file: StaticString = #filePath,
        line: UInt = #line,
        condition: @MainActor () -> Bool
    ) async {
        for _ in 0..<maxTicks {
            if condition() { return }
            await Task.yield()
        }
        XCTAssertTrue(condition(), "Timed out waiting for expected progress state", file: file, line: line)
    }
}

private struct TestGitError: LocalizedError, Sendable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private final class ControlledGitProgressClient: GoatCoreClientProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var actionContinuation: CheckedContinuation<ThreadGitActionOutcome, any Error>?
    private var actionProgressCallback: (@MainActor @Sendable (ThreadGitActionProgressEvent) -> Void)?
    private var pullContinuation: CheckedContinuation<ThreadGitActionOutcome, any Error>?
    private var statusContinuation: CheckedContinuation<ThreadGitStatusSnapshot, any Error>?
    private var shouldSuspendNextStatusLoad = false
    private var _statusResult: Result<ThreadGitStatusSnapshot, any Error>?

    var statusResult: Result<ThreadGitStatusSnapshot, any Error>? {
        get { lock.withLock { _statusResult } }
        set { lock.withLock { _statusResult = newValue } }
    }

    var hasPendingAction: Bool { lock.withLock { actionContinuation != nil } }
    var hasPendingPull: Bool { lock.withLock { pullContinuation != nil } }
    var hasPendingStatusLoad: Bool { lock.withLock { statusContinuation != nil } }

    func suspendNextStatusLoad() {
        lock.withLock { shouldSuspendNextStatusLoad = true }
    }

    func resumeNextStatusLoad(_ result: Result<ThreadGitStatusSnapshot, any Error>) {
        let cont = lock.withLock { () -> CheckedContinuation<ThreadGitStatusSnapshot, any Error>? in
            defer { statusContinuation = nil }
            return statusContinuation
        }
        cont?.resume(with: result)
    }

    func loadThreadGitStatus(thread: GoatThreadRef) async throws -> ThreadGitStatusSnapshot {
        let suspend = lock.withLock { () -> Bool in
            defer { shouldSuspendNextStatusLoad = false }
            return shouldSuspendNextStatusLoad
        }
        if suspend {
            return try await withCheckedThrowingContinuation { continuation in
                lock.withLock { statusContinuation = continuation }
            }
        }
        guard let result = statusResult else { throw unused() }
        return try result.get()
    }

    func runThreadGitAction(thread: GoatThreadRef, input: ThreadGitActionRequest) async throws -> ThreadGitActionOutcome {
        try await runThreadGitAction(thread: thread, input: input, onProgress: nil)
    }

    func runThreadGitAction(
        thread: GoatThreadRef,
        input: ThreadGitActionRequest,
        onProgress: (@MainActor @Sendable (ThreadGitActionProgressEvent) -> Void)?
    ) async throws -> ThreadGitActionOutcome {
        try await withCheckedThrowingContinuation { continuation in
            lock.withLock {
                actionContinuation = continuation
                actionProgressCallback = onProgress
            }
        }
    }

    @MainActor
    func emitActionProgress(_ event: ThreadGitActionProgressEvent) {
        let callback = lock.withLock { actionProgressCallback }
        callback?(event)
    }

    func pullThreadGitBranch(thread: GoatThreadRef) async throws -> ThreadGitActionOutcome {
        try await withCheckedThrowingContinuation { continuation in
            lock.withLock { pullContinuation = continuation }
        }
    }

    func resumeNextAction(_ result: Result<ThreadGitActionOutcome, any Error>) {
        let cont = lock.withLock { () -> CheckedContinuation<ThreadGitActionOutcome, any Error>? in
            defer {
                actionContinuation = nil
                actionProgressCallback = nil
            }
            return actionContinuation
        }
        cont?.resume(with: result)
    }

    func resumeNextPull(_ result: Result<ThreadGitActionOutcome, any Error>) {
        let cont = lock.withLock { () -> CheckedContinuation<ThreadGitActionOutcome, any Error>? in
            defer { pullContinuation = nil }
            return pullContinuation
        }
        cont?.resume(with: result)
    }

    private func unused() -> GoatCoreError { .coreBindingNotAttached(operation: "unused") }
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
