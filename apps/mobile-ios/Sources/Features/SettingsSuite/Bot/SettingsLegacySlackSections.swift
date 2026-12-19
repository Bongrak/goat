import SwiftUI

// RN: SettingsChannelsRouteScreen.tsx:198-298; MobileSlackToolOptIns.tsx:49-155.
struct SettingsLegacySlackSections: View {
    @Bindable var model: SettingsBotChannelsModel
    let state: SettingsBotLegacySlackState
    var body: some View {
        Section {
            HStack { GoatChannelGlyph(channel: .slack, size: 20); Text("Slack") }
            switch state {
            case let .ready(computer, config):
                if let config, config.hasAppToken, config.hasBotToken {
                    Text("\(computer): \(config.status.capitalized)")
                    Text(SettingsChannelPresentation.access(authMode: config.authMode, runtimeMode: config.runtimeMode))
                    if let teamID = config.teamID { Text("Workspace \(teamID)") }
                    if let botUserID = config.botUserID { Text("Bot \(botUserID)") }
                    SettingsSlackScopeNotice(report: config.scopeReport)
                    if let error = config.lastError, !error.isEmpty { Text(SettingsChannelPresentation.slackError(error)) }
                    Button("Test ping") { Task { await model.run(.legacyTestPing(connectionID: config.connectionID)) } }.disabled(model.busy)
                    Button("Reconnect") { Task { await model.run(.legacyReconnect(connectionID: config.connectionID)) } }.disabled(model.busy)
                    Button("Generate link code") { Task { await model.run(.legacyIssueLinkCode(connectionID: config.connectionID)) } }.disabled(model.busy)
                    if let code = model.linkCode(platform: .slack, connectionID: config.connectionID) {
                        SettingsChannelLink(code: code.code, expiresAt: code.expiresAt, url: code.deepLinkURL, platform: .slack, mode: "byob")
                    }
                    Text("\(config.linkedUsers.count) linked accounts")
                    ForEach(config.linkedUsers) { user in
                        HStack {
                            Text(user.displayName ?? user.id)
                            Spacer()
                            Button("Unlink") { Task { await model.run(.legacyUnlinkUser(connectionID: config.connectionID, slackUserID: user.id)) } }.disabled(model.busy)
                        }
                    }
                } else {
                    Text("Slack tokens are entered in the GOAT desktop app on \(computer): Settings › Channels › Slack.")
                }
            case .error:
                Button("Try again") { Task { await model.refresh() } }
            default: EmptyView()
            }
            if let error = model.actionError { Text(error) }
            if let feedback = model.actionFeedback { Text(feedback) }
        }
        if case let .ready(_, config?) = state, config.hasAppToken, config.hasBotToken {
            SettingsSlackToolSection(model: model, config: config).id(config.toolOptIns)
        }
        switch state {
        case .desktopOnly, .ready(_, nil):
            SettingsSlackManifestSection(options: .init(members: false, history: false, search: false, historyChannelIDs: []))
        case let .ready(_, config?) where !config.hasAppToken || !config.hasBotToken:
            SettingsSlackManifestSection(options: config.toolOptIns)
        default: EmptyView()
        }
    }
}

private struct SettingsSlackToolSection: View {
    @Bindable var model: SettingsBotChannelsModel
    let config: SettingsLegacySlackConfiguration
    @State private var draft: SettingsSlackToolOptIns
    @State private var channel = ""
    @State private var validation: String?
    @State private var showManifest = false
    init(model: SettingsBotChannelsModel, config: SettingsLegacySlackConfiguration) {
        self.model = model; self.config = config; _draft = State(initialValue: config.toolOptIns)
    }
    var body: some View {
        Section("Agent tools") {
            Text("These switches apply to people writing to the bot in Slack. Search still needs its opt-in and your user token.")
                .font(.footnote)
            Toggle("Member lookup", isOn: $draft.members)
            Toggle("Channel history", isOn: $draft.history)
            if draft.history {
                if draft.historyChannelIDs.isEmpty { Text("Add at least one channel. History stays off until a channel is allowed.") }
                ForEach(draft.historyChannelIDs, id: \.self) { id in
                    HStack {
                        Text(id)
                        Spacer()
                        Button("Remove") { draft.historyChannelIDs.removeAll { $0 == id } }
                    }
                }
                HStack {
                    TextField("Channel ID", text: $channel)
                    Button("Add") {
                        let id = channel.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        guard SettingsSlackManifest.isValidChannelID(id) else { validation = "Use a Slack channel ID that starts with C or G."; return }
                        if !draft.historyChannelIDs.contains(id) { draft.historyChannelIDs.append(id) }
                        channel = ""; validation = nil
                    }.disabled(channel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            if let validation { Text(validation) }
            Toggle("Search", isOn: $draft.search)
            if draft.search {
                Text(config.hasUserToken == true ? "A user token is saved on the computer." : "Search needs a user token. Add it in the GOAT desktop app: Settings › Channels › Slack.")
            }
            Text("New permissions work after you add them to your Slack app and reinstall it.").font(.footnote)
            Button("Save tools") { Task { await model.run(.legacySetToolOptIns(connectionID: config.connectionID, toolOptIns: draft)) } }
                .disabled(model.busy || draft == config.toolOptIns)
            Button(showManifest ? "Hide the Slack app manifest" : "Show the Slack app manifest with these permissions") { showManifest.toggle() }
        }.disabled(model.busy)
        if showManifest { SettingsSlackManifestSection(options: draft) }
    }
}
