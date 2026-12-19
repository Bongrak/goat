import Foundation
import Testing
@testable import GoatMobileiOSCore

@MainActor
@Suite("Settings GOAT Bot home status")
struct SettingsBotHomeStatusTests {
    @Test func unclaimedAndConnectedHomeHaveDistinctStatus() async {
        var claimed = false
        let target = SettingsBotHomeTarget(id: "a", label: "Studio", connected: true,
                                           supportsHome: true, supportsBot: true, writable: true)
        let model = SettingsBotHomeModel(
            load: { .init(supported: true, homeID: claimed ? "a" : nil, targets: [target]) },
            changeHome: { _ in }
        )
        await model.refresh()
        #expect(model.homeStatus == "Not chosen yet")
        claimed = true
        await model.refresh()
        #expect(model.homeStatus == "Studio")
    }

    @Test func unrecognizedClaimIsNotPresentedAsUnchosen() async {
        let model = SettingsBotHomeModel(
            load: { .init(supported: true, homeID: "abcdefgh1234", targets: []) },
            changeHome: { _ in }
        )
        await model.refresh()
        #expect(model.homeStatus == "Not connected (abcdefgh)")
    }

    @Test func offlineClaimNamesItsComputer() async {
        let model = SettingsBotHomeModel(
            load: { .init(supported: true, homeID: "a", targets: [
                .init(id: "a", label: "Studio", connected: false, supportsHome: true, supportsBot: true, writable: true),
            ]) },
            changeHome: { _ in }
        )
        await model.refresh()
        #expect(model.homeStatus == "Waiting for Studio")
    }
}
