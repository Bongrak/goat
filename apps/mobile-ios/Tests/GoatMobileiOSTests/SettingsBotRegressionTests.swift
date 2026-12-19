import Foundation
import Testing
@testable import GoatMobileiOSCore

@MainActor
@Suite("Settings bot callback and refresh regressions")
struct SettingsBotRegressionTests {
    @Test func unsolicitedConnectorCallbackIsIgnored() async {
        var reads = 0
        let model = SettingsBotConnectorsModel(load: { reads += 1; return .noComputer }, canOpen: { _ in false }, onOpen: { _ in })
        await model.handleOAuthReturn(URL(string: "goat2://oauth/connector-callback?state=foreign&result=error")!)
        #expect(reads == 0)
        #expect(model.error == nil)
    }

    @Test func foreignChannelStateReferenceIsRejected() {
        let url = URL(string: "goat2://oauth/callback?state_ref=foreign&handoff=fixture")!
        #expect(throws: GoatCoreError.self) {
            _ = try SettingsChannelOAuthCallback.parse(url, expectedScheme: "goat2", expectedState: "active-state-0123456789")
        }
    }

    @Test func channelRefreshFailureKeepsLoadedViewAndDoesNotSucceed() async {
        var reads = 0
        let model = SettingsBotChannelsModel(load: {
            reads += 1
            if reads > 1 { throw GoatCoreError.rpcFailure(message: "offline") }
            return .available(computer: "Studio", connections: [])
        }, run: { _ in .message("Saved") })
        await model.refresh()
        let result = await model.run(.configureByob(platform: .discord, connectionID: nil, botToken: "fixture", appToken: nil, signingSecret: nil))
        #expect(!result)
        #expect(model.showsPlatforms)
        #expect(model.actionFeedback == nil)
        #expect(model.actionError == "The action could not be completed. Try again.")
    }

    @Test func connectorRefreshFailureKeepsLoadedViewAndDoesNotSucceed() async {
        var reads = 0
        let model = SettingsBotConnectorsModel(load: {
            reads += 1
            if reads > 1 { throw GoatCoreError.rpcFailure(message: "offline") }
            return .available(connectors: [])
        }, canOpen: { _ in false }, onOpen: { _ in }, perform: { _ in nil })
        await model.refresh()
        let result = await model.perform(.revokeGrant(id: "fixture"))
        #expect(!result)
        #expect(model.showsLoadedContent)
        #expect(model.error == "The action could not be completed. Try again.")
    }
}
