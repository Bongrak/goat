import Foundation

public extension GoatCoreClientProtocol {
    func loadSettingsBotProactive(environmentID: String) async throws -> SettingsBotProactiveSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadSettingsBotProactive")
    }
    func saveSettingsBotProactive(environmentID: String, settings: SettingsBotProactiveSettings) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "saveSettingsBotProactive")
    }
    func runSettingsBotProactive(environmentID: String) async throws -> String {
        throw GoatCoreError.coreBindingNotAttached(operation: "runSettingsBotProactive")
    }
    func setSettingsBotProactiveDiscordToken(environmentID: String, token: String?) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setSettingsBotProactiveDiscordToken")
    }
    func unmuteSettingsBotProactiveSource(environmentID: String, kind: String, sourceID: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "unmuteSettingsBotProactiveSource")
    }
}
