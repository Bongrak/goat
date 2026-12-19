import Foundation

/// Lazy post-cutover client proxy owned by `GoatAppBootstrap`.
/// Defers opening `conversations.sqlite` / `shell-store.sqlite` until the first operation
/// runs AFTER `CutoverGatedGoatCoreClient` confirms Keychain cutover completed.
/// Holds a `weak` reference to `GoatAppBootstrap` (falling back honestly to `UnconfiguredGoatCoreClient`).
final class DeferredLiveGoatCoreClient: GoatCoreClientProtocol, @unchecked Sendable {
    private weak var bootstrap: GoatAppBootstrap?

    init(bootstrap: GoatAppBootstrap) {
        self.bootstrap = bootstrap
    }

    private func resolve() -> any GoatCoreClientProtocol {
        bootstrap?.resolveLiveClientPostCutover() ?? UnconfiguredGoatCoreClient()
    }

    func loadWorkspaceSnapshot() async throws -> WorkspaceSnapshot {
        try await resolve().loadWorkspaceSnapshot()
    }

    func selectMachine(id: String) async throws -> WorkspaceSnapshot {
        try await resolve().selectMachine(id: id)
    }

    func reconnectMachine(id: String) async throws -> MachineSummary {
        try await resolve().reconnectMachine(id: id)
    }

    func removeMachine(id: String) async throws -> WorkspaceSnapshot {
        try await resolve().removeMachine(id: id)
    }

    func pairMachine(input: PairingMethodInput) async throws -> MachineSummary {
        try await resolve().pairMachine(input: input)
    }

    func launchBotPrompt(botID: String, prompt: String, modelID: String?) async throws -> ThreadSummary {
        try await resolve().launchBotPrompt(botID: botID, prompt: prompt, modelID: modelID)
    }

    func searchThreads(query: ThreadSearchQuery) async throws -> ThreadPageResult {
        try await resolve().searchThreads(query: query)
    }

    func setThreadPinned(threadID: String, isPinned: Bool) async throws -> ThreadSummary {
        try await resolve().setThreadPinned(threadID: threadID, isPinned: isPinned)
    }

    func setThreadArchived(threadID: String, isArchived: Bool) async throws -> ThreadSummary {
        try await resolve().setThreadArchived(threadID: threadID, isArchived: isArchived)
    }

    func resolveDecision(decisionID: String, action: InboxDecisionAction) async throws {
        try await resolve().resolveDecision(decisionID: decisionID, action: action)
    }

    func answerDecision(decisionID: String, answer: String) async throws {
        try await resolve().answerDecision(decisionID: decisionID, answer: answer)
    }

    func snoozeInboxItem(itemID: String, durationLabel: String) async throws {
        try await resolve().snoozeInboxItem(itemID: itemID, durationLabel: durationLabel)
    }

    func unsnoozeInboxItem(itemID: String) async throws {
        try await resolve().unsnoozeInboxItem(itemID: itemID)
    }

    func markInboxItemRead(itemID: String) async throws {
        try await resolve().markInboxItemRead(itemID: itemID)
    }

    func markAllInboxRead() async throws {
        try await resolve().markAllInboxRead()
    }

    func loadThreadDetail(threadID: String, machineID: String?) async throws -> ThreadDetailSnapshot {
        try await resolve().loadThreadDetail(threadID: threadID, machineID: machineID)
    }

