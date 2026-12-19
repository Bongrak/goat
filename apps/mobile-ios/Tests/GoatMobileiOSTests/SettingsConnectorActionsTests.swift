import Foundation
import Testing
@testable import GoatMobileiOSCore

@MainActor
@Suite("Settings connector actions")
struct SettingsConnectorActionsTests {
    @Test func builtInDestinationsAreGatedIndependently() {
        var opened: [SettingsRouteRequest] = []
        let model = SettingsBotConnectorsModel(load: { .noComputer }, canOpen: { $0 == .settingsChannels }, onOpen: { opened.append($0) })
        #expect(model.canOpenBuiltIn(platform: "slack"))
        #expect(!model.canOpenBuiltIn(platform: "github"))
        model.openBuiltIn(platform: "github")
        model.openBuiltIn(platform: "slack")
        #expect(opened == [SettingsRouteRequest(.settingsChannels)])
    }

    @Test func approvalForwardsHashAndDecision() async {
        var actions: [SettingsConnectorAction] = []
        let model = SettingsBotConnectorsModel(load: { .noComputer }, canOpen: { _ in false }, onOpen: { _ in }, perform: { action in
            actions.append(action)
            return nil
        })
        await model.perform(.decideApproval(id: "approval", hash: "hash", approve: false))
        #expect(actions == [.decideApproval(id: "approval", hash: "hash", approve: false)])
    }
}

extension SettingsConnectorActionsTests {
    @Test func operationFailureIsVisible() async {
        let model = SettingsBotConnectorsModel(load: { .noComputer }, canOpen: { _ in false }, onOpen: { _ in }, perform: { _ in
            throw GoatCoreError.rpcFailure(message: "No response")
        })
        await model.perform(.revokeGrant(id: "grant"))
        #expect(model.error != nil)
        #expect(!model.busy)
    }
}

extension SettingsConnectorActionsTests {
    @Test func oauthOpensOnlySecureAuthorizationURLs() async {
        var opened: [URL] = []
        let model = SettingsBotConnectorsModel(load: { .noComputer }, canOpen: { _ in false }, onOpen: { _ in }, perform: { _ in
            URL(string: "http://example.com/authorize")
        }, openURL: { opened.append($0) })
        await model.perform(.startOAuth(server: "mail"))
        #expect(opened.isEmpty)
        #expect(model.error != nil)
    }
}
