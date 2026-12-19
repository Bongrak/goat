import SwiftUI

// RN: SettingsGoatBotRouteScreen.tsx:480-573; goat2SessionActions.ts:48-94.
struct SettingsBotMemorySection: View {
    @Bindable var model: SettingsBotProfileModel
    @State private var candidate: SettingsBotProfile?
    var body: some View {
        if let snapshot = model.snapshot {
            let bots = snapshot.bots.filter { !$0.archived }
            if !bots.isEmpty {
                Section("Session and memory") {
                    ForEach(bots) { bot in
                        if bot.sessionThreadID != nil {
                            Button { Task { await model.resetSession(botID: bot.id) } } label: {
                                Label(bots.count == 1 ? "Reset session" : "Reset \(bot.name)'s session", systemImage: "arrow.clockwise")
                            }.disabled(!snapshot.connected || model.busy)
                        }
                    }
                    ForEach(bots) { bot in
                        Button(role: .destructive) {
                            candidate = bot
                        } label: {
                            Label(bots.count == 1 ? "Reset bot memory" : "Reset \(bot.name)'s memory", systemImage: "trash")
                        }.disabled(!snapshot.connected || model.busy)
                    }
                    if let feedback = model.feedback { Text(feedback) }
                    if let error = model.error { Text(error) }
                }
                .alert("Reset \(candidate?.name ?? "")'s memory?", isPresented: Binding(
                    get: { candidate != nil }, set: { if !$0 { candidate = nil } }
                )) {
                    Button("Cancel", role: .cancel) { candidate = nil }
                    Button("Reset bot memory", role: .destructive) {
                        if let bot = candidate { Task { await model.resetMemory(botID: bot.id, confirmed: true) } }
                        candidate = nil
                    }
                } message: {
                    Text("Wipes the bot's MEMORY.md, bot-scoped episodic and semantic memory records, search index entries, and live injected memory. Keeps bot configuration, instructions, routines, shared global memory, other bots' memory, and your chat transcript.")
                }
            }
        }
    }
}
