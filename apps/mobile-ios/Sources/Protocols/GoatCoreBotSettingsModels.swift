import Foundation

// RN: SettingsGoatBotRouteScreen.tsx:76-179; useMobileGoatBotHomeSettings.ts:25-137.
public struct SettingsBotHomeTarget: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let connected: Bool
    public let supportsHome: Bool
    public let supportsBot: Bool
    public let writable: Bool
    public init(id: String, label: String, connected: Bool, supportsHome: Bool, supportsBot: Bool, writable: Bool) {
        self.id = id; self.label = label; self.connected = connected
        self.supportsHome = supportsHome; self.supportsBot = supportsBot; self.writable = writable
    }
}

public struct SettingsBotHomeSnapshot: Equatable, Sendable {
    public let supported: Bool
    public let homeID: String?
    public let targets: [SettingsBotHomeTarget]
    public let resolutionKnown: Bool
    public init(supported: Bool, homeID: String?, targets: [SettingsBotHomeTarget], resolutionKnown: Bool) {
        self.supported = supported; self.homeID = homeID; self.targets = targets; self.resolutionKnown = resolutionKnown
    }
}

// RN: mobileBotChannels.ts:16-36 and useMobileBotChannels.ts:121-179.
public enum SettingsBotChannelPlatform: String, CaseIterable, Sendable {
    case slack, discord, telegram
    public var label: String { rawValue.capitalized }
}

public struct SettingsBotChannelLinkedUser: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayName: String?
    public let goatAccountID: String
    public init(id: String, displayName: String?, goatAccountID: String) {
        self.id = id; self.displayName = displayName; self.goatAccountID = goatAccountID
    }
}

public struct SettingsBotChannelConnection: Identifiable, Equatable, Sendable {
    public let id: String
    public let platform: SettingsBotChannelPlatform
    public let name: String
    public let status: String
    public let linkedUsers: [SettingsBotChannelLinkedUser]
    public init(id: String, platform: SettingsBotChannelPlatform, name: String, status: String, linkedUsers: [SettingsBotChannelLinkedUser] = []) {
        self.id = id; self.platform = platform; self.name = name; self.status = status; self.linkedUsers = linkedUsers
    }
}

public struct SettingsSlackToolOptIns: Equatable, Sendable {
    public var members: Bool
    public var history: Bool
    public var search: Bool
    public var historyChannelIDs: [String]
    public init(members: Bool, history: Bool, search: Bool, historyChannelIDs: [String]) {
        self.members = members; self.history = history; self.search = search; self.historyChannelIDs = historyChannelIDs
    }
}

public struct SettingsLegacySlackConfiguration: Equatable, Sendable {
    public let connectionID: String
    public let hasAppToken: Bool
    public let hasBotToken: Bool
    public let status: String
    public let teamID: String?
    public let botUserID: String?
    public let access: String
    public let linkedUsers: [SettingsBotChannelLinkedUser]
    public let toolOptIns: SettingsSlackToolOptIns
    public init(connectionID: String, hasAppToken: Bool, hasBotToken: Bool, status: String, teamID: String?, botUserID: String?, access: String, linkedUsers: [SettingsBotChannelLinkedUser], toolOptIns: SettingsSlackToolOptIns) {
        self.connectionID = connectionID; self.hasAppToken = hasAppToken; self.hasBotToken = hasBotToken
        self.status = status; self.teamID = teamID; self.botUserID = botUserID; self.access = access
        self.linkedUsers = linkedUsers; self.toolOptIns = toolOptIns
    }
}

public enum SettingsBotLegacySlackState: Equatable, Sendable {
    case checking(computer: String)
    case unsupported(computer: String)
    case desktopOnly(computer: String)
    case ready(computer: String, config: SettingsLegacySlackConfiguration?)
    case error(computer: String, message: String)
}

public enum SettingsBotChannelsSnapshot: Equatable, Sendable {
    case noComputer
    case offline(computer: String)
    case legacySlack(SettingsBotLegacySlackState)
    case available(computer: String, connections: [SettingsBotChannelConnection])
}

// RN: useMobileConnectors.ts:43-60, 147-154 and 190-201.
public struct SettingsBotConnector: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let enabled: Bool
    public let onboardingState: String
    public let health: String
    public let healthDetail: String?
    public let oauthSupported: Bool
    public let surfaceHash: String?
    public init(id: String, displayName: String, enabled: Bool, onboardingState: String, health: String, healthDetail: String? = nil, oauthSupported: Bool = false, surfaceHash: String? = nil) {
        self.id = id; self.displayName = displayName; self.enabled = enabled
        self.onboardingState = onboardingState; self.health = health; self.healthDetail = healthDetail
        self.oauthSupported = oauthSupported; self.surfaceHash = surfaceHash
    }
}
public enum SettingsBotConnectorsSnapshot: Equatable, Sendable {
    case noComputer
    case available(connectors: [SettingsBotConnector])
    case detailed(connectors: [SettingsBotConnector], bots: [SettingsConnectorBot], grants: [SettingsConnectorGrant], approvals: [SettingsConnectorApproval], builtIns: [SettingsConnectorBuiltIn])
}
