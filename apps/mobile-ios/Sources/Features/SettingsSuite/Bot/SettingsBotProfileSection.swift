import SwiftUI

struct SettingsBotProfileHost: View {
    @State private var model: SettingsBotProfileModel
    init(makeModel: () -> SettingsBotProfileModel) { _model = State(initialValue: makeModel()) }
    var body: some View {
        SettingsBotProfileSection(model: model)
        SettingsBotMemorySection(model: model)
        SettingsBotMembersSection(model: model)
    }
}

// RN: SettingsGoatBotRouteScreen.tsx:369-410; MobileBotProfile.tsx.
struct SettingsBotProfileSection: View {
    @Bindable var model: SettingsBotProfileModel
    @State private var editing = false
    @State private var name = ""
    var body: some View {
        Section("Profile") {
            if let snapshot = model.snapshot {
                if let main = snapshot.bots.first(where: { $0.isMain }) {
                    Button { name = main.name; editing = true } label: {
                        HStack {
                            Label(main.name, systemImage: "person.crop.circle")
                            Spacer()
                            Text(!snapshot.connected ? "Offline" : !snapshot.writable ? "Permission required" : "Edit")
                        }
                    }.disabled(!snapshot.connected || !snapshot.writable || model.busy)
                    .sheet(isPresented: $editing) {
                        NavigationStack {
                            Form {
                                TextField("Name", text: $name)
                                if let error = model.error { Text(error) }
                            }
                                .navigationTitle("Edit profile")
                                .toolbar {
                                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } }
                                    ToolbarItem(placement: .confirmationAction) {
                                        Button("Save") {
                                            Task { await model.saveName(botID: main.id, name: name); if model.error == nil { editing = false } }
                                        }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.busy)
                                    }
                                }
                        }
                    }
                } else { Text("Not started yet") }
            } else if let error = model.error {
                Text(error)
                Button("Try again") { Task { await model.refresh() } }
            } else { ProgressView() }
        }
        .task { await model.refresh() }
    }
}
