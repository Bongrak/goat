import Foundation

public extension GoatCoreClientProtocol {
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
}