    func sendMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem],
        configuration: ComposerConfiguration?
    ) async throws -> ThreadMessageItem {
        try await resolve().sendMessage(
            threadID: threadID,
            text: text,
            attachments: attachments,
            configuration: configuration
        )
    }

    func stopThreadRun(threadID: String) async throws -> ThreadDetailSnapshot {
        try await resolve().stopThreadRun(threadID: threadID)
    }

    func updateComposerConfiguration(
        threadID: String,
        configuration: ComposerConfiguration
    ) async throws -> ComposerConfiguration {
        try await resolve().updateComposerConfiguration(threadID: threadID, configuration: configuration)
    }

    func queueOutboxMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem]
    ) async throws -> OutboxMessageEntry {
        try await resolve().queueOutboxMessage(threadID: threadID, text: text, attachments: attachments)
    }

    func retryOutboxMessage(entryID: String) async throws -> ThreadMessageItem {
        try await resolve().retryOutboxMessage(entryID: entryID)
    }

    func cancelOutboxMessage(entryID: String) async throws {
        try await resolve().cancelOutboxMessage(entryID: entryID)
    }

    func loadLibrarySettings(identity: GoatAppIdentity) async throws -> LibrarySettingsSnapshot {
        try await resolve().loadLibrarySettings(identity: identity)
    }

    func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async throws -> NotificationPrivacyMode {
        try await resolve().updateNotificationPrivacy(mode)
    }

    func updateAppearancePreference(_ preference: AppearancePreference) async throws -> AppearancePreference {
        try await resolve().updateAppearancePreference(preference)
    }

    func clearVolatileCache() async throws -> StorageCacheBreakdown {
        try await resolve().clearVolatileCache()
    }

    func loadDiffSnapshot(threadID: String?, scope: DiffScope) async throws -> DiffSnapshot {
        try await resolve().loadDiffSnapshot(threadID: threadID, scope: scope)
    }

    func loadDiffFile(threadID: String?, scope: DiffScope, path: String) async throws -> DiffFileDetail {
        try await resolve().loadDiffFile(threadID: threadID, scope: scope, path: path)
    }

    func toggleDiffFileReviewed(threadID: String?, scope: DiffScope, path: String) async throws -> Bool {
        try await resolve().toggleDiffFileReviewed(threadID: threadID, scope: scope, path: path)
    }

    func loadDiffReviewComments(threadID: String?, path: String) async throws -> [PrReviewCommentItem] {
        try await resolve().loadDiffReviewComments(threadID: threadID, path: path)
    }

    func loadFilesSnapshot(threadID: String?, dirPath: String) async throws -> FilesSnapshot {
        try await resolve().loadFilesSnapshot(threadID: threadID, dirPath: dirPath)
    }

    func setDirectoryExpanded(threadID: String?, dirPath: String, expanded: Bool) async throws -> FilesSnapshot {
        try await resolve().setDirectoryExpanded(threadID: threadID, dirPath: dirPath, expanded: expanded)
    }

    func loadFilePreview(threadID: String?, path: String, startLine: Int, endLine: Int) async throws -> FilePreviewResult {
        try await resolve().loadFilePreview(threadID: threadID, path: path, startLine: startLine, endLine: endLine)
    }

    func searchFiles(threadID: String?, query: String, limit: Int) async throws -> [FileSearchMatchItem] {
        try await resolve().searchFiles(threadID: threadID, query: query, limit: limit)
    }

    func invalidateFilePath(threadID: String?, path: String) async throws -> FilesSnapshot {
        try await resolve().invalidateFilePath(threadID: threadID, path: path)
    }

    func loadTerminalSnapshot(threadID: String?) async throws -> TerminalSnapshot {
        try await resolve().loadTerminalSnapshot(threadID: threadID)
    }

    func selectTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        try await resolve().selectTerminalSession(sessionID: sessionID)
    }

    func createTerminalSession(threadID: String?, cwd: String?, title: String?) async throws -> TerminalSessionItem {
        try await resolve().createTerminalSession(threadID: threadID, cwd: cwd, title: title)
    }

    func sendTerminalInput(sessionID: String, input: String) async throws -> TerminalSessionItem {
        try await resolve().sendTerminalInput(sessionID: sessionID, input: input)
    }

    func clearTerminalScrollback(sessionID: String) async throws -> TerminalSessionItem {
        try await resolve().clearTerminalScrollback(sessionID: sessionID)
    }

    func reconnectTerminalSession(sessionID: String) async throws -> TerminalSessionItem {
        try await resolve().reconnectTerminalSession(sessionID: sessionID)
    }

    func closeTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        try await resolve().closeTerminalSession(sessionID: sessionID)
    }

    func loadPullRequests(filter: PrFilter) async throws -> PrSnapshot {
        try await resolve().loadPullRequests(filter: filter)
    }

    func loadPullRequestDetail(prID: String) async throws -> PrDetailItem {
        try await resolve().loadPullRequestDetail(prID: prID)
    }

    func setPullRequestWatched(prID: String, watched: Bool) async throws -> PrSummaryItem {
        try await resolve().setPullRequestWatched(prID: prID, watched: watched)
    }

    func performPullRequestAction(prID: String, action: PrActionKind) async throws -> PrDetailItem {
        try await resolve().performPullRequestAction(prID: prID, action: action)
    }
}
