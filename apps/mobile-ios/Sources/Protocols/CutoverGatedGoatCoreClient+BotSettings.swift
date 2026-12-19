import Foundation

// Settings > GOAT Bot, Channels and Connectors through the cutover gate (Settings lane).
extension CutoverGatedGoatCoreClient {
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

    public func performBotChannelOperation(_ operation: SettingsBotChannelOperation) async throws -> SettingsBotChannelOperationResult {
        try await ensureCutoverAllowed(operation: "managing bot channels")
        return try await underlying.performBotChannelOperation(operation)
    }
    public func performSettingsConnectorAction(_ action: SettingsConnectorAction) async throws -> URL? {
        try await ensureCutoverAllowed(operation: "managing connectors")
        return try await underlying.performSettingsConnectorAction(action)
    }
}
