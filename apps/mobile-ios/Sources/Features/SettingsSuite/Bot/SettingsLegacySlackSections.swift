import SwiftUI

// RN: SettingsChannelsRouteScreen.tsx:198-298; MobileSlackToolOptIns.tsx:49-155.
struct SettingsLegacySlackSections: View {
    @Bindable var model: SettingsBotChannelsModel
    let state: SettingsBotLegacySlackState
    var body: some View {
        Section("Slack") {
            switch state {
            case let .ready(computer, config):
                if let config, config.hasAppToken, config.hasBotToken {
                    Text("\(computer): \(config.status.capitalized)")
                    Text(config.access)
                    if let teamID = config.teamID { Text("Workspace \(teamID)") }
                    if let botUserID = config.botUserID { Text("Bot \(botUserID)") }
                    Button("Test ping") { Task { await model.run(.legacyTestPing(connectionID: config.connectionID)) } }.disabled(model.busy)
                    Button("Reconnect") { Task { await model.run(.legacyReconnect(connectionID: config.connectionID)) } }.disabled(model.busy)
                    Button("Generate link code") { Task { await model.run(.legacyIssueLinkCode(connectionID: config.connectionID)) } }.disabled(model.busy)
                    if model.linkCodeConnectionID == config.connectionID, let code = model.lastLinkCode {
                        Text("Link code: \(code.code) · \(code.expiresAt)")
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
            SettingsSlackToolSection(model: model, config: config)
        }
    }
}

private struct SettingsSlackToolSection: View {
    @Bindable var model: SettingsBotChannelsModel
    let config: SettingsLegacySlackConfiguration
    @State private var draft: SettingsSlackToolOptIns
    @State private var channel = ""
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
                        if !id.isEmpty && !draft.historyChannelIDs.contains(id) { draft.historyChannelIDs.append(id) }
                        channel = ""
                    }.disabled(channel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            Toggle("Search", isOn: $draft.search)
            Text("New permissions work after you add them to your Slack app and reinstall it.").font(.footnote)
            Button("Save tools") { Task { await model.run(.legacySetToolOptIns(connectionID: config.connectionID, toolOptIns: draft)) } }
                .disabled(model.busy || draft == config.toolOptIns)
        }.disabled(model.busy)
    }
}
