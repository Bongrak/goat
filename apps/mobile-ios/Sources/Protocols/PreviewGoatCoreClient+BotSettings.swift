import Foundation

extension PreviewGoatCoreClient {
    public func loadBotAlertSettings() async throws -> [SettingsBotAlertComputer] {
        try checkForcedError()
        return lock.withLock { botAlertComputers }
    }
    public func setBotAlertSettings(environmentID: String, choice: SettingsBotAlertChoice) async throws {
        try checkForcedError()
        try lock.withLock {
            guard let index = botAlertComputers.firstIndex(where: { $0.id == environmentID }),
                  botAlertComputers[index].connected, botAlertComputers[index].supportsAttention,
                  botAlertComputers[index].writable else {
                throw GoatCoreError.environmentOffline(environmentID: environmentID)
            }
            botAlertComputers[index].alerts = choice
        }
    }
    public func loadBotSettingsHome() async throws -> SettingsBotHomeSnapshot {
        try checkForcedError()
        return .init(supported: true, homeID: "studio", targets: [
            .init(id: "studio", label: "Studio", connected: true, supportsHome: true, supportsBot: true, writable: true),
        ], resolutionKnown: true)
    }
    public func loadBotSettingsChannels() async throws -> SettingsBotChannelsSnapshot {
        try checkForcedError()
        return lock.withLock { previewChannelSnapshot }
    }
    public func loadBotSettingsConnectors() async throws -> SettingsBotConnectorsSnapshot {
        try checkForcedError()
        return lock.withLock { .detailed(connectors: previewConnectors, bots: previewConnectorBots, grants: previewConnectorGrants, approvals: previewConnectorApprovals, builtIns: []) }
    }
    public func setBotSettingsConnectorEnabled(id: String, enabled: Bool) async throws {
        try checkForcedError()
        try lock.withLock {
            guard let index = previewConnectors.firstIndex(where: { $0.id == id }) else {
                throw GoatCoreError.rpcFailure(message: "Connector not found")
            }
            let current = previewConnectors[index]
            previewConnectors[index] = .init(id: current.id, displayName: current.displayName, enabled: enabled,
                                              onboardingState: current.onboardingState, health: current.health,
                                              healthDetail: current.healthDetail, oauthSupported: current.oauthSupported, surfaceHash: current.surfaceHash)
        }
    }
    public func performBotChannelOperation(_ operation: SettingsBotChannelOperation) async throws -> SettingsBotChannelOperationResult {
        try checkForcedError()
        switch operation {
        case .testPing(platform: .slack, connectionID: "slack"): return .message("Test ping sent.")
        case .reconnect(platform: .slack, connectionID: "slack"): return .message("Reconnect requested.")
        case .issueLinkCode(platform: .slack, connectionID: "slack"):
            return .linkCode(code: "PREVIEW", expiresAt: "Preview", deepLinkURL: nil)
        default: throw GoatCoreError.rpcFailure(message: "Preview connection or user not found")
        }
    }
    public func performSettingsConnectorAction(_ action: SettingsConnectorAction) async throws -> URL? {
        try checkForcedError()
        return try lock.withLock {
            switch action {
            case let .setBotAccess(botID, connectorID, access):
                guard let index = previewConnectorBots.firstIndex(where: { $0.id == botID }),
                      previewConnectors.contains(where: { $0.id == connectorID }) else {
                    throw GoatCoreError.rpcFailure(message: "Preview bot or connector not found")
                }
                let bot = previewConnectorBots[index]
                var bindings = bot.connectorAccess
                bindings[connectorID] = access
                previewConnectorBots[index] = .init(id: bot.id, name: bot.name, defaultAccess: bot.defaultAccess, connectorAccess: bindings)
            case let .revokeGrant(id):
                guard previewConnectorGrants.contains(where: { $0.id == id }) else { throw GoatCoreError.rpcFailure(message: "Grant not found") }
                previewConnectorGrants.removeAll { $0.id == id }
            case let .decideApproval(id, hash, _):
                guard previewConnectorApprovals.contains(where: { $0.id == id && $0.hash == hash }) else { throw GoatCoreError.rpcFailure(message: "Approval not found") }
                previewConnectorApprovals.removeAll { $0.id == id }
            case let .saveSecret(connectorID, slotName, value):
                guard previewConnectors.contains(where: { $0.id == connectorID }), !slotName.isEmpty, !value.isEmpty else { throw GoatCoreError.rpcFailure(message: "Invalid secret") }
                previewConnectorSecrets[connectorID + ":" + slotName] = value
            case .reconsent, .startOAuth, .completeOAuth, .revokeOAuth:
                throw GoatCoreError.rpcFailure(message: "OAuth is unavailable in Preview")
            }
            return nil
        }
    }
}
