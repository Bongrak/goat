import Foundation

/// Strictly typed async protocol seam decoupling SwiftUI views/ViewModels from `M1-INT` UniFFI bindings
/// (`WorkspaceStoreHandle`, `ConnectionSupervisorHandle`, `ThreadSessionHandle`, `ComposerOutboxHandle`)
/// and `M2-A` `GoatMobileKit`.
public protocol GoatCoreClientProtocol: Sendable {
    // Workspace & Connections
    func loadWorkspaceSnapshot() async throws -> WorkspaceSnapshot
    func selectMachine(id: String) async throws -> WorkspaceSnapshot
    func reconnectMachine(id: String) async throws -> MachineSummary
    func removeMachine(id: String) async throws -> WorkspaceSnapshot
    func pairMachine(input: PairingMethodInput) async throws -> MachineSummary

    // Bots
    func launchBotPrompt(botID: String, prompt: String, modelID: String?) async throws -> ThreadSummary

    // Threads (FTS search, filters, pin/archive/unarchive, keyset pagination)
    func searchThreads(query: ThreadSearchQuery) async throws -> ThreadPageResult
    func setThreadPinned(threadID: String, isPinned: Bool) async throws -> ThreadSummary
    func setThreadArchived(threadID: String, isArchived: Bool) async throws -> ThreadSummary

    // Priority Inbox
    func resolveDecision(decisionID: String, action: InboxDecisionAction) async throws
    func answerDecision(decisionID: String, answer: String) async throws
    func snoozeInboxItem(itemID: String, durationLabel: String) async throws
    func unsnoozeInboxItem(itemID: String) async throws
    func markInboxItemRead(itemID: String) async throws
    func markAllInboxRead() async throws

    // Thread Detail & Composer
    func loadThreadDetail(threadID: String, machineID: String?) async throws -> ThreadDetailSnapshot
    func sendMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem],
        configuration: ComposerConfiguration?
    ) async throws -> ThreadMessageItem
    func stopThreadRun(threadID: String) async throws -> ThreadDetailSnapshot
    func updateComposerConfiguration(threadID: String, configuration: ComposerConfiguration) async throws -> ComposerConfiguration
    func queueOutboxMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem]
    ) async throws -> OutboxMessageEntry
    func retryOutboxMessage(entryID: String) async throws -> ThreadMessageItem
    func cancelOutboxMessage(entryID: String) async throws

    // Library & Settings
    func loadLibrarySettings(identity: GoatAppIdentity) async throws -> LibrarySettingsSnapshot
    func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async throws -> NotificationPrivacyMode
    func updateAppearancePreference(_ preference: AppearancePreference) async throws -> AppearancePreference
    func clearVolatileCache() async throws -> StorageCacheBreakdown

    // M4-A Developer Surfaces (Diff Viewer, Files Browser, Terminal, Pull Requests)
    func loadDiffSnapshot(threadID: String?, scope: DiffScope) async throws -> DiffSnapshot
    func loadDiffFile(threadID: String?, scope: DiffScope, path: String) async throws -> DiffFileDetail
    func toggleDiffFileReviewed(threadID: String?, scope: DiffScope, path: String) async throws -> Bool
    func loadDiffReviewComments(threadID: String?, path: String) async throws -> [PrReviewCommentItem]

    func loadFilesSnapshot(threadID: String?, dirPath: String) async throws -> FilesSnapshot
    func setDirectoryExpanded(threadID: String?, dirPath: String, expanded: Bool) async throws -> FilesSnapshot
    func loadFilePreview(threadID: String?, path: String, startLine: Int, endLine: Int) async throws -> FilePreviewResult
    func searchFiles(threadID: String?, query: String, limit: Int) async throws -> [FileSearchMatchItem]
    func invalidateFilePath(threadID: String?, path: String) async throws -> FilesSnapshot

    func loadTerminalSnapshot(threadID: String?) async throws -> TerminalSnapshot
    func selectTerminalSession(sessionID: String) async throws -> TerminalSnapshot
    func createTerminalSession(threadID: String?, cwd: String?, title: String?) async throws -> TerminalSessionItem
    func sendTerminalInput(sessionID: String, input: String) async throws -> TerminalSessionItem
    func clearTerminalScrollback(sessionID: String) async throws -> TerminalSessionItem
    func reconnectTerminalSession(sessionID: String) async throws -> TerminalSessionItem
    func closeTerminalSession(sessionID: String) async throws -> TerminalSnapshot

    func loadPullRequests(filter: PrFilter) async throws -> PrSnapshot
    func loadPullRequestDetail(prID: String) async throws -> PrDetailItem
    func setPullRequestWatched(prID: String, watched: Bool) async throws -> PrSummaryItem
    func performPullRequestAction(prID: String, action: PrActionKind) async throws -> PrDetailItem

    // BotSettings (Settings lane)
    func loadBotSettingsHome() async throws -> SettingsBotHomeSnapshot
    func changeBotSettingsHome(environmentID: String) async throws
    func loadBotSettingsChannels() async throws -> SettingsBotChannelsSnapshot
    func loadBotSettingsConnectors() async throws -> SettingsBotConnectorsSnapshot
    func setBotSettingsConnectorEnabled(id: String, enabled: Bool) async throws
    func loadBotAlertSettings() async throws -> [SettingsBotAlertComputer]
    func setBotAlertSettings(environmentID: String, choice: SettingsBotAlertChoice) async throws
    func loadBotProfileSettings(environmentID: String) async throws -> SettingsBotProfileSnapshot
    func renameBotProfile(environmentID: String, botID: String, name: String) async throws
    func setBotProfileArchived(environmentID: String, botID: String, archived: Bool) async throws
    func resetSettingsBotMemory(environmentID: String, botID: String) async throws
    func resetSettingsBotSession(environmentID: String, threadID: String) async throws
    func setSettingsBotMemoryIsolation(environmentID: String, botID: String, excluded: Bool) async throws
    func uploadSettingsBotAvatar(environmentID: String, data: Data, mimeType: String) async throws -> String
    func updateSettingsBotProfile(environmentID: String, botID: String, name: String, avatarImageURL: String) async throws
    func generateSettingsBotAvatar(environmentID: String, prompt: String, model: String?) async throws -> SettingsBotAvatarCandidate
    func adoptSettingsBotAvatar(environmentID: String, mediaID: String) async throws -> String
    func loadSettingsBotModels(environmentID: String) async throws -> SettingsBotModelsSnapshot
    func setSettingsBotModel(environmentID: String, botID: String, selection: SettingsBotModelChoice) async throws
    func setSettingsBotFallbacks(environmentID: String, botID: String, fallbacks: [SettingsBotFallback]) async throws
    func saveSettingsBotProfile(environmentID: String, botID: String, update: SettingsBotProfileUpdate) async throws
    func loadSettingsBotProactive(environmentID: String) async throws -> SettingsBotProactiveSnapshot
    func saveSettingsBotProactive(environmentID: String, settings: SettingsBotProactiveSettings) async throws
    func runSettingsBotProactive(environmentID: String) async throws -> String
    func setSettingsBotProactiveDiscordToken(environmentID: String, token: String?) async throws
    func unmuteSettingsBotProactiveSource(environmentID: String, kind: String, sourceID: String) async throws
    func setSettingsBotRouting(environmentID: String, update: SettingsBotRoutingUpdate) async throws
    func loadSettingsBotAvatar(environmentID: String, path: String) async throws -> Data
}

