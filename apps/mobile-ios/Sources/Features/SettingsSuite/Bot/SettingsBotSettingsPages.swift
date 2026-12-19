import SwiftUI

/// SettingsGoatBotRouteScreen.tsx:76-217.
struct SettingsBotHomePage: View {
    @Environment(\.goatPalette) private var palette
    @Bindable var model: SettingsBotHomeModel
    let preferences: SettingsPreferences
    var body: some View {
        List {
            if let error = model.error { Section { Text(error); Button("Try again") { Task { await model.refresh() } } } }
            if let snapshot = model.snapshot {
                if snapshot.supported {
                    if snapshot.resolutionKnown, let id = snapshot.homeID,
                       snapshot.targets.contains(where: { $0.id == id }), let profile = model.profile {
                        SettingsBotProfileHost(makeModel: { profile(id) }).id(id)
                    }
                    Section {
                        Text("The computer where GOAT Bot answers and receives work.")
                        Text(model.busy ? "Saving…" : model.homeStatus)
                    }
                    if let alerts = model.alerts { SettingsBotAlertsSection(model: alerts) }
                    Section("Computers") {
                        ForEach(model.targets) { target in
                            Button { Task { await model.selectHome(target.id) } } label: {
                                HStack {
                                    Label(target.label, systemImage: "desktopcomputer")
                                    Spacer()
                                    if target.id == snapshot.homeID { Text("Current home") }
                                    else if !target.connected { Text("Offline") }
                                    else if !target.writable { Text("Permission required") }
                                }
                            }.disabled(!model.canSelectHome(target.id))
                        }
                    }
                    if snapshot.resolutionKnown, let id = snapshot.homeID,
                       snapshot.targets.contains(where: { $0.id == id }), let models = model.models {
                        SettingsBotModelsHost(makeModel: { models(id) }).id(id)
                    }
                } else {
                    Text(snapshot.targets.isEmpty ? "Pair a machine to choose where GOAT Bot runs." : "Update GOAT on your computer to choose where GOAT Bot runs.")
                }
                if let id = snapshot.resolvedProactiveTargetID, let proactive = model.proactive {
                    SettingsBotProactiveHost(makeModel: { proactive(id) }).id(id)
                }
            } else if model.error == nil { ProgressView() }
            Section("Visibility") {
                Toggle("Show GOAT Bot threads", isOn: Binding(
                    get: { preferences.document.resolvedShowGoatBotThreads },
                    set: { value in preferences.update { $0.showGoatBotThreads = value } }
                ))
                Text("List bot conversations and the work bots keep under their tasks. Search finds them either way. Applies to this device.")
                    .font(.footnote).foregroundStyle(palette.foregroundMuted.color)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationTitle("GOAT Bot")
        .task { await model.refresh() }
    }
}

/// SettingsChannelsRouteScreen.tsx:76-195.
struct SettingsBotChannelsPage: View {
    @Bindable var model: SettingsBotChannelsModel
    var body: some View {
        List {
            if let notice = model.notice {
                Section { Text(notice); if model.canRetry { Button("Try again") { Task { await model.refresh() } } } }
            }
            if case let .available(computer, connections) = model.snapshot {
                Section {
                    Text(computer)
                    Text("\(connections.filter { $0.status == "connected" }.count) connected channels")
                    Button("Refresh") { Task { await model.refresh() } }
                    Picker("Platform", selection: $model.filter) {
                        Text("All").tag(Optional<SettingsBotChannelPlatform>.none)
                        ForEach(model.platforms, id: \.self) { Text($0.label).tag(Optional($0)) }
                    }
                }
                ForEach(model.platforms.filter { model.filter == nil || model.filter == $0 }, id: \.self) { platform in
                    Section(platform.label) {
                        ForEach(connections.filter { $0.platform == platform }) { connection in
                            HStack { Text(connection.name); Spacer(); Text(connection.status.capitalized) }
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationTitle("Channels")
        .task { await model.refresh() }
    }
}

/// SettingsConnectorsRouteScreen.tsx:498-613.
struct SettingsBotConnectorsPage: View {
    @Bindable var model: SettingsBotConnectorsModel
    var body: some View {
        List {
            if let error = model.error {
                Section { Text(error); Button("Try again") { Task { await model.refresh() } } }
            } else if let snapshot = model.snapshot {
                switch snapshot {
                case .noComputer:
                    Text("Pair a computer to manage personal connectors, OAuth sign-in, and standing grants.")
                case let .available(connectors):
                    Section("Installed connectors (\(connectors.count))") {
                        Button("Refresh") { Task { await model.refresh() } }
                        if connectors.isEmpty {
                            Text("No connectors installed on this computer yet. Add official MCP or Google Workspace connectors from GOAT Desktop.")
                        }
                        ForEach(connectors) { connector in
                            VStack(alignment: .leading) {
                                HStack { Text(connector.displayName); Spacer(); Text(connector.onboardingState) }
                                if let detail = connector.healthDetail { Text(detail).font(.footnote) }
                                Button(connector.enabled ? "Disable" : "Enable") { Task { await model.toggle(connector) } }
                                    .disabled(model.busy || connector.onboardingState == "pending_approval")
                            }
                        }
                    }
                }
            } else { ProgressView() }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationTitle("Connectors")
        .task { await model.refresh() }
    }
}
