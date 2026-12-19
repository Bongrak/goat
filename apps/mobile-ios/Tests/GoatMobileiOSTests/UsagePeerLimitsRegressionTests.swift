import Testing
@testable import GoatMobileiOSCore

@Suite @MainActor
struct UsagePeerLimitsRegressionTests {
    @Test func missingOnlinePeerReadingUsesNativeCopy() {
        let peer = UsagePeer(id: "p", name: "Studio", viaEnvironmentID: "a", online: true)
        let model = UsageViewModel(initialSnapshot: .init(peers: [peer]))
        model.selectPeer(peer)
        #expect(model.limitsMessage == "No reading")
    }
}
