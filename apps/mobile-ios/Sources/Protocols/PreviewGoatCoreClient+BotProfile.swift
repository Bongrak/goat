import Foundation

extension PreviewGoatCoreClient {
    public func loadBotProfileSettings(environmentID: String) async throws -> SettingsBotProfileSnapshot {
        try checkForcedError()
        return lock.withLock {
            .init(environmentID: environmentID, connected: true, writable: true, canManage: true,
                  supportsMemoryIsolation: true, supportsAvatarUpload: true, bots: previewBotProfiles)
        }
    }
    public func renameBotProfile(environmentID: String, botID: String, name: String) async throws {
        try checkForcedError()
        try lock.withLock {
            guard let index = previewBotProfiles.firstIndex(where: { $0.id == botID }) else {
                throw GoatCoreError.coreBindingNotAttached(operation: "preview bot not found")
            }
            let bot = previewBotProfiles[index]
            previewBotProfiles[index] = .init(id: bot.id, name: name, isMain: bot.isMain, archived: bot.archived, sessionThreadID: bot.sessionThreadID, excludeSharedMemory: bot.excludeSharedMemory, avatarImageURL: bot.avatarImageURL)
        }
    }
    public func setBotProfileArchived(environmentID: String, botID: String, archived: Bool) async throws {
        try checkForcedError()
        try lock.withLock {
            guard let index = previewBotProfiles.firstIndex(where: { $0.id == botID && !$0.isMain }) else {
                throw GoatCoreError.coreBindingNotAttached(operation: "preview member bot not found")
            }
            let bot = previewBotProfiles[index]
            previewBotProfiles[index] = .init(id: bot.id, name: bot.name, isMain: false, archived: archived, sessionThreadID: bot.sessionThreadID, excludeSharedMemory: bot.excludeSharedMemory, avatarImageURL: bot.avatarImageURL)
        }
    }
    public func setSettingsBotMemoryIsolation(environmentID: String, botID: String, excluded: Bool) async throws {
        try checkForcedError()
        try lock.withLock {
            guard let index = previewBotProfiles.firstIndex(where: { $0.id == botID && !$0.archived }) else {
                throw GoatCoreError.coreBindingNotAttached(operation: "preview bot not found")
            }
            let bot = previewBotProfiles[index]
            previewBotProfiles[index] = .init(id: bot.id, name: bot.name, isMain: bot.isMain,
                archived: bot.archived, sessionThreadID: bot.sessionThreadID, excludeSharedMemory: excluded, avatarImageURL: bot.avatarImageURL)
        }
    }
    public func uploadSettingsBotAvatar(environmentID: String, data: Data, mimeType: String) async throws -> String {
        try checkForcedError()
        return lock.withLock { previewBotAvatarData = data; return "/preview/avatar" }
    }
    public func updateSettingsBotProfile(environmentID: String, botID: String, name: String, avatarImageURL: String) async throws {
        try checkForcedError()
        try lock.withLock {
            guard let index = previewBotProfiles.firstIndex(where: { $0.id == botID }) else {
                throw GoatCoreError.coreBindingNotAttached(operation: "preview bot not found")
            }
            let bot = previewBotProfiles[index]
            previewBotProfiles[index] = .init(id: bot.id, name: name, isMain: bot.isMain, archived: bot.archived,
                sessionThreadID: bot.sessionThreadID, excludeSharedMemory: bot.excludeSharedMemory, avatarImageURL: avatarImageURL)
        }
    }
}
