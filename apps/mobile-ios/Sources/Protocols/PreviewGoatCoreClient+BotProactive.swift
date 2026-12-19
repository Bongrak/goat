import Foundation

extension SettingsBotProactiveSnapshot {
    static func preview(environmentID: String, connected: Bool = true) -> Self {
        .init(environmentID: environmentID, computer: "Studio", connected: connected, canWrite: true, canOperate: true,
              discordTokenConfigured: false, settings: .init(enabled: true, proactivityLevel: "balanced",
              morningBriefingEnabled: true, morningBriefingTime: "08:30", morningBriefingWeekdays: [1, 2, 3, 4, 5],
              timezone: nil, contextualNudgesEnabled: true, paused: false, pausedUntilMS: nil,
              sources: .init(threadsEnabled: true, githubEnabled: true, slackEnabled: false, slackChannelIDs: [],
                             discordEnabled: false, discordChannelIDs: []),
              mutedRepos: [], mutedChannels: [], mutedProjects: [], dailyTokenBudget: 10000, nudgeCooldownMinutes: 60), audit: [])
    }
}

extension PreviewGoatCoreClient {
    public func loadSettingsBotProactive(environmentID: String) async throws -> SettingsBotProactiveSnapshot {
        try checkForcedError()
        return lock.withLock {
            let sample = SettingsBotProactiveSnapshot.preview(environmentID: environmentID)
            return .init(environmentID: environmentID, computer: sample.computer, connected: sample.connected,
                         canWrite: sample.canWrite, canOperate: sample.canOperate, discordTokenConfigured: previewProactiveDiscordConfigured,
                         settings: previewProactiveSettings ?? sample.settings, audit: [])
        }
    }
    public func saveSettingsBotProactive(environmentID: String, settings: SettingsBotProactiveSettings) async throws {
        try checkForcedError()
        lock.withLock { previewProactiveSettings = settings }
    }
    public func setSettingsBotProactiveDiscordToken(environmentID: String, token: String?) async throws {
        try checkForcedError()
        lock.withLock { previewProactiveDiscordConfigured = token != nil }
    }
}
