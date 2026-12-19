import Foundation

extension PreviewGoatCoreClient {
    public func loadBotProfileSettings(environmentID: String) async throws -> SettingsBotProfileSnapshot {
        try checkForcedError()
        return lock.withLock {
            .init(environmentID: environmentID, connected: true, writable: true,
                  bots: [.init(id: "main", name: previewBotName, isMain: true, archived: false)])
        }
    }
    public func renameBotProfile(environmentID: String, botID: String, name: String) async throws {
        try checkForcedError()
        lock.withLock { previewBotName = name }
    }
}
