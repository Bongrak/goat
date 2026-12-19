import Foundation

/// Settings > GOAT Bot, Channels and Connectors host calls (Settings lane). GoatCoreClientProtocol inherits it.
public protocol GoatCoreBotSettingsCalling: Sendable {
    func loadBotSettingsHome() async throws -> SettingsBotHomeSnapshot
    func changeBotSettingsHome(environmentID: String) async throws
    func loadBotSettingsChannels() async throws -> SettingsBotChannelsSnapshot
    func loadBotSettingsConnectors() async throws -> SettingsBotConnectorsSnapshot
    func setBotSettingsConnectorEnabled(id: String, enabled: Bool) async throws
    func loadBotAlertSettings() async throws -> [SettingsBotAlertComputer]
    func setBotAlertSettings(environmentID: String, choice: SettingsBotAlertChoice) async throws
    func performBotChannelOperation(_ operation: SettingsBotChannelOperation) async throws -> SettingsBotChannelOperationResult
    func performSettingsConnectorAction(_ action: SettingsConnectorAction) async throws -> URL?
}

public extension GoatCoreBotSettingsCalling {
    func loadBotAlertSettings() async throws -> [SettingsBotAlertComputer] {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadBotAlertSettings")
    }
    func setBotAlertSettings(environmentID: String, choice: SettingsBotAlertChoice) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setBotAlertSettings")
    }
    func loadBotSettingsHome() async throws -> SettingsBotHomeSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadBotSettingsHome")
    }
    func changeBotSettingsHome(environmentID: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "changeBotSettingsHome")
    }
    func loadBotSettingsChannels() async throws -> SettingsBotChannelsSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadBotSettingsChannels")
    }
    func loadBotSettingsConnectors() async throws -> SettingsBotConnectorsSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadBotSettingsConnectors")
    }
    func setBotSettingsConnectorEnabled(id: String, enabled: Bool) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setBotSettingsConnectorEnabled")
    }
    func performBotChannelOperation(_ operation: SettingsBotChannelOperation) async throws -> SettingsBotChannelOperationResult {
        throw GoatCoreError.coreBindingNotAttached(operation: "performBotChannelOperation")
    }
    func performSettingsConnectorAction(_ action: SettingsConnectorAction) async throws -> URL? {
        throw GoatCoreError.coreBindingNotAttached(operation: "performSettingsConnectorAction")
    }
}
