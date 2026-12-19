import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

/// A thread linked from inside a thread (side chat, a parent, a thread chip): RN `linkedThreadStep`
/// (`lib/android-workspace-navigation.ts:24-57`, `useOpenLinkedThread.ts:20-34`) stays on the thread when it is already
/// open, goes back when it is the page right below, and pushes it otherwise, so Back returns to the thread the link was in.
@MainActor
final class S1LinkedThreadTests: XCTestCase {
    private let main = GoatThreadRef(environmentId: "mac-studio", threadId: "thr-main")
    private let side = GoatThreadRef(environmentId: "mac-studio", threadId: "thr-side")

    private func navigator() -> GoatNavigator {
        let navigator = GoatNavigator(
            registry: GoatDestinationRegistry(), effects: .none,
            onUnregisteredRoute: { XCTFail("Unregistered route \($0.name.rawValue)") }
        )
        navigator.registry.register(.thread) { _ in Text("Thread") }
        return navigator
    }

    func testALinkToTheThreadBelowGoesBack() {
        let navigator = navigator()
        navigator.path = [.thread(.existing(main)), .thread(.existing(side))]
        navigator.openLinkedThread(main)
        XCTAssertEqual(navigator.path, [.thread(.existing(main))], "Back to the main thread, not a third card")
    }

    func testALinkToTheOpenThreadStays() {
        let navigator = navigator()
        navigator.path = [.thread(.existing(main))]
        navigator.openLinkedThread(main)
        XCTAssertEqual(navigator.path, [.thread(.existing(main))])
    }

    func testAnyOtherLinkPushes() {
        let navigator = navigator()
        navigator.path = [.thread(.existing(main))]
        navigator.openLinkedThread(side)
        XCTAssertEqual(navigator.path, [.thread(.existing(main)), .thread(.existing(side))])
        let other = GoatThreadRef(environmentId: "mac-studio", threadId: "thr-other")
        navigator.openLinkedThread(other)
        XCTAssertEqual(navigator.path.last, .thread(.existing(other)))
        XCTAssertEqual(navigator.path.count, 3)
    }

    /// Keeper walk (iPhone 17e): Back from a thread with the keyboard up left the keyboard over the next screen, which
    /// hid its composer until a tap closed it. RN unmounts the popped screen's text input, so its keyboard goes with it.
    func testBackDismissesTheKeyboard() {
        var dismissals = 0
        let navigator = GoatNavigator(
            registry: GoatDestinationRegistry(),
            effects: GoatNavigatorEffects(dismissKeyboard: { dismissals += 1 }, selectionHaptic: {}),
            onUnregisteredRoute: { XCTFail("Unregistered route \($0.name.rawValue)") }
        )
        navigator.registry.register(.thread) { _ in Text("Thread") }
        navigator.path = [.thread(.existing(main)), .thread(.existing(side))]
        let before = dismissals
        navigator.path.removeLast()
        XCTAssertEqual(dismissals, before + 1, "The stack's own Back")
        navigator.openLinkedThread(side)
        navigator.goBack()
        XCTAssertEqual(dismissals, before + 2, "The navigator's Back")
    }
}
