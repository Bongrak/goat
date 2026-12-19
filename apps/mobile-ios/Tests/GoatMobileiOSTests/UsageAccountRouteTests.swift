import Foundation
import Testing
@testable import GoatMobileiOSCore

@Suite @MainActor
struct UsageAccountRouteTests {
    @Test func accountRequestCarriesSelectedWindowAndEnvironmentScope() {
        let account = UsageLimitAccount(id: "account", provider: .codex, name: "Codex",
            windows: [.init(id: "week", label: "Week", usedPercent: 30, kind: "rolling")])
        let request = usageAccountRequest(account: account, environmentIDs: ["a", "b"], canOpen: true)
        #expect(request == SettingsRouteRequest(.settingsUsageAccount, params: [
            "accountKey": "account", "windowId": "week", "windowKind": "rolling", "environmentIds": "a,b",
        ]))
        #expect(usageAccountRequest(account: account, environmentIDs: nil, canOpen: false) == nil)
    }

    @Test func accountDetailUsesSelectedEnvironmentsAndWindow() {
        let account = UsageLimitAccount(id: "account", provider: .codex, name: "Codex",
            windows: [.init(id: "week", label: "Week", usedPercent: 30, kind: "rolling")])
        let snapshot = UsageSnapshot(environments: [
            .init(id: "a", label: "A", enabled: true, connected: true, limits: [account]),
        ])
        let model = UsageAccountViewModel(request: .init(.settingsUsageAccount, params: [
            "accountKey": "account", "windowId": "week", "windowKind": "rolling", "environmentIds": "a",
        ]), initialSnapshot: snapshot)
        #expect(model.account == account)
        #expect(model.window?.id == "week")
        let missing = UsageAccountViewModel(request: .init(.settingsUsageAccount, params: [
            "accountKey": "account", "environmentIds": "b",
        ]), initialSnapshot: snapshot)
        #expect(missing.account == nil)
    }
}
