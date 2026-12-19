import Foundation

extension PreviewGoatCoreClient {
    public func loadBotSettingsHome() async throws -> SettingsBotHomeSnapshot {
        try checkForcedError()
        return .init(supported: true, homeID: "studio", targets: [
            .init(id: "studio", label: "Studio", connected: true, supportsHome: true, supportsBot: true, writable: true),
        ])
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
