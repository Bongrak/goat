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
    public let proactiveEnvironmentID: String?
    // RN SettingsGoatBotRouteScreen.tsx:43-74: a supported cluster never falls back from an unknown home.
    public var resolvedProactiveTargetID: String? {
        guard supported else { return proactiveEnvironmentID }
        guard resolutionKnown, let homeID, targets.contains(where: { $0.id == homeID }) else { return nil }
        return homeID
    }
    public init(supported: Bool, homeID: String?, targets: [SettingsBotHomeTarget], resolutionKnown: Bool,
                proactiveEnvironmentID: String? = nil) {
        self.supported = supported; self.homeID = homeID; self.targets = targets; self.resolutionKnown = resolutionKnown
        self.proactiveEnvironmentID = proactiveEnvironmentID
    }
}

// RN: mobileBotChannels.ts:16-36 and useMobileBotChannels.ts:121-179.
public enum SettingsBotChannelPlatform: String, CaseIterable, Sendable {
    case slack, discord, telegram
    public var label: String { rawValue.capitalized }
}

public struct SettingsBotChannelConnection: Identifiable, Equatable, Sendable {
    public let id: String
    public let platform: SettingsBotChannelPlatform
    public let name: String
    public let status: String
    public init(id: String, platform: SettingsBotChannelPlatform, name: String, status: String) {
        self.id = id; self.platform = platform; self.name = name; self.status = status
    }
}

public enum SettingsBotChannelsSnapshot: Equatable, Sendable {
    case noComputer
    case offline(computer: String)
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
    public init(id: String, displayName: String, enabled: Bool, onboardingState: String, health: String, healthDetail: String? = nil) {
        self.id = id; self.displayName = displayName; self.enabled = enabled
        self.onboardingState = onboardingState; self.health = health; self.healthDetail = healthDetail
    }
}
public enum SettingsBotConnectorsSnapshot: Equatable, Sendable {
    case noComputer
    case available(connectors: [SettingsBotConnector])
}
