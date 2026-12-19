import Foundation

/// Client wrapper enforcing `BootstrapCutoverGate` before EVERY `GoatCoreClientProtocol` operation
/// so neither Pairing, Threads, Inbox, Bots, Thread Detail, nor Library can ever bypass incomplete
/// or failed Keychain cutover migration.
public final class CutoverGatedGoatCoreClient: GoatCoreClientProtocol, Sendable {
    private let underlying: any GoatCoreClientProtocol
    public let cutoverGate: BootstrapCutoverGate

    public init(underlying: any GoatCoreClientProtocol, cutoverGate: BootstrapCutoverGate) {
        self.underlying = underlying
        self.cutoverGate = cutoverGate
    }

    private func ensureCutoverAllowed(operation: String) async throws {
        let (bootstrapState, uiState) = await cutoverGate.awaitMigration(waitForUnlock: false)
        guard bootstrapState.allowsClientStartup else {
            switch uiState {
            case .waitingForDeviceUnlock:
                throw GoatCoreError.rpcFailure(
                    message: "Unlock your iPhone to complete Keychain cutover before \(operation)."
                )
            case .postponed(let report):
                throw GoatCoreError.rpcFailure(message: report.summaryText)
            case .failed(let message):
                throw GoatCoreError.rpcFailure(message: message)
            default:
                throw GoatCoreError.rpcFailure(
                    message: "Keychain cutover migration must complete before \(operation)."
                )
            }
        }
    }

    public func loadWorkspaceSnapshot() async throws -> WorkspaceSnapshot {
        try await ensureCutoverAllowed(operation: "loading workspace")
        return try await underlying.loadWorkspaceSnapshot()
    }

    public func selectMachine(id: String) async throws -> WorkspaceSnapshot {
        try await ensureCutoverAllowed(operation: "selecting machine")
        return try await underlying.selectMachine(id: id)
    }

    public func reconnectMachine(id: String) async throws -> MachineSummary {
        try await ensureCutoverAllowed(operation: "reconnecting machine")
        return try await underlying.reconnectMachine(id: id)
    }

    public func removeMachine(id: String) async throws -> WorkspaceSnapshot {
        try await ensureCutoverAllowed(operation: "removing machine")
        return try await underlying.removeMachine(id: id)
    }

    public func pairMachine(input: PairingMethodInput) async throws -> MachineSummary {
        try await ensureCutoverAllowed(operation: "pairing machine")
        return try await underlying.pairMachine(input: input)
    }

    public func launchBotPrompt(botID: String, prompt: String, modelID: String?) async throws -> ThreadSummary {
        try await ensureCutoverAllowed(operation: "launching bot prompt")
        return try await underlying.launchBotPrompt(botID: botID, prompt: prompt, modelID: modelID)
    }

    public func searchThreads(query: ThreadSearchQuery) async throws -> ThreadPageResult {
        try await ensureCutoverAllowed(operation: "searching threads")
        return try await underlying.searchThreads(query: query)
    }

    public func setThreadPinned(threadID: String, isPinned: Bool) async throws -> ThreadSummary {
        try await ensureCutoverAllowed(operation: "updating pin state")
        return try await underlying.setThreadPinned(threadID: threadID, isPinned: isPinned)
    }

    public func setThreadArchived(threadID: String, isArchived: Bool) async throws -> ThreadSummary {
        try await ensureCutoverAllowed(operation: "updating archive state")
        return try await underlying.setThreadArchived(threadID: threadID, isArchived: isArchived)
    }

    public func resolveDecision(decisionID: String, action: InboxDecisionAction) async throws {
        try await ensureCutoverAllowed(operation: "resolving decision")
        try await underlying.resolveDecision(decisionID: decisionID, action: action)
    }

    public func answerDecision(decisionID: String, answer: String) async throws {
        try await ensureCutoverAllowed(operation: "answering decision")
        try await underlying.answerDecision(decisionID: decisionID, answer: answer)
    }

