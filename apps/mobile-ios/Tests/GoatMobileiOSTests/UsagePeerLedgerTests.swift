import Testing
@testable import GoatMobileiOSCore

@Suite @MainActor
struct UsagePeerLedgerTests {
    @Test func machineTotalsAloneAreNotACompleteLedger() {
        let peer = UsagePeer(id: "p", name: "Studio", viaEnvironmentID: "a", online: true)
        let model = UsageViewModel(initialSnapshot: .init(peers: [peer], fleetLedgerMachines: [
            .init(id: "p", name: "Studio", status: .reporting, totals: .init(totalTokens: 12))
        ]))
        model.selectPeer(peer)
        #expect(model.tokensPhase == .message("Studio didn't answer. It may be offline or asleep."))
    }
}

