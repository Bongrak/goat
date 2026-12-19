import Foundation
import Observation

// RN: SettingsGoatBotRouteScreen.tsx:285-322, 369-408.
@Observable @MainActor
final class SettingsBotProfileModel {
    private let load: @MainActor () async throws -> SettingsBotProfileSnapshot
    private let rename: @MainActor (String, String, String) async throws -> Void
    private(set) var snapshot: SettingsBotProfileSnapshot?
    private(set) var error: String?
    private(set) var busy = false
    init(load: @escaping @MainActor () async throws -> SettingsBotProfileSnapshot,
         rename: @escaping @MainActor (String, String, String) async throws -> Void) {
        self.load = load; self.rename = rename
    }
    func refresh() async {
        do { snapshot = try await load(); error = nil }
        catch { self.error = "Couldn't load bot profile. Try again." }
    }
    func saveName(botID: String, name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let snapshot, snapshot.connected, snapshot.writable, !busy, !name.isEmpty,
              snapshot.bots.contains(where: { $0.id == botID && !$0.archived }) else { return }
        busy = true
        do { try await rename(snapshot.environmentID, botID, name); await refresh() }
        catch { self.error = "Couldn't save bot profile. Try again." }
        busy = false
    }
}
