import Foundation

extension PreviewGoatCoreClient {
    public func loadBotAlertSettings() async throws -> [SettingsBotAlertComputer] {
        try checkForcedError()
        return lock.withLock { botAlertComputers }
    }
    public func setBotAlertSettings(environmentID: String, choice: SettingsBotAlertChoice) async throws {
        try checkForcedError()
        try lock.withLock {
            guard let index = botAlertComputers.firstIndex(where: { $0.id == environmentID }),
                  botAlertComputers[index].connected, botAlertComputers[index].supportsAttention,
                  botAlertComputers[index].writable else {
                throw GoatCoreError.environmentOffline(environmentID: environmentID)
            }
            botAlertComputers[index].alerts = choice
        }
    }
    public func loadBotSettingsHome() async throws -> SettingsBotHomeSnapshot {
        try checkForcedError()
        return .init(supported: true, homeID: "studio", targets: [
            .init(id: "studio", label: "Studio", connected: true, supportsHome: true, supportsBot: true, writable: true),
        ], resolutionKnown: true, proactiveEnvironmentID: "studio")
    }
    public func loadBotSettingsChannels() async throws -> SettingsBotChannelsSnapshot {
        try checkForcedError()
        return .available(computer: "Studio", connections: [
            .init(id: "slack", platform: .slack, name: "Slack", status: "connected"),
        ])
    }
    public func loadBotSettingsConnectors() async throws -> SettingsBotConnectorsSnapshot {
        try checkForcedError()
        return .available(connectors: [])
    }
}