public extension GoatCoreClientProtocol {
    /// Convenience overload matching M2-B signature for plain-text sends.
    func sendMessage(threadID: String, text: String) async throws -> ThreadMessageItem {
        try await sendMessage(threadID: threadID, text: text, attachments: [], configuration: nil)
    }

    /// Convenience overload matching M2-B signature when machine scope is implicit.
    func loadThreadDetail(threadID: String) async throws -> ThreadDetailSnapshot {
        try await loadThreadDetail(threadID: threadID, machineID: nil)
    }
}

/// Honest production default used before `M1-INT` UniFFI + `M2-A` `GoatMobileKit` are linked into the app target.
/// Never fakes success: every operation throws `GoatCoreError.coreBindingNotAttached`.
public struct UnconfiguredGoatCoreClient: GoatCoreClientProtocol {
    public init() {}

    public func loadWorkspaceSnapshot() async throws -> WorkspaceSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadWorkspaceSnapshot")
    }

    public func selectMachine(id: String) async throws -> WorkspaceSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "selectMachine(\(id))")
    }

    public func reconnectMachine(id: String) async throws -> MachineSummary {
        throw GoatCoreError.coreBindingNotAttached(operation: "reconnectMachine(\(id))")
    }

    public func removeMachine(id: String) async throws -> WorkspaceSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "removeMachine(\(id))")
    }

    public func pairMachine(input: PairingMethodInput) async throws -> MachineSummary {
        throw GoatCoreError.coreBindingNotAttached(operation: "pairMachine")
    }

    public func launchBotPrompt(botID: String, prompt: String, modelID: String?) async throws -> ThreadSummary {
        throw GoatCoreError.coreBindingNotAttached(operation: "launchBotPrompt(\(botID))")
    }

    public func searchThreads(query: ThreadSearchQuery) async throws -> ThreadPageResult {
        throw GoatCoreError.coreBindingNotAttached(operation: "searchThreads")
    }

    public func setThreadPinned(threadID: String, isPinned: Bool) async throws -> ThreadSummary {
        throw GoatCoreError.coreBindingNotAttached(operation: "setThreadPinned(\(threadID))")
    }

    public func setThreadArchived(threadID: String, isArchived: Bool) async throws -> ThreadSummary {
        throw GoatCoreError.coreBindingNotAttached(operation: "setThreadArchived(\(threadID))")
    }

    public func resolveDecision(decisionID: String, action: InboxDecisionAction) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "resolveDecision(\(decisionID), \(action.rawValue))")
    }

    public func answerDecision(decisionID: String, answer: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "answerDecision(\(decisionID))")
    }

    public func snoozeInboxItem(itemID: String, durationLabel: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "snoozeInboxItem(\(itemID))")
    }

    public func unsnoozeInboxItem(itemID: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "unsnoozeInboxItem(\(itemID))")
    }

    public func markInboxItemRead(itemID: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "markInboxItemRead(\(itemID))")
    }

    public func markAllInboxRead() async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "markAllInboxRead")
    }

    public func loadThreadDetail(threadID: String, machineID: String?) async throws -> ThreadDetailSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadThreadDetail(\(threadID))")
    }

    public func sendMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem],
        configuration: ComposerConfiguration?
    ) async throws -> ThreadMessageItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "sendMessage(\(threadID))")
    }

    public func stopThreadRun(threadID: String) async throws -> ThreadDetailSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "stopThreadRun(\(threadID))")
    }

    public func updateComposerConfiguration(
        threadID: String,
        configuration: ComposerConfiguration
    ) async throws -> ComposerConfiguration {
        throw GoatCoreError.coreBindingNotAttached(operation: "updateComposerConfiguration(\(threadID))")
    }

    public func queueOutboxMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem]
    ) async throws -> OutboxMessageEntry {
        throw GoatCoreError.coreBindingNotAttached(operation: "queueOutboxMessage(\(threadID))")
    }

    public func retryOutboxMessage(entryID: String) async throws -> ThreadMessageItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "retryOutboxMessage(\(entryID))")
    }

    public func cancelOutboxMessage(entryID: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "cancelOutboxMessage(\(entryID))")
    }

    public func loadLibrarySettings(identity: GoatAppIdentity) async throws -> LibrarySettingsSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadLibrarySettings")
    }

    public func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async throws -> NotificationPrivacyMode {
        throw GoatCoreError.coreBindingNotAttached(operation: "updateNotificationPrivacy")
    }

    public func updateAppearancePreference(_ preference: AppearancePreference) async throws -> AppearancePreference {
        throw GoatCoreError.coreBindingNotAttached(operation: "updateAppearancePreference")
    }

    public func clearVolatileCache() async throws -> StorageCacheBreakdown {
        throw GoatCoreError.coreBindingNotAttached(operation: "clearVolatileCache")
    }

    public func loadDiffSnapshot(threadID: String?, scope: DiffScope) async throws -> DiffSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadDiffSnapshot(\(scope.rawValue))")
    }

    public func loadDiffFile(threadID: String?, scope: DiffScope, path: String) async throws -> DiffFileDetail {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadDiffFile(\(path))")
    }

    public func toggleDiffFileReviewed(threadID: String?, scope: DiffScope, path: String) async throws -> Bool {
        throw GoatCoreError.coreBindingNotAttached(operation: "toggleDiffFileReviewed(\(path))")
    }

    public func loadDiffReviewComments(threadID: String?, path: String) async throws -> [PrReviewCommentItem] {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadDiffReviewComments(\(path))")
    }

    public func loadFilesSnapshot(threadID: String?, dirPath: String) async throws -> FilesSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadFilesSnapshot(\(dirPath))")
    }

    public func setDirectoryExpanded(threadID: String?, dirPath: String, expanded: Bool) async throws -> FilesSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "setDirectoryExpanded(\(dirPath))")
    }

    public func loadFilePreview(
        threadID: String?,
        path: String,
        startLine: Int,
        endLine: Int
    ) async throws -> FilePreviewResult {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadFilePreview(\(path))")
    }

    public func searchFiles(threadID: String?, query: String, limit: Int) async throws -> [FileSearchMatchItem] {
        throw GoatCoreError.coreBindingNotAttached(operation: "searchFiles(\(query))")
    }

    public func invalidateFilePath(threadID: String?, path: String) async throws -> FilesSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "invalidateFilePath(\(path))")
    }

    public func loadTerminalSnapshot(threadID: String?) async throws -> TerminalSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadTerminalSnapshot")
    }

    public func selectTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "selectTerminalSession(\(sessionID))")
    }

    public func createTerminalSession(
        threadID: String?,
        cwd: String?,
        title: String?
    ) async throws -> TerminalSessionItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "createTerminalSession")
    }

    public func sendTerminalInput(sessionID: String, input: String) async throws -> TerminalSessionItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "sendTerminalInput(\(sessionID))")
    }

    public func clearTerminalScrollback(sessionID: String) async throws -> TerminalSessionItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "clearTerminalScrollback(\(sessionID))")
    }

    public func reconnectTerminalSession(sessionID: String) async throws -> TerminalSessionItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "reconnectTerminalSession(\(sessionID))")
    }

    public func closeTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "closeTerminalSession(\(sessionID))")
    }

    public func loadPullRequests(filter: PrFilter) async throws -> PrSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadPullRequests")
    }

    public func loadPullRequestDetail(prID: String) async throws -> PrDetailItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadPullRequestDetail(\(prID))")
    }

    public func setPullRequestWatched(prID: String, watched: Bool) async throws -> PrSummaryItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "setPullRequestWatched(\(prID))")
    }

    public func performPullRequestAction(prID: String, action: PrActionKind) async throws -> PrDetailItem {
        throw GoatCoreError.coreBindingNotAttached(operation: "performPullRequestAction(\(prID))")
    }
}
