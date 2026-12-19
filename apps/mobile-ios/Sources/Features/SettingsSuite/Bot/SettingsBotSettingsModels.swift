import Foundation
import Observation

/// SettingsChannelsRouteScreen.tsx:76-129, 131-195.
@Observable @MainActor
final class SettingsBotChannelsModel {
    private let load: @MainActor () async throws -> SettingsBotChannelsSnapshot
    private(set) var snapshot: SettingsBotChannelsSnapshot?
    private(set) var error: String?
    private(set) var loading = true
    var filter: SettingsBotChannelPlatform?
    init(load: @escaping @MainActor () async throws -> SettingsBotChannelsSnapshot) { self.load = load }
    var canRetry: Bool { error != nil }
    var showsPlatforms: Bool { if case .available = snapshot { return true }; return false }
    var platforms: [SettingsBotChannelPlatform] { SettingsBotChannelPlatform.allCases }
    var notice: String? {
        if let error { return error }
        switch snapshot {
        case .noComputer: return "Pair a computer to connect Slack, Discord, or Telegram. Channels run on the computer GOAT Bot works from."
        case let .offline(computer): return "\(computer) is offline. Channel settings show here when it's back."
        case .none: return "Checking..."
        case .available: return nil
        }
    }
    func refresh() async {
        loading = true; error = nil
        do { snapshot = try await load() } catch { snapshot = nil; self.error = "The action could not be completed. Try again." }
        loading = false
    }
}

/// SettingsGoatBotRouteScreen.tsx:76-179.
@Observable @MainActor
final class SettingsBotHomeModel {
    private let load: @MainActor () async throws -> SettingsBotHomeSnapshot
    private let changeHome: @MainActor (String) async throws -> Void
    private(set) var snapshot: SettingsBotHomeSnapshot?
    private(set) var error: String?
    private(set) var busy = false
    let alerts: SettingsBotAlertsModel?
    let profile: (@MainActor (String) -> SettingsBotProfileModel)?
    let models: (@MainActor (String) -> SettingsBotModelsModel)?
    let proactive: (@MainActor (String) -> SettingsBotProactiveModel)?
    init(load: @escaping @MainActor () async throws -> SettingsBotHomeSnapshot,
         changeHome: @escaping @MainActor (String) async throws -> Void,
         alerts: SettingsBotAlertsModel? = nil,
         profile: (@MainActor (String) -> SettingsBotProfileModel)? = nil,
         models: (@MainActor (String) -> SettingsBotModelsModel)? = nil,
         proactive: (@MainActor (String) -> SettingsBotProactiveModel)? = nil) {
        self.load = load; self.changeHome = changeHome; self.alerts = alerts; self.profile = profile
        self.models = models; self.proactive = proactive
    }
    var targets: [SettingsBotHomeTarget] { snapshot?.targets.filter { $0.supportsHome && $0.supportsBot } ?? [] }
    var homeStatus: String {
        guard let snapshot else { return "Loading…" }
        guard snapshot.resolutionKnown else { return "Loading…" }
        guard let id = snapshot.homeID else { return "Not chosen yet" }
        guard let target = snapshot.targets.first(where: { $0.id == id }) else {
            return "Not connected (\(id.prefix(8)))"
        }
        return target.connected ? target.label : "Waiting for \(target.label)"
    }
    func canSelectHome(_ id: String) -> Bool {
        guard snapshot?.supported == true, snapshot?.resolutionKnown == true, !busy,
              let target = targets.first(where: { $0.id == id }) else { return false }
        return target.connected && target.writable
    }
    func refresh() async {
        do {
            snapshot = try await load(); error = nil
            if snapshot?.supported == true { await alerts?.refresh() }
        } catch { self.error = "The action could not be completed. Try again." }
    }
    func selectHome(_ id: String) async {
        guard canSelectHome(id) else { return }
        busy = true
        do { try await changeHome(id); await refresh() } catch { self.error = "The action could not be completed. Try again." }
        busy = false
    }
}

/// SettingsConnectorsRouteScreen.tsx:449-488, 498-613.
@Observable @MainActor
final class SettingsBotConnectorsModel {
    private let load: @MainActor () async throws -> SettingsBotConnectorsSnapshot
    private let canOpen: @MainActor (SettingsRouteName) -> Bool
    private let onOpen: @MainActor (SettingsRouteRequest) -> Void
    private let setEnabled: @MainActor (String, Bool) async throws -> Void
    private(set) var snapshot: SettingsBotConnectorsSnapshot?
    private(set) var error: String?
    private(set) var busy = false
    init(load: @escaping @MainActor () async throws -> SettingsBotConnectorsSnapshot,
         canOpen: @escaping @MainActor (SettingsRouteName) -> Bool,
         onOpen: @escaping @MainActor (SettingsRouteRequest) -> Void,
         setEnabled: @escaping @MainActor (String, Bool) async throws -> Void = { _, _ in
             throw GoatCoreError.coreBindingNotAttached(operation: "setBotSettingsConnectorEnabled")
         }) {
        self.load = load; self.canOpen = canOpen; self.onOpen = onOpen; self.setEnabled = setEnabled
    }
    var canOpenChannels: Bool { canOpen(.settingsChannels) }
    func openChannels() { if canOpenChannels { onOpen(SettingsRouteRequest(.settingsChannels)) } }
    func refresh() async {
        do { snapshot = try await load(); error = nil } catch { self.error = "The action could not be completed. Try again." }
    }
    func toggle(_ connector: SettingsBotConnector) async {
        guard !busy, connector.onboardingState != "pending_approval" else { return }
        busy = true
        do { try await setEnabled(connector.id, !connector.enabled); await refresh() }
        catch { self.error = "The action could not be completed. Try again." }
        busy = false
    }
}
