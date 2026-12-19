import Foundation

// RN: SettingsGoatBotRouteScreen.tsx:285-322, 369-408.
public struct SettingsBotProfile: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isMain: Bool
    public let archived: Bool
    public let sessionThreadID: String?
    public init(id: String, name: String, isMain: Bool, archived: Bool, sessionThreadID: String? = nil) {
        self.id = id; self.name = name; self.isMain = isMain; self.archived = archived
        self.sessionThreadID = sessionThreadID
    }
}

public struct SettingsBotProfileSnapshot: Equatable, Sendable {
    public let environmentID: String
    public let connected: Bool
    public let writable: Bool
    public let canManage: Bool
    public let bots: [SettingsBotProfile]
    public init(environmentID: String, connected: Bool, writable: Bool, canManage: Bool = false, bots: [SettingsBotProfile]) {
        self.environmentID = environmentID; self.connected = connected; self.writable = writable
        self.canManage = canManage; self.bots = bots
    }
}
