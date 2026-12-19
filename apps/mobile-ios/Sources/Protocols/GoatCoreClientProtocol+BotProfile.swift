import Foundation

public extension GoatCoreClientProtocol {
    func loadBotProfileSettings(environmentID: String) async throws -> SettingsBotProfileSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadBotProfileSettings")
    }
    func renameBotProfile(environmentID: String, botID: String, name: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "renameBotProfile")
    }
}
