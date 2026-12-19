import Testing
@testable import GoatMobileiOSCore

@MainActor
private final class NoMachines: SettingsMachinesClienting {
    func loadMachines() async throws -> [SettingsMachineRecord] { [SettingsMachineRecord(id: "studio", label: "Mac Studio", status: .online)] }
    func removeMachine(id: String) async throws {}
    func reconnectMachine(id: String) async throws -> SettingsMachineRecord { SettingsMachineRecord(id: id, label: id, status: .online) }
}

@MainActor
private final class OpenedPairingRoutes {
    var requests: [SettingsRouteRequest] = []
}

/// Pass 4 P4S2-02 and the hide-until-registered rule: Machines' pairing controls open Add Environment
/// (SettingsEnvironmentNew) with RN's intent (connectHubIntent.ts:21-66), and are hidden while that screen is not
/// registered instead of opening another screen in its place.
@MainActor
@Suite("Machines pairing controls")
struct SettingsMachinesPairingTests {
    private func model(canOpen: @escaping @MainActor (SettingsRouteName) -> Bool, opened: @escaping @MainActor (SettingsRouteRequest) -> Void = { _ in })
        -> SettingsMachinesViewModel {
        SettingsMachinesViewModel(client: NoMachines(), canOpen: canOpen, onOpen: opened)
    }

    @Test func pairingControlsAreHiddenWhileAddEnvironmentIsNotRegistered() async {
        let view = model { $0 != .settingsEnvironmentNew }
        await view.load()
        #expect(!view.showsPairing)
        #expect(!view.showsAdvanced)
    }

    @Test func pairingControlsCarryTheirIntentOnceAddEnvironmentIsRegistered() async {
        let opened = OpenedPairingRoutes()
        let view = model(canOpen: { _ in true }, opened: { opened.requests.append($0) })
        await view.load()
        #expect(view.showsPairing)
        #expect(view.showsAdvanced)
        view.openPairing()
        view.openAddAnother()
        #expect(opened.requests == [
            SettingsRouteRequest(.settingsEnvironmentNew, params: ["intent": "change-hub", "replaceEnvironmentId": "studio"]),
            SettingsRouteRequest(.settingsEnvironmentNew, params: ["intent": "add-server"]),
        ])
    }
}
