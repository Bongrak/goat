import Foundation
import Testing
@testable import GoatMobileiOSCore

@Suite("Settings channel presentation")
struct SettingsChannelPresentationTests {
    @Test func linkCommandsMatchPlatformAndMode() {
        #expect(SettingsChannelPresentation.linkCommand(code: " XYZ ", platform: .telegram, mode: "byob") == "/start XYZ")
        #expect(SettingsChannelPresentation.linkCommand(code: "XYZ", platform: .discord, mode: "oauthManaged") == "/link XYZ")
        #expect(SettingsChannelPresentation.linkCommand(code: "XYZ", platform: .slack, mode: "byob") == "link XYZ")
    }
    @Test func addingConnectionsChangesPlatformCallToAction() {
        #expect(SettingsChannelPresentation.connectLabel(.slack, count: 0) == "Connect Slack Workspace")
        #expect(SettingsChannelPresentation.connectLabel(.slack, count: 1) == "Add Slack Workspace")
    }
}

extension SettingsChannelPresentationTests {
    @Test func channelHostErrorsRedactCredentialShapes() {
        let raw = "bot_token=fixture-value and " + "xoxb-" + "fixture-token"
        let safe = SettingsChannelPresentation.redact(raw)
        #expect(!safe.contains("fixture-value"))
        #expect(!safe.contains("fixture-token"))
        #expect(safe.contains("[redacted]"))
    }
}
