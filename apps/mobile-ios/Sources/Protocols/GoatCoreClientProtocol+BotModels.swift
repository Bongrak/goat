import Foundation

public extension GoatCoreClientProtocol {
    func loadSettingsBotModels(environmentID: String) async throws -> SettingsBotModelsSnapshot {
        throw GoatCoreError.coreBindingNotAttached(operation: "loadSettingsBotModels")
    }
    func setSettingsBotModel(environmentID: String, botID: String, selection: SettingsBotModelChoice) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setSettingsBotModel")
    }
    func setSettingsBotFallbacks(environmentID: String, botID: String, fallbacks: [SettingsBotFallback]) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setSettingsBotFallbacks")
    }
    func setSettingsBotRouting(environmentID: String, update: SettingsBotRoutingUpdate) async throws {
        throw GoatCoreError.coreBindingNotAttached(operation: "setSettingsBotRouting")
    }
}
