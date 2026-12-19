import Foundation
import Observation

// RN: SettingsGoatBotRouteScreen.tsx:285-322, 369-408.
@Observable @MainActor
final class SettingsBotProfileModel {
    private let load: @MainActor () async throws -> SettingsBotProfileSnapshot
    private let rename: @MainActor (String, String, String) async throws -> Void
    private let archive: @MainActor (String, String, Bool) async throws -> Void
    private let reset: @MainActor (String, String) async throws -> Void
    private let clearSession: @MainActor (String, String) async throws -> Void
    private(set) var snapshot: SettingsBotProfileSnapshot?
    private(set) var error: String?
    private(set) var busy = false
    private(set) var feedback: String?
    init(load: @escaping @MainActor () async throws -> SettingsBotProfileSnapshot,
         rename: @escaping @MainActor (String, String, String) async throws -> Void,
         setArchived: @escaping @MainActor (String, String, Bool) async throws -> Void = { _, _, _ in
             throw GoatCoreError.coreBindingNotAttached(operation: "setBotProfileArchived")
         }, resetMemory: @escaping @MainActor (String, String) async throws -> Void = { _, _ in
             throw GoatCoreError.coreBindingNotAttached(operation: "resetSettingsBotMemory")
         }, resetSession: @escaping @MainActor (String, String) async throws -> Void = { _, _ in
             throw GoatCoreError.coreBindingNotAttached(operation: "resetSettingsBotSession")
         }) {
        self.load = load; self.rename = rename; self.archive = setArchived
        self.reset = resetMemory; self.clearSession = resetSession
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
    func setArchived(botID: String, archived: Bool, confirmed: Bool) async {
        guard let snapshot, snapshot.connected, snapshot.canManage, !busy,
              (!archived || confirmed), snapshot.bots.contains(where: {
                  $0.id == botID && !$0.isMain && $0.archived != archived
              }) else { return }
        busy = true
        do { try await archive(snapshot.environmentID, botID, archived); await refresh() }
        catch { self.error = "Couldn't change bot archive status. Try again." }
        busy = false
    }
    func resetMemory(botID: String, confirmed: Bool) async {
        guard let snapshot, snapshot.connected, !busy, confirmed,
              snapshot.bots.contains(where: { $0.id == botID && !$0.archived }) else { return }
        busy = true; feedback = nil; error = nil
        do {
            try await reset(snapshot.environmentID, botID)
            feedback = "Bot memory reset. Active sessions will start fresh without prior memory."
        } catch { self.error = "Couldn't reset bot memory. Try again." }
        busy = false
    }
    func resetSession(botID: String) async {
        guard let snapshot, snapshot.connected, !busy,
              let bot = snapshot.bots.first(where: { $0.id == botID && !$0.archived }),
              let threadID = bot.sessionThreadID else { return }
        busy = true; feedback = nil; error = nil
        do {
            try await clearSession(snapshot.environmentID, threadID)
            feedback = "Session reset. The next message starts a fresh context."
        } catch { self.error = "Couldn't reset the session. Try again." }
        busy = false
    }
}