    public func snoozeInboxItem(itemID: String, durationLabel: String) async throws {
        try await ensureCutoverAllowed(operation: "snoozing inbox item")
        try await underlying.snoozeInboxItem(itemID: itemID, durationLabel: durationLabel)
    }

    public func unsnoozeInboxItem(itemID: String) async throws {
        try await ensureCutoverAllowed(operation: "unsnoozing inbox item")
        try await underlying.unsnoozeInboxItem(itemID: itemID)
    }

    public func markInboxItemRead(itemID: String) async throws {
        try await ensureCutoverAllowed(operation: "marking inbox item read")
        try await underlying.markInboxItemRead(itemID: itemID)
    }

    public func markAllInboxRead() async throws {
        try await ensureCutoverAllowed(operation: "marking all inbox items read")
        try await underlying.markAllInboxRead()
    }

    public func loadThreadDetail(threadID: String, machineID: String?) async throws -> ThreadDetailSnapshot {
        try await ensureCutoverAllowed(operation: "loading thread detail")
        return try await underlying.loadThreadDetail(threadID: threadID, machineID: machineID)
    }

    public func sendMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem],
        configuration: ComposerConfiguration?
    ) async throws -> ThreadMessageItem {
        try await ensureCutoverAllowed(operation: "sending message")
        return try await underlying.sendMessage(
            threadID: threadID,
            text: text,
            attachments: attachments,
            configuration: configuration
        )
    }

    public func stopThreadRun(threadID: String) async throws -> ThreadDetailSnapshot {
        try await ensureCutoverAllowed(operation: "stopping run")
        return try await underlying.stopThreadRun(threadID: threadID)
    }

    public func updateComposerConfiguration(
        threadID: String,
        configuration: ComposerConfiguration
    ) async throws -> ComposerConfiguration {
        try await ensureCutoverAllowed(operation: "updating composer settings")
        return try await underlying.updateComposerConfiguration(threadID: threadID, configuration: configuration)
    }

    public func queueOutboxMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem]
    ) async throws -> OutboxMessageEntry {
        try await ensureCutoverAllowed(operation: "queueing message")
        return try await underlying.queueOutboxMessage(threadID: threadID, text: text, attachments: attachments)
    }

    public func retryOutboxMessage(entryID: String) async throws -> ThreadMessageItem {
        try await ensureCutoverAllowed(operation: "retrying queued message")
        return try await underlying.retryOutboxMessage(entryID: entryID)
    }

    public func cancelOutboxMessage(entryID: String) async throws {
        try await ensureCutoverAllowed(operation: "cancelling queued message")
        try await underlying.cancelOutboxMessage(entryID: entryID)
    }

    public func loadLibrarySettings(identity: GoatAppIdentity) async throws -> LibrarySettingsSnapshot {
        try await ensureCutoverAllowed(operation: "loading library settings")
        return try await underlying.loadLibrarySettings(identity: identity)
    }

    public func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async throws -> NotificationPrivacyMode {
        try await ensureCutoverAllowed(operation: "updating notification privacy")
        return try await underlying.updateNotificationPrivacy(mode)
    }

    public func updateAppearancePreference(_ preference: AppearancePreference) async throws -> AppearancePreference {
        try await ensureCutoverAllowed(operation: "updating appearance")
        return try await underlying.updateAppearancePreference(preference)
    }

    public func clearVolatileCache() async throws -> StorageCacheBreakdown {
        try await ensureCutoverAllowed(operation: "clearing volatile cache")
        return try await underlying.clearVolatileCache()
    }

    public func loadDiffSnapshot(threadID: String?, scope: DiffScope) async throws -> DiffSnapshot {
        try await ensureCutoverAllowed(operation: "loading diff snapshot")
        return try await underlying.loadDiffSnapshot(threadID: threadID, scope: scope)
    }

    public func loadDiffFile(threadID: String?, scope: DiffScope, path: String) async throws -> DiffFileDetail {
        try await ensureCutoverAllowed(operation: "loading file diff")
        return try await underlying.loadDiffFile(threadID: threadID, scope: scope, path: path)
    }

    public func toggleDiffFileReviewed(threadID: String?, scope: DiffScope, path: String) async throws -> Bool {
        try await ensureCutoverAllowed(operation: "updating diff review state")
        return try await underlying.toggleDiffFileReviewed(threadID: threadID, scope: scope, path: path)
    }

    public func loadDiffReviewComments(threadID: String?, path: String) async throws -> [PrReviewCommentItem] {
        try await ensureCutoverAllowed(operation: "loading diff review comments")
        return try await underlying.loadDiffReviewComments(threadID: threadID, path: path)
    }

    public func loadFilesSnapshot(threadID: String?, dirPath: String) async throws -> FilesSnapshot {
        try await ensureCutoverAllowed(operation: "browsing workspace files")
        return try await underlying.loadFilesSnapshot(threadID: threadID, dirPath: dirPath)
    }

    public func setDirectoryExpanded(threadID: String?, dirPath: String, expanded: Bool) async throws -> FilesSnapshot {
        try await ensureCutoverAllowed(operation: "expanding directory")
        return try await underlying.setDirectoryExpanded(threadID: threadID, dirPath: dirPath, expanded: expanded)
    }

    public func loadFilePreview(
        threadID: String?,
        path: String,
        startLine: Int,
        endLine: Int
    ) async throws -> FilePreviewResult {
        try await ensureCutoverAllowed(operation: "previewing file")
        return try await underlying.loadFilePreview(threadID: threadID, path: path, startLine: startLine, endLine: endLine)
    }

    public func searchFiles(threadID: String?, query: String, limit: Int) async throws -> [FileSearchMatchItem] {
        try await ensureCutoverAllowed(operation: "searching files")
        return try await underlying.searchFiles(threadID: threadID, query: query, limit: limit)
    }

    public func invalidateFilePath(threadID: String?, path: String) async throws -> FilesSnapshot {
        try await ensureCutoverAllowed(operation: "refreshing files")
        return try await underlying.invalidateFilePath(threadID: threadID, path: path)
    }

    public func loadTerminalSnapshot(threadID: String?) async throws -> TerminalSnapshot {
        try await ensureCutoverAllowed(operation: "loading terminal sessions")
        return try await underlying.loadTerminalSnapshot(threadID: threadID)
    }

    public func selectTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        try await ensureCutoverAllowed(operation: "selecting terminal session")
        return try await underlying.selectTerminalSession(sessionID: sessionID)
    }

    public func createTerminalSession(
        threadID: String?,
        cwd: String?,
        title: String?
    ) async throws -> TerminalSessionItem {
        try await ensureCutoverAllowed(operation: "creating terminal session")
        return try await underlying.createTerminalSession(threadID: threadID, cwd: cwd, title: title)
    }

    public func sendTerminalInput(sessionID: String, input: String) async throws -> TerminalSessionItem {
        try await ensureCutoverAllowed(operation: "sending terminal input")
        return try await underlying.sendTerminalInput(sessionID: sessionID, input: input)
    }

    public func clearTerminalScrollback(sessionID: String) async throws -> TerminalSessionItem {
        try await ensureCutoverAllowed(operation: "clearing terminal scrollback")
        return try await underlying.clearTerminalScrollback(sessionID: sessionID)
    }

    public func reconnectTerminalSession(sessionID: String) async throws -> TerminalSessionItem {
        try await ensureCutoverAllowed(operation: "reconnecting terminal session")
        return try await underlying.reconnectTerminalSession(sessionID: sessionID)
    }

    public func closeTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        try await ensureCutoverAllowed(operation: "closing terminal session")
        return try await underlying.closeTerminalSession(sessionID: sessionID)
    }

    public func loadPullRequests(filter: PrFilter) async throws -> PrSnapshot {
        try await ensureCutoverAllowed(operation: "loading pull requests")
        return try await underlying.loadPullRequests(filter: filter)
    }

    public func loadPullRequestDetail(prID: String) async throws -> PrDetailItem {
        try await ensureCutoverAllowed(operation: "loading pull request detail")
        return try await underlying.loadPullRequestDetail(prID: prID)
    }

    public func setPullRequestWatched(prID: String, watched: Bool) async throws -> PrSummaryItem {
        try await ensureCutoverAllowed(operation: "updating pull request watch state")
        return try await underlying.setPullRequestWatched(prID: prID, watched: watched)
    }

    public func performPullRequestAction(prID: String, action: PrActionKind) async throws -> PrDetailItem {
        try await ensureCutoverAllowed(operation: "performing pull request action")
        return try await underlying.performPullRequestAction(prID: prID, action: action)
    }
    // MARK: - BotSettings (Settings lane)
    public func loadBotProfileSettings(environmentID: String) async throws -> SettingsBotProfileSnapshot {
        try await ensureCutoverAllowed(operation: "loading bot profile")
        return try await underlying.loadBotProfileSettings(environmentID: environmentID)
    }
    public func renameBotProfile(environmentID: String, botID: String, name: String) async throws {
        try await ensureCutoverAllowed(operation: "renaming bot profile")
        try await underlying.renameBotProfile(environmentID: environmentID, botID: botID, name: name)
    }
    public func setBotProfileArchived(environmentID: String, botID: String, archived: Bool) async throws {
        try await ensureCutoverAllowed(operation: "changing bot archive status")
        try await underlying.setBotProfileArchived(environmentID: environmentID, botID: botID, archived: archived)
    }
    public func resetSettingsBotMemory(environmentID: String, botID: String) async throws {
        try await ensureCutoverAllowed(operation: "resetting bot memory")
        try await underlying.resetSettingsBotMemory(environmentID: environmentID, botID: botID)
    }
    public func resetSettingsBotSession(environmentID: String, threadID: String) async throws {
        try await ensureCutoverAllowed(operation: "resetting bot session")
        try await underlying.resetSettingsBotSession(environmentID: environmentID, threadID: threadID)
    }
    public func setSettingsBotMemoryIsolation(environmentID: String, botID: String, excluded: Bool) async throws {
        try await ensureCutoverAllowed(operation: "changing bot memory isolation")
        try await underlying.setSettingsBotMemoryIsolation(environmentID: environmentID, botID: botID, excluded: excluded)
    }
    public func uploadSettingsBotAvatar(environmentID: String, data: Data, mimeType: String) async throws -> String {
        try await ensureCutoverAllowed(operation: "uploading bot avatar")
        return try await underlying.uploadSettingsBotAvatar(environmentID: environmentID, data: data, mimeType: mimeType)
    }
    public func updateSettingsBotProfile(environmentID: String, botID: String, name: String, avatarImageURL: String) async throws {
        try await ensureCutoverAllowed(operation: "updating bot profile")
        try await underlying.updateSettingsBotProfile(environmentID: environmentID, botID: botID, name: name, avatarImageURL: avatarImageURL)
    }
    public func generateSettingsBotAvatar(environmentID: String, prompt: String, model: String?) async throws -> SettingsBotAvatarCandidate {
        try await ensureCutoverAllowed(operation: "generating bot avatar")
        return try await underlying.generateSettingsBotAvatar(environmentID: environmentID, prompt: prompt, model: model)
    }
    public func adoptSettingsBotAvatar(environmentID: String, mediaID: String) async throws -> String {
        try await ensureCutoverAllowed(operation: "adopting bot avatar")
        return try await underlying.adoptSettingsBotAvatar(environmentID: environmentID, mediaID: mediaID)
    }
    public func loadSettingsBotModels(environmentID: String) async throws -> SettingsBotModelsSnapshot {
        try await ensureCutoverAllowed(operation: "loading bot model settings")
        return try await underlying.loadSettingsBotModels(environmentID: environmentID)
    }
    public func setSettingsBotModel(environmentID: String, botID: String, selection: SettingsBotModelChoice) async throws {
        try await ensureCutoverAllowed(operation: "changing bot model")
        try await underlying.setSettingsBotModel(environmentID: environmentID, botID: botID, selection: selection)
    }
    public func setSettingsBotFallbacks(environmentID: String, botID: String, fallbacks: [SettingsBotFallback]) async throws {
        try await ensureCutoverAllowed(operation: "changing bot backup models")
        try await underlying.setSettingsBotFallbacks(environmentID: environmentID, botID: botID, fallbacks: fallbacks)
    }
    public func saveSettingsBotProfile(environmentID: String, botID: String, update: SettingsBotProfileUpdate) async throws {
        try await ensureCutoverAllowed(operation: "saving bot profile")
        try await underlying.saveSettingsBotProfile(environmentID: environmentID, botID: botID, update: update)
    }
    public func loadSettingsBotProactive(environmentID: String) async throws -> SettingsBotProactiveSnapshot {
        try await ensureCutoverAllowed(operation: "loading proactive bot settings")
        return try await underlying.loadSettingsBotProactive(environmentID: environmentID)
    }
    public func saveSettingsBotProactive(environmentID: String, settings: SettingsBotProactiveSettings) async throws {
        try await ensureCutoverAllowed(operation: "saving proactive bot settings")
        try await underlying.saveSettingsBotProactive(environmentID: environmentID, settings: settings)
    }
    public func runSettingsBotProactive(environmentID: String) async throws -> String {
        try await ensureCutoverAllowed(operation: "running proactive bot")
        return try await underlying.runSettingsBotProactive(environmentID: environmentID)
    }
    public func setSettingsBotProactiveDiscordToken(environmentID: String, token: String?) async throws {
        try await ensureCutoverAllowed(operation: "updating proactive Discord token")
        try await underlying.setSettingsBotProactiveDiscordToken(environmentID: environmentID, token: token)
    }
    public func unmuteSettingsBotProactiveSource(environmentID: String, kind: String, sourceID: String) async throws {
        try await ensureCutoverAllowed(operation: "unmuting proactive source")
        try await underlying.unmuteSettingsBotProactiveSource(environmentID: environmentID, kind: kind, sourceID: sourceID)
    }
    public func setSettingsBotRouting(environmentID: String, update: SettingsBotRoutingUpdate) async throws {
        try await ensureCutoverAllowed(operation: "changing bot routing")
        try await underlying.setSettingsBotRouting(environmentID: environmentID, update: update)
    }
    public func loadSettingsBotAvatar(environmentID: String, path: String) async throws -> Data {
        try await ensureCutoverAllowed(operation: "loading bot avatar")
        return try await underlying.loadSettingsBotAvatar(environmentID: environmentID, path: path)
    }
    public func loadBotAlertSettings() async throws -> [SettingsBotAlertComputer] {
        try await ensureCutoverAllowed(operation: "loading bot alert settings")
        return try await underlying.loadBotAlertSettings()
    }
    public func setBotAlertSettings(environmentID: String, choice: SettingsBotAlertChoice) async throws {
        try await ensureCutoverAllowed(operation: "updating bot alert settings")
        try await underlying.setBotAlertSettings(environmentID: environmentID, choice: choice)
    }
    public func loadBotSettingsHome() async throws -> SettingsBotHomeSnapshot {
        try await ensureCutoverAllowed(operation: "loading bot home settings")
        return try await underlying.loadBotSettingsHome()
    }
    public func changeBotSettingsHome(environmentID: String) async throws {
        try await ensureCutoverAllowed(operation: "changing bot home")
        try await underlying.changeBotSettingsHome(environmentID: environmentID)
    }
    public func loadBotSettingsChannels() async throws -> SettingsBotChannelsSnapshot {
        try await ensureCutoverAllowed(operation: "loading bot channels")
        return try await underlying.loadBotSettingsChannels()
    }
    public func loadBotSettingsConnectors() async throws -> SettingsBotConnectorsSnapshot {
        try await ensureCutoverAllowed(operation: "loading bot connectors")
        return try await underlying.loadBotSettingsConnectors()
    }
    public func setBotSettingsConnectorEnabled(id: String, enabled: Bool) async throws {
        try await ensureCutoverAllowed(operation: "updating bot connector")
        try await underlying.setBotSettingsConnectorEnabled(id: id, enabled: enabled)
    }

}
