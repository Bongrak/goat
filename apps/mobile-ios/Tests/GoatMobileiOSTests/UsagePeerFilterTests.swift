import Testing
@testable import GoatMobileiOSCore

@Suite @MainActor
struct UsagePeerFilterTests {
    @Test func peersMakeInitialEnvironmentChoiceExclusive() {
        let environments = [
            UsageEnvironmentRecord(id: "a", label: "A", enabled: true, connected: true),
            UsageEnvironmentRecord(id: "b", label: "B", enabled: true, connected: true),
        ]
        let peer = UsagePeer(id: "peer", name: "Peer", viaEnvironmentID: "a", online: true)
        let model = UsageViewModel(initialSnapshot: .init(environments: environments, peers: [peer]))
        model.toggleEnvironment("a")
        #expect(model.selectedEnvironmentIDs == ["a"])
        model.toggleEnvironment("a")
        #expect(model.selectedEnvironmentIDs == ["a"])
        model.toggleEnvironment("b")
        #expect(model.selectedEnvironmentIDs == ["a", "b"])
    }
}
