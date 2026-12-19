import Foundation
import Testing
@testable import GoatMobileiOSCore

@Suite("Settings bot client binding")
struct SettingsBotClientBindingTests {
    @Test func unconfiguredProfileModelsAndProactiveFail() async {
        let client: any GoatCoreClientProtocol = UnconfiguredGoatCoreClient()
        await #expect(throws: GoatCoreError.self) { try await client.loadBotProfileSettings(environmentID: "home") }
        await #expect(throws: GoatCoreError.self) { try await client.loadSettingsBotModels(environmentID: "home") }
        await #expect(throws: GoatCoreError.self) { try await client.loadSettingsBotProactive(environmentID: "home") }
        await #expect(throws: GoatCoreError.self) { try await client.resetSettingsBotMemory(environmentID: "home", botID: "main") }
    }

    @Test func previewPersistsProfileAndProactiveChanges() async throws {
        let client = PreviewGoatCoreClient()
        try await client.saveSettingsBotProfile(environmentID: "studio", botID: "main", update: .init(
            name: "Helper", avatarImageURL: nil, colorChanged: true, color: "#5F6672"))
        let profiles = try await client.loadBotProfileSettings(environmentID: "studio")
        #expect(profiles.bots.first?.name == "Helper")
        #expect(profiles.bots.first?.color == "#5F6672")
        var settings = try await client.loadSettingsBotProactive(environmentID: "studio").settings
        settings.morningBriefingTime = "09:15"
        try await client.saveSettingsBotProactive(environmentID: "studio", settings: settings)
        let saved = try await client.loadSettingsBotProactive(environmentID: "studio")
        #expect(saved.settings.morningBriefingTime == "09:15")
    }

    @Test func previewKeepsTokenWriteOnlyAndCanClearIt() async throws {
        let client = PreviewGoatCoreClient()
        try await client.setSettingsBotProactiveDiscordToken(environmentID: "studio", token: "test-value")
        let configured = try await client.loadSettingsBotProactive(environmentID: "studio")
        #expect(configured.discordTokenConfigured)
        try await client.setSettingsBotProactiveDiscordToken(environmentID: "studio", token: nil)
        let cleared = try await client.loadSettingsBotProactive(environmentID: "studio")
        #expect(!cleared.discordTokenConfigured)
    }
}
