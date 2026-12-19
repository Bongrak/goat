import Foundation
import Testing
@testable import GoatMobileiOSCore

@MainActor
@Suite("Settings bot channels")
struct SettingsBotSettingsTests {
    @Test func noComputerExplainsPairing() async {
        let model = SettingsBotChannelsModel(load: { .noComputer })
        await model.refresh()
        #expect(model.notice == "Pair a computer to connect Slack, Discord, or Telegram. Channels run on the computer GOAT Bot works from.")
        #expect(!model.showsPlatforms)
    }

    @Test func offlineHidesStaleChannelActions() async {
        let model = SettingsBotChannelsModel(load: { .offline(computer: "Studio") })
        await model.refresh()
        #expect(model.notice == "Studio is offline. Channel settings show here when it's back.")
        #expect(!model.showsPlatforms)
    }

    @Test func loadingErrorOffersRetryAndRetryLoadsPlatforms() async {
        var attempts = 0
        let model = SettingsBotChannelsModel(load: {
            attempts += 1
            if attempts == 1 { throw GoatCoreError.rpcFailure(message: "No response") }
            return .available(computer: "Studio", connections: [])
        })
        await model.refresh()
        #expect(model.canRetry)
        #expect(model.notice != nil)
        await model.refresh()
        #expect(!model.canRetry)
        #expect(model.showsPlatforms)
        #expect(model.platforms == [.slack, .discord, .telegram])
    }
}

@MainActor
@Suite("Settings connectors")
struct SettingsBotConnectorsTests {
    @Test func builtInChannelDoesNotOpenUnregisteredRoute() {
        var opened: [SettingsRouteRequest] = []
        let model = SettingsBotConnectorsModel(
            load: { .noComputer },
            canOpen: { _ in false },
            onOpen: { opened.append($0) }
        )
        #expect(!model.canOpenChannels)
        model.openChannels()
        #expect(opened.isEmpty)
    }

    @Test func builtInChannelOpensRegisteredRoute() {
        var opened: [SettingsRouteRequest] = []
        let model = SettingsBotConnectorsModel(
            load: { .noComputer },
            canOpen: { $0 == .settingsChannels },
            onOpen: { opened.append($0) }
        )
        #expect(model.canOpenChannels)
        model.openChannels()
        #expect(opened == [SettingsRouteRequest(.settingsChannels)])
    }
}

@MainActor
@Suite("Settings GOAT Bot home")
struct SettingsBotHomeTests {
    @Test func onlySupportedBotComputersAppearAndOfflineCannotBeSelected() async {
        var changes: [String] = []
        let model = SettingsBotHomeModel(
            load: { .init(supported: true, homeID: "a", targets: [
                .init(id: "a", label: "Studio", connected: true, supportsHome: true, supportsBot: true, writable: true),
                .init(id: "b", label: "Offline", connected: false, supportsHome: true, supportsBot: true, writable: true),
                .init(id: "c", label: "Unsupported", connected: true, supportsHome: true, supportsBot: false, writable: true),
            ]) },
            changeHome: { changes.append($0) }
        )
        await model.refresh()
        #expect(model.targets.map(\.id) == ["a", "b"])
        await model.selectHome("b")
        #expect(changes.isEmpty)
    }
}
