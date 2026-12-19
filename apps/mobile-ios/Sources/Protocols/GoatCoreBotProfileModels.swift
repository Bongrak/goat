import Foundation

public struct SettingsBotAvatarCandidate: Equatable, Sendable {
    public let mediaID: String
    public let previewURL: String
    public init(mediaID: String, previewURL: String) { self.mediaID = mediaID; self.previewURL = previewURL }
}

// RN: SettingsGoatBotRouteScreen.tsx:285-322, 369-408.
public struct SettingsBotProfile: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isMain: Bool
    public let archived: Bool
    public let sessionThreadID: String?
    public let excludeSharedMemory: Bool
    public let avatarImageURL: String?
    public init(id: String, name: String, isMain: Bool, archived: Bool, sessionThreadID: String? = nil,
                excludeSharedMemory: Bool = false, avatarImageURL: String? = nil) {
        self.id = id; self.name = name; self.isMain = isMain; self.archived = archived
        self.sessionThreadID = sessionThreadID; self.excludeSharedMemory = excludeSharedMemory; self.avatarImageURL = avatarImageURL
    }
}

public struct SettingsBotProfileSnapshot: Equatable, Sendable {
    public let environmentID: String
    public let connected: Bool
    public let writable: Bool
    public let canManage: Bool
    public let supportsMemoryIsolation: Bool
    public let supportsAvatarUpload: Bool
    public let imageModels: [String]
    public let bots: [SettingsBotProfile]
    public init(environmentID: String, connected: Bool, writable: Bool, canManage: Bool = false,
                supportsMemoryIsolation: Bool = false, supportsAvatarUpload: Bool = false,
                imageModels: [String] = [], bots: [SettingsBotProfile]) {
        self.environmentID = environmentID; self.connected = connected; self.writable = writable
        self.canManage = canManage; self.supportsMemoryIsolation = supportsMemoryIsolation
        self.supportsAvatarUpload = supportsAvatarUpload; self.imageModels = imageModels; self.bots = bots
    }
}
