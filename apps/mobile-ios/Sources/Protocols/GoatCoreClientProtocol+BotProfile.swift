import Foundation

public extension GoatCoreClientProtocol {
    func loadBotProfileSettings(environmentID: String) async throws -> SettingsBotProfileSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadBotProfileSettings")
    }
    func renameBotProfile(environmentID: String, botID: String, name: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "renameBotProfile")
    }
    func setBotProfileArchived(environmentID: String, botID: String, archived: Bool) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setBotProfileArchived")
    }
    func resetSettingsBotMemory(environmentID: String, botID: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "resetSettingsBotMemory")
    }
    func resetSettingsBotSession(environmentID: String, threadID: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "resetSettingsBotSession")
    }
    func setSettingsBotMemoryIsolation(environmentID: String, botID: String, excluded: Bool) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setSettingsBotMemoryIsolation")
    }
    func uploadSettingsBotAvatar(environmentID: String, data: Data, mimeType: String) async throws -> String {
        throw GoatCoreError.coreBindingNotAttached(operation: "uploadSettingsBotAvatar")
    }
    func updateSettingsBotProfile(environmentID: String, botID: String, name: String, avatarImageURL: String) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "updateSettingsBotProfile")
    }
    func generateSettingsBotAvatar(environmentID: String, prompt: String, model: String?) async throws -> SettingsBotAvatarCandidate {
        throw GoatCoreError.coreBindingNotAttached(operation: "generateSettingsBotAvatar")
    }
    func adoptSettingsBotAvatar(environmentID: String, mediaID: String) async throws -> String {
        throw GoatCoreError.coreBindingNotAttached(operation: "adoptSettingsBotAvatar")
    }
    func saveSettingsBotProfile(environmentID: String, botID: String, update: SettingsBotProfileUpdate) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "saveSettingsBotProfile")
    }
    func loadSettingsBotAvatar(environmentID: String, path: String) async throws -> Data {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadSettingsBotAvatar")
    }
}
