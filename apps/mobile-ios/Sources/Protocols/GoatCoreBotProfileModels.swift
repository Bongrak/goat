import Foundation

// RN: SettingsGoatBotRouteScreen.tsx:285-322, 369-408.
public struct SettingsBotProfile: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isMain: Bool
    public let archived: Bool
    public init(id: String, name: String, isMain: Bool, archived: Bool) {
        self.id = id; self.name = name; self.isMain = isMain; self.archived = archived
    }
}

public struct SettingsBotProfileSnapshot: Equatable, Sendable {
    public let environmentID: String
    public let connected: Bool
    public let writable: Bool
    public let bots: [SettingsBotProfile]
    public init(environmentID: String, connected: Bool, writable: Bool, bots: [SettingsBotProfile]) {
        self.environmentID = environmentID; self.connected = connected; self.writable = writable; self.bots = bots
    }
}
