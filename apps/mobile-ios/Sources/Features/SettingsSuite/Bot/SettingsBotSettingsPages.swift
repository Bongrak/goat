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
                } else {
                    Text(snapshot.targets.isEmpty ? "Pair a machine to choose where GOAT Bot runs." : "Update GOAT on your computer to choose where GOAT Bot runs.")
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
    @Environment(\.openURL) private var openURL
    @State private var authorization = SettingsChannelAuthorization()
    @Bindable var model: SettingsBotChannelsModel
    var callbackScheme: String = "goat2"
    var body: some View {
        List {
            if let notice = model.notice {
                Section { Text(notice); if model.canRetry { Button("Try again") { Task { await model.refresh() } } } }
            }
            if case let .legacySlack(state) = model.snapshot {
                SettingsLegacySlackSections(model: model, state: state)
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
                if let actionError = model.actionError { Text(actionError) }
                if let actionFeedback = model.actionFeedback { Text(actionFeedback) }
                ForEach(model.platforms.filter { model.filter == nil || model.filter == $0 }, id: \.self) { platform in
                    Section(platform.label) {
                        if model.canConnect(platform) {
                            Button("Connect \(platform.label)") { Task { await model.connect(platform) } }.disabled(model.busy)
                        }
                        ForEach(connections.filter { $0.platform == platform }) { connection in
                            VStack(alignment: .leading) {
                                HStack { Text(connection.name); Spacer(); Text(connection.status.capitalized) }
                                Button("Test ping") { Task { await model.run(.testPing(platform: platform, connectionID: connection.id)) } }
                                    .disabled(model.busy)
                                Button("Reconnect") { Task { await model.run(.reconnect(platform: platform, connectionID: connection.id)) } }
                                    .disabled(model.busy)
                                Button("Make link code") { Task { await model.run(.issueLinkCode(platform: platform, connectionID: connection.id)) } }
                                    .disabled(model.busy)
                                if model.linkCodeConnectionID == connection.id, let code = model.lastLinkCode { Text("Link code: \(code.code) · \(code.expiresAt)") }
                                Text("\(connection.linkedUsers.count) linked accounts").font(.footnote)
                                ForEach(connection.linkedUsers) { user in
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(user.displayName ?? user.id)
                                            Text("GOAT account \(user.goatAccountID)").font(.footnote)
                                        }
                                        Spacer()
                                        Button("Unlink") { Task { await model.run(.unlinkUser(platform: platform, connectionID: connection.id, externalUserID: user.id)) } }
                                            .disabled(model.busy)
                                    }
                                }
                            }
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
        .task {
            model.setAuthorizationHandlers(authorize: { try await authorization.authorize($0, callbackScheme: callbackScheme) }, openTelegram: { url in
                let accepted = await withCheckedContinuation { continuation in
                    openURL(url) { continuation.resume(returning: $0) }
                }
                if !accepted { throw GoatCoreError.rpcFailure(message: "Could not open Telegram") }
            })
            await model.refresh()
        }
    }
}

/// SettingsConnectorsRouteScreen.tsx:498-613.
struct SettingsBotConnectorsPage: View {
    @Environment(\.openURL) private var openURL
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
                    SettingsConnectorDetails(model: model, connectors: connectors, bots: [], grants: [], approvals: [], builtIns: [])
                case let .detailed(connectors, bots, grants, approvals, builtIns):
                    SettingsConnectorDetails(model: model, connectors: connectors, bots: bots, grants: grants, approvals: approvals, builtIns: builtIns)
                }
            } else { ProgressView() }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationTitle("Connectors")
        .task {
            model.setOpenURL { url in
                let accepted = await withCheckedContinuation { continuation in
                    openURL(url) { continuation.resume(returning: $0) }
                }
                if !accepted { throw GoatCoreError.rpcFailure(message: "Could not open browser") }
            }
            await model.refresh()
        }
    }
}
