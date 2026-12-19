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

    @Test func failedSaveReportsErrorAndLeavesLoadedValues() async {
        let model = SettingsBotProactiveModel(
            load: { .preview(environmentID: "home") },
            save: { _, _ in throw GoatCoreError.coreBindingNotAttached(operation: "save") }
        )
        await model.refresh()
        await model.update { $0.enabled = false }
        #expect(model.snapshot?.settings.enabled == true)
        #expect(model.error != nil)
        #expect(!model.busy)
    }

    @Test func tokenFailureIsReportedWithoutClaimingSuccess() async {
        let model = SettingsBotProactiveModel(
            load: { .preview(environmentID: "home") }, save: { _, _ in },
            token: { _, _ in throw GoatCoreError.coreBindingNotAttached(operation: "token") }
        )
        await model.refresh()
        let saved = await model.setToken("sample")
        #expect(!saved)
        #expect(model.error != nil)
    }
}
