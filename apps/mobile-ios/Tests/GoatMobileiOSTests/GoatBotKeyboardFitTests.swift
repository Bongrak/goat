import SwiftUI
import XCTest
@testable import GoatMobileiOSCore
#if canImport(AppKit)
import AppKit
#endif

/// Walk 3: with the keyboard up an iPhone leaves about 440 pt above it. The GOAT Bot screen must fit there with its
/// composer, or SwiftUI shifts the whole screen up and the keyboard covers the composer and the / tray.
@MainActor
final class GoatBotKeyboardFitTests: XCTestCase {
    #if canImport(AppKit)
    private func fittingHeight(_ viewModel: GoatBotFullViewModel, in height: CGFloat) -> CGFloat {
        let host = NSHostingController(rootView: GoatBotChatView(viewModel: viewModel).environment(\.goatPalette, .light))
        return host.sizeThatFits(in: CGSize(width: 390, height: height)).height
    }
    #endif

    /// The demo main chat (header, chat tabs, briefing, an approval, composer) fits above the keyboard.
    func testTheChatFitsAboveTheKeyboard() async throws {
        #if canImport(AppKit)
        let viewModel = await GoatBotFullTestHarness.loaded(ScriptedGoatBotService())
        XCTAssertNotNil(viewModel.briefing)
        XCTAssertFalse(viewModel.approvals.isEmpty)
        for height: CGFloat in [440, 300, 200] {
            XCTAssertLessThanOrEqual(fittingHeight(viewModel, in: height), height, "fits in \(Int(height)) pt")
        }
        XCTAssertEqual(fittingHeight(viewModel, in: 844), 844)
        #else
        throw XCTSkip("Measures with NSHostingController")
        #endif
    }
}
