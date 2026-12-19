import XCTest
@testable import GoatMobileiOSCore

/// Parity P13F-02 (coordinator ruling): a full pair link on this build's own URL scheme (`goat2-native`,
/// `goat2-native-dev`) scanned, pasted or typed in the app is treated like the OS-delivered one: its `pen` value is
/// paired under the Pen channel scheme (RN `penPairingLink.ts:18-34`). A link on another build's scheme stays
/// rejected; Pen schemes are unchanged.
@MainActor
final class PairingAppSchemeTests: XCTestCase {
    private let token = String(repeating: "B", count: 120)

    private func makeVM(identity: GoatAppIdentity, pen: SpyPenPairingService) async -> PairingViewModel {
        let vm = PairingViewModel(
            client: SpyPairingClient(), identity: identity, route: AddEnvironmentRoute(),
            services: PairingServices(
                pen: pen, approvalScan: { _ in .notApprovalQR }, camera: SpyCameraAccess(), clipboard: SpyClipboard(),
                hubStore: SpyHubStore(), isNetworkOffline: { false }
            )
        )
        await vm.load()
        return vm
    }

    func testClassifierRewritesOnlyThisBuildsOwnScheme() {
        let own = PairingInputClassifier.rewritingAppScheme(
            "  \"goat2-native://pair?pen=\(token)\"", appScheme: "goat2-native", currentChannel: .release
        )
        XCTAssertEqual(own, "  \"goat2://pair?pen=\(token)\"")
        XCTAssertEqual(
            PairingInputClassifier.rewritingAppScheme("GOAT2-NATIVE-DEV://pair?pen=\(token)", appScheme: "goat2-native-dev", currentChannel: .dev),
            "goat2-dev://pair?pen=\(token)"
        )
        let other = "goat2-native-dev://pair?pen=\(token)"
        XCTAssertEqual(PairingInputClassifier.rewritingAppScheme(other, appScheme: "goat2-native", currentChannel: .release), other,
                       "another build's scheme is left as is")
        XCTAssertEqual(PairingInputClassifier.rewritingAppScheme("xgoat2-native://pair?pen=\(token)", appScheme: "goat2-native",
                                                                 currentChannel: .release), "xgoat2-native://pair?pen=\(token)")
        let pen = "goat2://pair?pen=\(token)"
        XCTAssertEqual(PairingInputClassifier.rewritingAppScheme(pen, appScheme: "goat2", currentChannel: .release), pen)
    }

    func testOwnSchemeLinkPairsFromScanPasteAndBothFields() async {
        let variants: [(GoatAppIdentity, String)] = [(.preview, "goat2"), (.dev, "goat2-dev")]
        for (identity, penScheme) in variants {
            let link = "\(identity.urlScheme)://pair?pen=\(token)"
            let expected = "\(penScheme)://pair?pen=\(token)"

            let scanPen = SpyPenPairingService()
            let scan = await makeVM(identity: identity, pen: scanPen)
            await scan.handleScan(link)
            await scan.activePenTask?.value
            XCTAssertEqual(scanPen.pairCalls, [expected], "scan \(identity.urlScheme)")

            let fieldPen = SpyPenPairingService()
            let field = await makeVM(identity: identity, pen: fieldPen)
            field.penLinkChanged(link)
            await field.activePenTask?.value
            XCTAssertEqual(fieldPen.pairCalls, [expected], "Pen link field \(identity.urlScheme)")

            let addressPen = SpyPenPairingService()
            let address = await makeVM(identity: identity, pen: addressPen)
            address.hostChanged(link)
            await address.activePenTask?.value
            XCTAssertEqual(addressPen.pairCalls, [expected], "Address field \(identity.urlScheme)")
        }
    }

    func testAnotherBuildsSchemeStaysRejected() async {
        let pen = SpyPenPairingService()
        let vm = await makeVM(identity: .preview, pen: pen)
        await vm.handleScan("goat2-native-dev://pair?pen=\(token)")
        XCTAssertNotNil(vm.penError, "the scan shows Not a GOAT pairing code")
        vm.penLinkChanged("goat2-native-dev://pair?pen=\(token)")
        vm.hostChanged("goat2-native-dev://pair?pen=\(token)")
        await vm.activePenTask?.value
        XCTAssertEqual(pen.pairCalls, [])
    }
}
