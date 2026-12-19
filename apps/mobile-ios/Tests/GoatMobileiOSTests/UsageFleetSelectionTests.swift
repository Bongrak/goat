import Testing
@testable import GoatMobileiOSCore

@Suite @MainActor
struct UsageFleetSelectionTests {
    @Test func selectingPeerClearsEnvironmentFilterAndOpensTokens() {
        let environment = UsageEnvironmentRecord(id: "a", label: "A", enabled: true, connected: true)
        let peer = UsagePeer(id: "peer", name: "Peer", viaEnvironmentID: "a", online: true)
        let model = UsageViewModel(initialSnapshot: .init(environments: [environment], peers: [peer]))
        model.toggleEnvironment("a")
        model.selectFleetPeer(peer)
        #expect(model.selectedEnvironmentIDs == nil)
        #expect(model.selectedPeer == peer)
        #expect(model.tab == .usage)
    }
}
