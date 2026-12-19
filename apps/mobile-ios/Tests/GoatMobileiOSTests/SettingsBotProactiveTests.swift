import Foundation
import Testing
@testable import GoatMobileiOSCore

@MainActor
@Suite("Settings proactive bot")
struct SettingsBotProactiveTests {
    @Test func invalidTimeIsRejectedAndValidTimeIsSaved() async {
        var saved: [String] = []
        let model = SettingsBotProactiveModel(
            load: { .preview(environmentID: "home") },
            save: { _, settings in saved.append(settings.morningBriefingTime) }
        )
        await model.refresh()
        await model.saveTime("24:00")
        #expect(saved.isEmpty)
        #expect(model.error != nil)
        await model.saveTime("08:30")
        #expect(saved == ["08:30"])
    }

    @Test func offlineSettingsCannotBeChanged() async {
        var writes = 0
        let model = SettingsBotProactiveModel(
            load: { .preview(environmentID: "home", connected: false) },
            save: { _, _ in writes += 1 }
        )
        await model.refresh()
        await model.saveTime("08:30")
        #expect(writes == 0)
    }
}
