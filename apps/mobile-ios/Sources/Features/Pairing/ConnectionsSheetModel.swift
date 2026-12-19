import Foundation
import Observation

/// RN `Connections` (`ConnectionsRouteScreen.tsx:17-84`): the paired environments in one card, one row expanded at a
/// time, with Reconnect and Remove. The sheet keeps its own records so a removal drops the row from the client's
/// success and never loads the workspace a second time.
///
/// Not ported while the client has no backing data: the enable switch and the reconnect-disabled rule (no
/// `isEnabled`, no `setEnvironmentEnabled`), Label/URL edit and Save (no `updateEnvironment`), relay rows (no
/// `isRelayManaged`), the remove prompt's hub-dependents paragraph (no catalog), catalog order and disabled entries,
/// the row's diagnosis, trace id, freeze notice and snapshot age, and PR routing (no live routing service).
@Observable
@MainActor
public final class ConnectionsSheetModel {
    public enum Phase: Equatable, Sendable {
        case loading
        case loaded
        case failed(String)
    }

    /// `LocalEnvironmentList.tsx:40-44`.
    public static let emptyLines = ["No environments connected yet.", "Tap + to pair a machine."]
    public static let title = "Environments"

    public private(set) var phase: Phase = .loading
    public private(set) var records: [SettingsMachineRecord] = []
    /// One row open at a time (`ConnectionsRouteScreen.tsx:29-32`).
    public private(set) var expandedID: String?
    public private(set) var removePrompt: SettingsMachineRemovePrompt?
    public private(set) var actionError: String?

    @ObservationIgnored private let client: any SettingsMachinesClienting
    @ObservationIgnored private let onAdd: @MainActor () -> Void

    public init(client: any SettingsMachinesClienting, onAdd: @escaping @MainActor () -> Void) {
        self.client = client
        self.onAdd = onAdd
    }

    public func load() async {
        if case .failed = phase { phase = .loading }
        do {
            records = try await client.loadMachines()
            phase = .loaded
        } catch {
            records = []
            phase = .failed(SettingsHostErrorText.message(error))
        }
    }

    /// The empty card shows only after a successful load (a failed one shows its error).
    public var showsEmpty: Bool { phase == .loaded && records.isEmpty }

    /// `useConnectHubEntryLabel.ts`: the pairing screen becomes Change hub once a machine is saved.
    public var addTitle: String { records.isEmpty ? "Connect hub" : "Change hub" }

    public func add() { onAdd() }

    public func toggle(_ id: String) {
        expandedID = expandedID == id ? nil : id
    }

    public func reconnect(_ id: String) async {
        do {
            let updated = try await client.reconnectMachine(id: id)
            if let index = records.firstIndex(where: { $0.id == id }) { records[index] = updated }
        } catch {
            actionError = SettingsHostErrorText.message(error)
        }
    }

    /// RN's non-relay confirm (`use-remote-environment-registry.ts:236-240`), the same prompt Settings uses.
    public func requestRemove(_ id: String) {
        guard let record = records.first(where: { $0.id == id }) else { return }
        removePrompt = SettingsMachineRemoval.prompt(for: record)
    }

    public func cancelRemove() { removePrompt = nil }

    /// Removes after the confirm. Success drops the row and closes it; failure keeps both and shows the error.
    public func confirmRemove() async {
        guard let id = removePrompt?.machineID else { return }
        removePrompt = nil
        do {
            try await client.removeMachine(id: id)
            records.removeAll { $0.id == id }
            if expandedID == id { expandedID = nil }
        } catch {
            actionError = SettingsHostErrorText.message(error)
        }
    }

    public func dismissError() { actionError = nil }
}

