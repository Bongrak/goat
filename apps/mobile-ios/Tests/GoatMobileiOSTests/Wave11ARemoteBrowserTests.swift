import CoreGraphics
import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// Wave 11A native remote browser: view-model, service fixture and safety tests. Parity tables for the
/// coordinate mapper, address parser and gesture interpreter live in Wave11AParityTests below (derived
/// independently from the RN source on origin/goat2).
@MainActor
final class Wave11ARemoteBrowserTests: XCTestCase {
    private func makeViewModel(
        service: PreviewRemoteBrowserService = PreviewRemoteBrowserService()
    ) -> (RemoteBrowserViewModel, PreviewRemoteBrowserService) {
        let viewModel = RemoteBrowserViewModel(
            service: service,
            threadId: "thr-remote-browser",
            sleep: { _ in await Task.yield() }
        )
        return (viewModel, service)
    }

    private func waitUntil(
        _ message: String = "condition",
        timeout: TimeInterval = 2,
        _ condition: () async -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTFail("Timed out waiting for \(message)")
    }

    private func loadLive(_ viewModel: RemoteBrowserViewModel) async throws {
        await viewModel.load()
        try await waitUntil("first frame") { viewModel.frame != nil }
    }

    private let container = CGSize(width: 390, height: 300)

    // MARK: Load, tabs, frames

    func testLoadSortsAgentTabsFirstAndShowsOnlyBrowserNumbers() async throws {
        let (viewModel, _) = makeViewModel()
        try await loadLive(viewModel)
        XCTAssertEqual(viewModel.loadState, .live)
        XCTAssertEqual(viewModel.tabs.map(\.owner), [.agent, .agent, .person])
        XCTAssertEqual(viewModel.activeTabId, viewModel.tabs.first?.id)
        XCTAssertEqual(viewModel.tabs.indices.map { viewModel.tabLabel(at: $0) }, ["Browser 1", "Browser 2", "Browser 3"])
        XCTAssertNotNil(viewModel.frameImage, "fixture JPEG must decode")
        XCTAssertTrue(viewModel.addressDraft.isEmpty, "address never mirrors the page URL (Rule 6)")
    }

    func testFramesAreMonotonicWithinOneSubscription() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        let tab = try XCTUnwrap(viewModel.activeTabId)
        let first = try XCTUnwrap(viewModel.frame?.seq)
        await service.pushFrame(tabId: tab, seq: first + 5)
        try await waitUntil("newer frame") { viewModel.frame?.seq == first + 5 }
        await service.pushFrame(tabId: tab, seq: first + 2)
        await service.pushFrame(tabId: tab, seq: first + 6)
        try await waitUntil("frame after stale") { viewModel.frame?.seq == first + 6 }
        XCTAssertEqual(viewModel.droppedStaleFrameCount, 1)
    }

    func testTabSwitchClearsFrameInSameUpdateAndIgnoresOldSubscription() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        let oldTab = try XCTUnwrap(viewModel.activeTabId)
        let newTab = viewModel.tabs[1].id
        viewModel.selectTab(newTab)
        XCTAssertNil(viewModel.frame, "no 1-frame flash of the previous tab")
        XCTAssertEqual(viewModel.activeTabId, newTab)
        await service.pushFrame(tabId: oldTab, seq: 999)
        try await waitUntil("new tab frame") { viewModel.frame?.tabId == newTab }
        XCTAssertNotEqual(viewModel.frame?.seq, 999)
        XCTAssertEqual(viewModel.frame?.tabId, newTab)
    }

    func testDisconnectedStreamShowsReconnectStateAndRetryRecovers() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        let tab = try XCTUnwrap(viewModel.activeTabId)
        await service.pushUnavailable(tabId: tab, reason: "disconnected")
        try await waitUntil("disconnected") { viewModel.unavailableReason == .disconnected }
        XCTAssertNil(viewModel.frame)
        XCTAssertEqual(viewModel.unavailableReason?.message, "Browser viewer stopped. Reconnect to try again.")
        XCTAssertTrue(viewModel.unavailableReason?.offersReconnect ?? false)
        await viewModel.retry()
        try await waitUntil("frame after retry") { viewModel.frame != nil }
        XCTAssertNil(viewModel.unavailableReason)
    }

    func testLoadFailureOffersRetry() async throws {
        let service = PreviewRemoteBrowserService()
        await service.setOffline(true)
        let (viewModel, _) = makeViewModel(service: service)
        await viewModel.load()
        XCTAssertEqual(viewModel.loadState, .failed("Machine is not connected."))
        await service.setOffline(false)
        await viewModel.retry()
        try await waitUntil("live after retry") { viewModel.frame != nil }
    }

    // MARK: Control lease gate

    func testClicksAreBlockedWithoutControlLease() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        XCTAssertFalse(viewModel.hasControlLease)
        XCTAssertFalse(viewModel.handle(.click(x: 195, y: 150, clickCount: 1), containerSize: container))
        viewModel.goBack()
        viewModel.reload()
        viewModel.textDraft = "hello"
        viewModel.sendText()
        try await Task.sleep(nanoseconds: 50_000_000)
        let inputs = await service.recordedInputs()
        XCTAssertTrue(inputs.isEmpty, "nothing reaches the host without a lease: \(inputs)")
        XCTAssertEqual(viewModel.blockedActionCount, 4)
    }

    func testTakeControlThenTapSendsLeftDownUpInViewportPixels() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        let granted = await viewModel.takeControl()
        XCTAssertTrue(granted)
        XCTAssertTrue(viewModel.hasControlLease)
        let frame = try XCTUnwrap(viewModel.frame)
        let rect = try XCTUnwrap(RemoteBrowserCoordinateMapper.contentRect(
            containerWidth: container.width, containerHeight: container.height,
            mediaWidth: Double(frame.width), mediaHeight: Double(frame.height)
        ))
        XCTAssertTrue(viewModel.handle(
            .click(x: rect.x + rect.width / 2, y: rect.y + rect.height / 2, clickCount: 1),
            containerSize: container
        ))
        try await waitUntil("two inputs") { await service.recordedInputs().count == 2 }
        let viewportWidth = viewModel.control?.viewportWidth ?? frame.viewportWidth ?? frame.width
        let viewportHeight = viewModel.control?.viewportHeight ?? frame.viewportHeight ?? frame.height
        let expectedX = Int((Double(viewportWidth) / 2 + 0.5).rounded(.down))
        let expectedY = Int((Double(viewportHeight) / 2 + 0.5).rounded(.down))
        let events = await service.recordedInputs().map(\.event)
        XCTAssertEqual(events, [
            .mouse(action: .down, x: expectedX, y: expectedY, button: .left, buttons: 1, clickCount: 1, modifiers: 0),
            .mouse(action: .up, x: expectedX, y: expectedY, button: .left, buttons: 0, clickCount: 1, modifiers: 0),
        ])
        XCTAssertEqual(viewModel.lastDispatchedActionSeq, 2)
    }

    func testDoubleClickAndScrollMapToWireEvents() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        XCTAssertTrue(viewModel.handle(.click(x: 100, y: 100, clickCount: 2), containerSize: container))
        XCTAssertTrue(viewModel.handle(.scroll(x: 100, y: 100, deltaX: 0, deltaY: 10), containerSize: container))
        try await waitUntil("three inputs") { await service.recordedInputs().count == 3 }
        let events = await service.recordedInputs().map(\.event)
        guard case .mouse(.down, _, _, .left, 1, 2, 0) = events[0] else { return XCTFail("double click down: \(events[0])") }
        guard case .mouse(.up, _, _, .left, 0, 2, 0) = events[1] else { return XCTFail("double click up: \(events[1])") }
        guard case let .wheel(_, _, deltaX, deltaY, 0) = events[2] else { return XCTFail("wheel: \(events[2])") }
        XCTAssertEqual(deltaX, 0)
        XCTAssertGreaterThan(deltaY, 10, "finger points scale up to remote CSS pixels")
    }

    func testAgentTakingControlBackRevokesTheLeaseImmediately() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        let tab = try XCTUnwrap(viewModel.activeTabId)
        await service.setController(tabId: tab, controller: .agent)
        try await waitUntil("agent control") { viewModel.control?.controller == .agent }
        XCTAssertFalse(viewModel.hasControlLease)
        XCTAssertFalse(viewModel.handle(.click(x: 10, y: 10, clickCount: 1), containerSize: container))
    }

    func testAnotherViewerBlocksTakeControlWithNotice() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        let tab = try XCTUnwrap(viewModel.activeTabId)
        await service.setController(tabId: tab, controller: .anotherViewer)
        try await waitUntil("another viewer") { viewModel.control?.controller == .anotherViewer }
        XCTAssertFalse(viewModel.canTakeControl)
        XCTAssertEqual(viewModel.statusNotice, "Another viewer is in control.")
    }

    func testInputQueuedBeforeTabSwitchIsDroppedAtSendTime() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        await service.setPausesInput(true)
        _ = viewModel.handle(.click(x: 50, y: 50, clickCount: 1), containerSize: container)
        try await waitUntil("first input paused") { await service.pausedInputCount() == 1 }
        viewModel.selectTab(viewModel.tabs[1].id)
        await service.setPausesInput(false)
        await service.resumeInputs()
        try await Task.sleep(nanoseconds: 50_000_000)
        let events = await service.recordedInputs().map(\.event)
        XCTAssertEqual(events.count, 1, "the queued mouse-up after the switch never reaches the host: \(events)")
    }

    // MARK: Stop

    func testEmergencyStopLatchesInputOffKeepsPageAndReleasesLease() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        await viewModel.emergencyStop()
        XCTAssertFalse(viewModel.hasControlLease)
        XCTAssertNotNil(viewModel.frame, "a stopped browser keeps showing its page")
        XCTAssertNil(viewModel.unavailableReason)
        XCTAssertEqual(viewModel.browserStoppedNotice, "Browser control stopped. The conversation keeps going. Resume on desktop.")
        let stops = await service.stopReasons()
        XCTAssertEqual(stops, ["Browser control stop requested from mobile live view"])
        try await waitUntil("release sent") { await service.releaseCount() >= 1 }
        XCTAssertFalse(viewModel.handle(.click(x: 20, y: 20, clickCount: 1), containerSize: container), "late tap after stop")
        let afterStop = await service.recordedInputs()
        XCTAssertTrue(afterStop.isEmpty)
        let retaken = await viewModel.takeControl()
        XCTAssertTrue(retaken, "a later take re-opens control")
        XCTAssertTrue(viewModel.hasControlLease)
        XCTAssertNil(viewModel.browserStoppedNotice)
    }

    func testStopFailureSurfacesErrorAndStillBlocksInput() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        await service.setFailsStop(true)
        await viewModel.emergencyStop()
        XCTAssertEqual(viewModel.errorMessage, "Could not stop browser control.")
        XCTAssertFalse(viewModel.hasControlLease)
    }

    func testFailedReleaseBlocksNextTakeUntilReconciled() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        await service.setReleaseFailures(1)
        let released = await viewModel.releaseControl()
        XCTAssertFalse(released)
        XCTAssertEqual(viewModel.errorMessage, "Could not release control.")
        try await waitUntil("background reconcile") { viewModel.pendingReleaseCount == 0 }
        let retaken = await viewModel.takeControl()
        XCTAssertTrue(retaken)
    }

    // MARK: Navigation

    func testNavigateNormalizesAndRefusesUnsupportedSchemes() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        viewModel.addressDraft = "javascript:alert(1)"
        await viewModel.navigate()
        XCTAssertEqual(viewModel.addressError, "Enter an http or https URL.")
        viewModel.addressDraft = "  Example.com/path?q=1  "
        await viewModel.navigate()
        XCTAssertNil(viewModel.addressError)
        XCTAssertEqual(viewModel.addressDraft, "https://example.com/path?q=1")
        let urls = await service.navigations().map(\.url)
        XCTAssertEqual(urls, ["https://example.com/path?q=1"])
    }

    func testNavigateWithoutLeaseIsRefusedLocally() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        viewModel.addressDraft = "example.com"
        await viewModel.navigate()
        let navigations = await service.navigations()
        XCTAssertTrue(navigations.isEmpty)
    }

    func testStaleNavigationReplyIsDroppedAfterTabSwitch() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        await service.setPausesNavigation(true, openInNewTab: true)
        viewModel.addressDraft = "example.com"
        let pending = Task { await viewModel.navigate() }
        try await waitUntil("navigation in flight") { await service.pausedNavigationCount() == 1 }
        let switched = viewModel.tabs[2].id
        viewModel.selectTab(switched)
        await service.resumeNavigations()
        await pending.value
        XCTAssertEqual(viewModel.activeTabId, switched, "a stale reply never moves the screen to its new tab")
        XCTAssertNil(viewModel.errorMessage)
    }

    func testNavigationReplyOnNewTabIsFollowed() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        await service.setPausesNavigation(false, openInNewTab: true)
        viewModel.addressDraft = "example.org"
        await viewModel.navigate()
        let opened = await service.lastOpenedTabId()
        XCTAssertNotNil(opened)
        XCTAssertEqual(viewModel.activeTabId, opened)
    }

    func testBackForwardReloadSendHistoryEventsWhileInControl() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        viewModel.goBack()
        viewModel.goForward()
        viewModel.reload()
        viewModel.textDraft = "héllo"
        viewModel.sendText()
        try await waitUntil("four inputs") { await service.recordedInputs().count == 4 }
        let events = await service.recordedInputs().map(\.event)
        XCTAssertEqual(events, [
            .history(.back), .history(.forward), .reload(ignoreCache: nil), .text("héllo"),
        ])
        XCTAssertEqual(viewModel.textDraft, "")
    }

    func testOverlongTextIsRefusedNotSplit() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        viewModel.textDraft = String(repeating: "a", count: 10_001)
        viewModel.sendText()
        try await Task.sleep(nanoseconds: 30_000_000)
        let inputs = await service.recordedInputs()
        XCTAssertTrue(inputs.isEmpty)
        XCTAssertEqual(viewModel.errorMessage, "This text is too long to send.")
    }

    // MARK: Tabs

    func testTabMenuAppearsOnlyWithTwoOrMoreTabsAndSwitches() async throws {
        let single = PreviewRemoteBrowserService(tabs: [RemoteBrowserTab(id: "tab-a", owner: .agent)])
        let (lonely, _) = makeViewModel(service: single)
        try await loadLive(lonely)
        XCTAssertFalse(lonely.showsTabMenu)
        let (viewModel, _) = makeViewModel()
        try await loadLive(viewModel)
        XCTAssertTrue(viewModel.showsTabMenu)
        let target = viewModel.tabs[2].id
        viewModel.selectTab(target)
        try await waitUntil("switched frame") { viewModel.frame?.tabId == target }
        XCTAssertEqual(viewModel.activeTabId, target)
    }

    func testClosedActiveTabFallsBackToFirstRemainingTab() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        let closing = viewModel.tabs[1].id
        viewModel.selectTab(closing)
        await service.hostClosedTab(closing)
        try await waitUntil("fallback") { viewModel.activeTabId == viewModel.tabs.first?.id && viewModel.tabs.count == 2 }
        try await waitUntil("fallback frame") { viewModel.frame?.tabId == viewModel.tabs.first?.id }
    }

    func testHostWithoutLiveControlHidesAddressAndExplains() async throws {
        let service = PreviewRemoteBrowserService(capabilities: RemoteBrowserCapabilities(wire: ["browser_preview_frames"]))
        let (viewModel, _) = makeViewModel(service: service)
        try await loadLive(viewModel)
        XCTAssertFalse(viewModel.showsAddressBar)
        XCTAssertFalse(viewModel.canTakeControl)
        XCTAssertEqual(viewModel.statusNotice, "Live control is not enabled on this host.")
        let granted = await viewModel.takeControl()
        XCTAssertFalse(granted)
    }

    // MARK: Privacy curtain (fail closed)

    func testPrivacyCurtainHidesFrameAndBlocksInputUntilClear() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        let tab = try XCTUnwrap(viewModel.activeTabId)
        await service.pushUnavailable(tabId: tab, reason: "private")
        try await waitUntil("curtain") { viewModel.unavailableReason == .privacyCurtain }
        XCTAssertNil(viewModel.frame)
        XCTAssertNil(viewModel.frameImage)
        XCTAssertEqual(viewModel.unavailableReason?.message, "Hidden for privacy while sensitive content is on screen.")
        XCTAssertFalse(viewModel.hasControlLease)
        XCTAssertFalse(viewModel.handle(.click(x: 10, y: 10, clickCount: 1), containerSize: container))
        viewModel.textDraft = "secret"
        viewModel.sendText()
        try await Task.sleep(nanoseconds: 30_000_000)
        let inputs = await service.recordedInputs()
        XCTAssertTrue(inputs.isEmpty)
        await service.pushFrame(tabId: tab, seq: 10_000)
        try await waitUntil("clear") { viewModel.frame != nil }
        XCTAssertNil(viewModel.unavailableReason)
        XCTAssertTrue(viewModel.hasControlLease)
    }

    func testBackgroundingStopsStreamReleasesLeaseAndBlocksInput() async throws {
        let (viewModel, service) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        viewModel.setForeground(false)
        XCTAssertNil(viewModel.frame)
        XCTAssertFalse(viewModel.hasControlLease)
        try await waitUntil("release on background") { await service.releaseCount() >= 1 }
        viewModel.setForeground(true)
        try await waitUntil("frame on foreground") { viewModel.frame != nil }
    }

    // MARK: Unavailable copy, redaction, wire limits

    func testUnavailableReasonsUseRNBrowserCopy() {
        let expected: [(String, String)] = [
            ("private", "Hidden for privacy while sensitive content is on screen."),
            ("person_in_control", "A person is in control"),
            ("stopped", "Live view stopped."),
            ("windowGone", "This tab was closed."),
            ("windowUnknown", "Waiting for browser tab..."),
            ("host_unsupported", "Live browser view is not enabled on this host."),
            ("remote_unsupported", "Update the paired host to view live frames from remote machines."),
            ("not_authorized", "This device does not have permission to view live frames."),
            ("live_access_off", "This machine does not share its browser tabs with other devices."),
            ("live_access_view_only", "View only. This machine lets other devices watch its browser tabs but not control them."),
            ("live_access_revoked", "Live access on this machine changed. Open the live view again."),
            ("disconnected", "Browser viewer stopped. Reconnect to try again."),
            ("captureFailed", "Browser viewer could not load. Reconnect to try again."),
        ]
        for (wire, message) in expected {
            XCTAssertEqual(RemoteBrowserUnavailableReason(wireReason: wire).message, message, wire)
        }
    }

    func testRedactorStripsQueryFragmentUserinfoAndTokens() {
        let line = RemoteBrowserRedactor.redact(
            "navigate https://user:pw@Example.com/account/42?session=abc#frag failed Bearer eyJhbGciOiJIUzI1NiJ9.payload token=s3cr3tValue"
        )
        XCTAssertFalse(line.contains("user:pw"))
        XCTAssertFalse(line.contains("session=abc"))
        XCTAssertFalse(line.contains("/account/42"))
        XCTAssertFalse(line.contains("eyJhbGci"))
        XCTAssertFalse(line.contains("s3cr3tValue"))
        XCTAssertTrue(line.contains("https://example.com/"))
    }

    func testDiagnosticsNeverHoldRawURLsOrTypedText() async throws {
        let (viewModel, _) = makeViewModel()
        try await loadLive(viewModel)
        _ = await viewModel.takeControl()
        viewModel.addressDraft = "https://bank.example.com/login?token=abcdef123456"
        await viewModel.navigate()
        viewModel.textDraft = "hunter2-password"
        viewModel.sendText()
        try await Task.sleep(nanoseconds: 30_000_000)
        let joined = viewModel.diagnostics.joined(separator: "\n")
        XCTAssertFalse(joined.contains("token=abcdef123456"))
        XCTAssertFalse(joined.contains("/login"))
        XCTAssertFalse(joined.contains("hunter2"))
        XCTAssertLessThanOrEqual(viewModel.diagnostics.count, RemoteBrowserViewModel.diagnosticsLimit)
    }

    func testInputFactoryClampsToWireRanges() {
        XCTAssertEqual(
            RemoteBrowserInputFactory.wheel(at: RemoteBrowserViewportPoint(x: 20_000, y: -5), deltaX: 90_000.4, deltaY: -0.4),
            .wheel(x: 16_384, y: 0, deltaX: 32_768, deltaY: 0, modifiers: 0)
        )
        XCTAssertNil(RemoteBrowserInputFactory.wheel(at: RemoteBrowserViewportPoint(x: 1, y: 1), deltaX: 0.2, deltaY: -0.3))
        XCTAssertEqual(RemoteBrowserInputFactory.text(""), .failure(.empty))
        XCTAssertEqual(RemoteBrowserInputFactory.text(String(repeating: "é", count: 10_000)), .success(.text(String(repeating: "é", count: 10_000))))
        XCTAssertEqual(RemoteBrowserInputFactory.text(String(repeating: "é", count: 10_001)), .failure(.tooLong))
    }

    func testControllerNormalizationMatchesRN() {
        XCTAssertEqual(RemoteBrowserController(wire: "you"), .you)
        XCTAssertEqual(RemoteBrowserController(wire: "agent"), .agent)
        XCTAssertEqual(RemoteBrowserController(wire: "another-viewer"), .anotherViewer)
        XCTAssertEqual(RemoteBrowserController(wire: "anotherViewer"), .anotherViewer)
        XCTAssertEqual(RemoteBrowserController(wire: nil), .none)
        XCTAssertEqual(RemoteBrowserController(wire: "someone"), .none)
    }

    func testAgentCursorOverlayFollowsContainRect() {
        let point = RemoteBrowserCoordinateMapper.overlayPosition(
            RemoteBrowserNormalizedPoint(x: 0.5, y: 1),
            containerWidth: 400, containerHeight: 400,
            frameWidth: 800, frameHeight: 400
        )
        XCTAssertEqual(point, CGPoint(x: 200, y: 300))
    }
}

// MARK: - Parity tables (written independently from the RN source by a separate test author)
/// Parity with origin/goat2 e9ddb6dbec39471d57c63e11080bc458ea857f01.
/// Coordinates are containImageRect and mapLiveViewTouchToPoint.
/// Addresses are parseLiveViewAddress plus normalizePreviewUrl.
/// Gestures are the touch pan and click path in preview-stream.browser.ts.
/// Aspect-fit only. The interpreter has no long-press intent.
final class Wave11AParityTests: XCTestCase {
    // MARK: - Shipped touch vectors

    func testShippedCenterTouchMapsToHalfTheViewport() {
        // BrowserPreviewRouteScreen.goat2.test.tsx:486
        // liveViewCoords.ts:79-90. No frame, so the media is the 1280x800 viewport.
        // Container 200x100 is wider than 1.6, so the frame is pillarboxed to (20, 0, 160, 100).
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 200, containerHeight: 100, mediaWidth: 1280, mediaHeight: 800
            ),
            RemoteBrowserRect(x: 20, y: 0, width: 160, height: 100)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 100, locationY: 50,
                containerWidth: 200, containerHeight: 100,
                viewportWidth: 1280, viewportHeight: 800,
                frameWidth: nil, frameHeight: nil
            ),
            RemoteBrowserViewportPoint(x: 640, y: 400)
        )
    }

    func testShippedOutsideTouchClampsToViewportEdges() {
        // BrowserPreviewRouteScreen.goat2.test.tsx:487
        // liveViewCoords.ts:85-89 clamps the fraction to 0...1 before Math.round.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: -10, locationY: 500,
                containerWidth: 200, containerHeight: 100,
                viewportWidth: 1280, viewportHeight: 800,
                frameWidth: nil, frameHeight: nil
            ),
            RemoteBrowserViewportPoint(x: 0, y: 800)
        )
    }

    func testShippedZeroContainerWidthIsNil() {
        // BrowserPreviewRouteScreen.goat2.test.tsx:488
        // liveViewCoords.ts:18-25. A non-positive container has no rect.
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 10, locationY: 10,
                containerWidth: 0, containerHeight: 100,
                viewportWidth: 1280, viewportHeight: 800,
                frameWidth: nil, frameHeight: nil
            )
        )
    }

    func testShippedTallFrameLeftEdgeMapsToViewportOrigin() {
        // BrowserPreviewRouteScreen.goat2.test.tsx:489-492
        // 600x1200 in a 400 square is pillarboxed to (100, 0, 200, 400). The touch is on the left edge.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 400, containerHeight: 400, mediaWidth: 600, mediaHeight: 1200
            ),
            RemoteBrowserRect(x: 100, y: 0, width: 200, height: 400)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 100, locationY: 200,
                containerWidth: 400, containerHeight: 400,
                viewportWidth: 600, viewportHeight: 1200,
                frameWidth: 600, frameHeight: 1200
            ),
            RemoteBrowserViewportPoint(x: 0, y: 600)
        )
    }

    func testShippedTallFrameInteriorMapsInsideTheViewport() {
        // BrowserPreviewRouteScreen.goat2.test.tsx:493-496
        // Same pillarbox. (250, 100) is (0.75, 0.25) of the drawn frame.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 250, locationY: 100,
                containerWidth: 400, containerHeight: 400,
                viewportWidth: 600, viewportHeight: 1200,
                frameWidth: 600, frameHeight: 1200
            ),
            RemoteBrowserViewportPoint(x: 450, y: 300)
        )
    }

    // MARK: - Letterbox and pillarbox

    func testWideFrameInAPortraitContainerIsLetterboxed() {
        // liveViewCoords.ts:36-46. 1600x900 in 200x400. media aspect 16/9 is wider than 0.5.
        // rendered height = 200 / (16/9) = 112.5, centered at y = 143.75.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 200, containerHeight: 400, mediaWidth: 1600, mediaHeight: 900
            ),
            RemoteBrowserRect(x: 0, y: 143.75, width: 200, height: 112.5)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 100, locationY: 200,
                containerWidth: 200, containerHeight: 400,
                viewportWidth: 1600, viewportHeight: 900,
                frameWidth: 1600, frameHeight: 900
            ),
            RemoteBrowserViewportPoint(x: 800, y: 450)
        )
    }

    func testLetterboxTapsOutsideTheFrameClampToViewportEdges() {
        // liveViewCoords.ts:85-89. Bars above and below the 112.5-pt frame clamp to y = 0 and y = 1.
        let map: (Double, Double) -> RemoteBrowserViewportPoint? = { x, y in
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: x, locationY: y,
                containerWidth: 200, containerHeight: 400,
                viewportWidth: 1600, viewportHeight: 900,
                frameWidth: 1600, frameHeight: 900
            )
        }
        XCTAssertEqual(map(100, 0), RemoteBrowserViewportPoint(x: 800, y: 0))
        XCTAssertEqual(map(100, 400), RemoteBrowserViewportPoint(x: 800, y: 900))
        XCTAssertEqual(map(-5, 200), RemoteBrowserViewportPoint(x: 0, y: 450))
        XCTAssertEqual(map(250, 200), RemoteBrowserViewportPoint(x: 1600, y: 450))
    }

    func testTallFrameInALandscapeContainerIsPillarboxed() {
        // liveViewCoords.ts:47-53. 900x1600 in 400x200. rendered width = 112.5, centered at x = 143.75.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 400, containerHeight: 200, mediaWidth: 900, mediaHeight: 1600
            ),
            RemoteBrowserRect(x: 143.75, y: 0, width: 112.5, height: 200)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 200, locationY: 100,
                containerWidth: 400, containerHeight: 200,
                viewportWidth: 900, viewportHeight: 1600,
                frameWidth: 900, frameHeight: 1600
            ),
            RemoteBrowserViewportPoint(x: 450, y: 800)
        )
    }

    func testPillarboxTapsOutsideTheFrameClampToViewportEdges() {
        // liveViewCoords.ts:85-89. Side bars clamp to x = 0 and x = 1. Past the top and bottom clamps y.
        let map: (Double, Double) -> RemoteBrowserViewportPoint? = { x, y in
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: x, locationY: y,
                containerWidth: 400, containerHeight: 200,
                viewportWidth: 900, viewportHeight: 1600,
                frameWidth: 900, frameHeight: 1600
            )
        }
        XCTAssertEqual(map(0, 100), RemoteBrowserViewportPoint(x: 0, y: 800))
        XCTAssertEqual(map(400, 100), RemoteBrowserViewportPoint(x: 900, y: 800))
        XCTAssertEqual(map(200, -10), RemoteBrowserViewportPoint(x: 450, y: 0))
        XCTAssertEqual(map(200, 500), RemoteBrowserViewportPoint(x: 450, y: 1600))
    }

    func testEqualAspectFillsTheContainer() {
        // liveViewCoords.ts:38. Equal aspects fail the strict greater-than test and the other branch fills the rect.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 200, containerHeight: 100, mediaWidth: 400, mediaHeight: 200
            ),
            RemoteBrowserRect(x: 0, y: 0, width: 200, height: 100)
        )
    }

    func testMissingOrNonPositiveMediaUsesTheWholeContainer() {
        // liveViewCoords.ts:26-35. Missing, non-finite, or non-positive media is the whole container.
        let whole = RemoteBrowserRect(x: 0, y: 0, width: 30, height: 40)
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 30, containerHeight: 40, mediaWidth: nil, mediaHeight: nil
            ),
            whole
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 30, containerHeight: 40, mediaWidth: nil, mediaHeight: 10
            ),
            whole
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 30, containerHeight: 40, mediaWidth: 0, mediaHeight: 10
            ),
            whole
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 30, containerHeight: 40, mediaWidth: -2, mediaHeight: 10
            ),
            whole
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 30, containerHeight: 40, mediaWidth: .nan, mediaHeight: 10
            ),
            whole
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: 30, containerHeight: 40, mediaWidth: .infinity, mediaHeight: 10
            ),
            whole
        )
    }

    func testNonFiniteOrNonPositiveContainerHasNoContentRect() {
        // liveViewCoords.ts:18-25
        let samples: [(Double, Double)] = [
            (0, 10), (-1, 10), (10, 0), (10, -4),
            (.nan, 10), (10, .nan), (.infinity, 10), (10, .infinity),
        ]
        for sample in samples {
            XCTAssertNil(
                RemoteBrowserCoordinateMapper.contentRect(
                    containerWidth: sample.0, containerHeight: sample.1, mediaWidth: 10, mediaHeight: 10
                )
            )
        }
    }

    func testNormalizedPointClampsToTheFrame() {
        // liveViewCoords.ts:85-86. The shipped 200x100 viewport rect is (20, 0, 160, 100).
        let rect = RemoteBrowserRect(x: 20, y: 0, width: 160, height: 100)
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.normalizedPoint(locationX: -10, locationY: 500, in: rect),
            RemoteBrowserNormalizedPoint(x: 0, y: 1)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.normalizedPoint(locationX: 20, locationY: 0, in: rect),
            RemoteBrowserNormalizedPoint(x: 0, y: 0)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.normalizedPoint(locationX: 180, locationY: 100, in: rect),
            RemoteBrowserNormalizedPoint(x: 1, y: 1)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.normalizedPoint(locationX: 100, locationY: 50, in: rect),
            RemoteBrowserNormalizedPoint(x: 0.5, y: 0.5)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.normalizedPoint(locationX: 100, locationY: 25, in: rect),
            RemoteBrowserNormalizedPoint(x: 0.5, y: 0.25)
        )
    }

    func testNormalizedPointRejectsADegenerateRectOrLocation() {
        // liveViewCoords.ts:82 and 71-73. A zero edge or a non-finite touch cannot be normalized.
        let rect = RemoteBrowserRect(x: 0, y: 0, width: 10, height: 10)
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.normalizedPoint(
                locationX: 1, locationY: 1, in: RemoteBrowserRect(x: 0, y: 0, width: 0, height: 10)
            )
        )
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.normalizedPoint(
                locationX: 1, locationY: 1, in: RemoteBrowserRect(x: 0, y: 0, width: 10, height: -1)
            )
        )
        XCTAssertNil(RemoteBrowserCoordinateMapper.normalizedPoint(locationX: .nan, locationY: 1, in: rect))
        XCTAssertNil(RemoteBrowserCoordinateMapper.normalizedPoint(locationX: 1, locationY: .infinity, in: rect))
    }

    func testViewportPointUsesJavaScriptHalfUpRounding() {
        // liveViewCoords.ts:87-90. Math.round halves toward +infinity, including negatives.
        // 0.5 -> 1, 2.5 -> 3, -0.5 -> 0, -1.5 -> -1, -2.5 -> -2.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.viewportPoint(
                RemoteBrowserNormalizedPoint(x: 0.5, y: 0.5), viewportWidth: 1, viewportHeight: 5
            ),
            RemoteBrowserViewportPoint(x: 1, y: 3)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.viewportPoint(
                RemoteBrowserNormalizedPoint(x: 0.25, y: 0.75), viewportWidth: 10, viewportHeight: 2
            ),
            RemoteBrowserViewportPoint(x: 3, y: 2)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.viewportPoint(
                RemoteBrowserNormalizedPoint(x: -0.5, y: -1.5), viewportWidth: 1, viewportHeight: 1
            ),
            RemoteBrowserViewportPoint(x: 0, y: -1)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.viewportPoint(
                RemoteBrowserNormalizedPoint(x: -2.5, y: 2.5), viewportWidth: 1, viewportHeight: 1
            ),
            RemoteBrowserViewportPoint(x: -2, y: 3)
        )
    }

    func testMapTouchRoundsAHalfPixelUp() {
        // liveViewCoords.ts:87-90 through the full mapper. Center of a square is 0.5.
        // round(0.5 * 5) = 3 and round(0.5 * 1) = 1.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 50, locationY: 50,
                containerWidth: 100, containerHeight: 100,
                viewportWidth: 5, viewportHeight: 1,
                frameWidth: nil, frameHeight: nil
            ),
            RemoteBrowserViewportPoint(x: 3, y: 1)
        )
    }

    func testViewportPointRejectsANonPositiveViewport() {
        // liveViewCoords.ts:74-75. A non-positive or non-finite viewport is not a pixel point.
        let point = RemoteBrowserNormalizedPoint(x: 0.5, y: 0.5)
        XCTAssertNil(RemoteBrowserCoordinateMapper.viewportPoint(point, viewportWidth: 0, viewportHeight: 10))
        XCTAssertNil(RemoteBrowserCoordinateMapper.viewportPoint(point, viewportWidth: 10, viewportHeight: -1))
        XCTAssertNil(RemoteBrowserCoordinateMapper.viewportPoint(point, viewportWidth: .nan, viewportHeight: 10))
        XCTAssertNil(RemoteBrowserCoordinateMapper.viewportPoint(point, viewportWidth: .infinity, viewportHeight: 10))
    }

    func testMissingFrameUsesTheViewportAspect() {
        // liveViewCoords.ts:79-80. Both frame edges missing, so the media is the 1000x500 viewport.
        // That aspect letterboxes in the square. (200, 160) is 0.3 down the drawn frame.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 200, locationY: 160,
                containerWidth: 400, containerHeight: 400,
                viewportWidth: 1000, viewportHeight: 500,
                frameWidth: nil, frameHeight: nil
            ),
            RemoteBrowserViewportPoint(x: 500, y: 150)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 200, locationY: 160,
                containerWidth: 400, containerHeight: 400,
                viewportWidth: 1000, viewportHeight: 500,
                frameWidth: 0, frameHeight: 0
            ),
            RemoteBrowserViewportPoint(x: 500, y: 150)
        )
    }

    func testEachMissingFrameEdgeFallsBackOnItsOwn() {
        // liveViewCoords.ts:79-80. Each edge falls back alone. It is not both-or-viewport.
        // Width 2000 and a missing height uses 2000x500, so (200, 160) lands on y = 50.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 200, locationY: 160,
                containerWidth: 400, containerHeight: 400,
                viewportWidth: 1000, viewportHeight: 500,
                frameWidth: 2000, frameHeight: nil
            ),
            RemoteBrowserViewportPoint(x: 500, y: 50)
        )
        // A missing width and height 2000 uses 1000x2000 and pillarboxes. (200, 160) lands on y = 200.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 200, locationY: 160,
                containerWidth: 400, containerHeight: 400,
                viewportWidth: 1000, viewportHeight: 500,
                frameWidth: nil, frameHeight: 2000
            ),
            RemoteBrowserViewportPoint(x: 500, y: 200)
        )
        // A non-positive width falls back too. Height 500 with viewport 1000x500 matches the missing-frame point.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 200, locationY: 160,
                containerWidth: 400, containerHeight: 400,
                viewportWidth: 1000, viewportHeight: 500,
                frameWidth: -5, frameHeight: 500
            ),
            RemoteBrowserViewportPoint(x: 500, y: 150)
        )
    }

    func testMapTouchRejectsANonFiniteLocationOrViewport() {
        // liveViewCoords.ts:71-77 and 81-83
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: .nan, locationY: 10,
                containerWidth: 100, containerHeight: 100,
                viewportWidth: 100, viewportHeight: 100,
                frameWidth: nil, frameHeight: nil
            )
        )
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 10, locationY: .infinity,
                containerWidth: 100, containerHeight: 100,
                viewportWidth: 100, viewportHeight: 100,
                frameWidth: nil, frameHeight: nil
            )
        )
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 10, locationY: 10,
                containerWidth: 100, containerHeight: 100,
                viewportWidth: 0, viewportHeight: 100,
                frameWidth: nil, frameHeight: nil
            )
        )
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 10, locationY: 10,
                containerWidth: 100, containerHeight: 100,
                viewportWidth: .infinity, viewportHeight: 100,
                frameWidth: nil, frameHeight: nil
            )
        )
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.mapTouch(
                locationX: 10, locationY: 10,
                containerWidth: -1, containerHeight: 100,
                viewportWidth: 100, viewportHeight: 100,
                frameWidth: nil, frameHeight: nil
            )
        )
    }

    func testCursorOverlayFollowsTheShippedContainVectors() {
        // BrowserPreviewRouteScreen.goat2.test.tsx:497-501
        // liveViewCoords.ts:106-113. Pillarbox (100, 0, 200, 400), then rounded to a point.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.overlayPosition(
                RemoteBrowserNormalizedPoint(x: 0, y: 0.5),
                containerWidth: 400, containerHeight: 400, frameWidth: 600, frameHeight: 1200
            ),
            CGPoint(x: 100, y: 200)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.overlayPosition(
                RemoteBrowserNormalizedPoint(x: 0.75, y: 0.25),
                containerWidth: 400, containerHeight: 400, frameWidth: 600, frameHeight: 1200
            ),
            CGPoint(x: 250, y: 100)
        )
    }

    func testCursorOverlayIsNilWhenTheContainerCannotContain() {
        // liveViewCoords.ts:115-118 returns a percent string when containImageRect is nil.
        // The native point has no percent form, so the same input is nil.
        XCTAssertNil(
            RemoteBrowserCoordinateMapper.overlayPosition(
                RemoteBrowserNormalizedPoint(x: 0.5, y: 0.25),
                containerWidth: 0, containerHeight: 0, frameWidth: 600, frameHeight: 1200
            )
        )
    }

    func testCursorOverlayRoundsHalfACentUpAndClampsTheFraction() {
        // liveViewCoords.ts:106-112. Math.round((origin + fraction * size) * 100) / 100.
        // 0.005 * 100 is the half that rounds up to 0.01. Fractions outside 0...1 clamp first.
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.overlayPosition(
                RemoteBrowserNormalizedPoint(x: 0.005, y: 0.005),
                containerWidth: 1, containerHeight: 1, frameWidth: nil, frameHeight: nil
            ),
            CGPoint(x: 0.01, y: 0.01)
        )
        XCTAssertEqual(
            RemoteBrowserCoordinateMapper.overlayPosition(
                RemoteBrowserNormalizedPoint(x: -1, y: 2),
                containerWidth: 100, containerHeight: 100, frameWidth: nil, frameHeight: nil
            ),
            CGPoint(x: 0, y: 100)
        )
    }

    // MARK: - Address

    func testBareHostBecomesHttps() {
        // liveViewAddress.test.ts:7 and preview.ts:237-239. A schemeless public host gets https and a slash.
        assertParsed("example.com", "https://example.com/")
    }

    func testExplicitHttpsIsTrimmedAndPreserved() {
        // liveViewAddress.test.ts:8-11. Trim, then keep the path, query, and fragment.
        assertParsed("  https://example.com/a?b=1#c  ", "https://example.com/a?b=1#c")
    }

    func testLocalhostPortBecomesHttp() {
        // liveViewAddress.test.ts:12-14 and preview.ts:105, 237-239.
        // The loopback prefix is case insensitive, and an existing path is not given a second slash.
        assertParsed("localhost:3000/app", "http://localhost:3000/app")
        assertParsed("LOCALHOST:3000/app", "http://localhost:3000/app")
    }

    func testExplicitHttpSchemeAndHostAreLowercased() {
        // liveViewAddress.test.ts:15. The explicit scheme stays http. The host is lowercased and the path becomes /.
        assertParsed("HTTP://Example.com", "http://example.com/")
    }

    func testNonHttpSchemesAreUnsupported() {
        // liveViewAddress.test.ts:18-32 and preview.ts:120-136, 229-236.
        let refused = [
            "javascript:alert(1)",
            " JAVASCRIPT:alert(1)",
            "javascript://%0Aalert(1)",
            "file:///etc/passwd",
            "data:text/html,hi",
            "blob:https://example.com/x",
            "about:blank",
            "chrome://settings",
            "ftp://example.com",
            "mailto:a@example.com",
        ]
        for raw in refused {
            XCTAssertEqual(RemoteBrowserAddress.parse(raw), .failure(.unsupported), raw)
        }
    }

    func testBlankAddressIsEmptyRatherThanUnsupported() {
        // liveViewAddress.ts:16 and liveViewAddress.test.ts:35-36. Trim happens before scheme checks.
        XCTAssertEqual(RemoteBrowserAddress.parse(""), .failure(.empty))
        XCTAssertEqual(RemoteBrowserAddress.parse("   "), .failure(.empty))
        XCTAssertEqual(
            RemoteBrowserAddress.parse(String(UnicodeScalar(10)) + String(UnicodeScalar(9))),
            .failure(.empty)
        )
    }

    func testShippingOverlongAddressIsTooLong() {
        // liveViewAddress.test.ts:37-38 and liveViewAddress.ts:23.
        // The limit is the normalized URL, so the scheme prefix counts and 8192 path bytes overflow.
        let long = "https://example.com/" + String(repeating: "a", count: RemoteBrowserAddress.maxCharacters)
        XCTAssertEqual(RemoteBrowserAddress.maxCharacters, 8192)
        XCTAssertEqual(RemoteBrowserAddress.parse(long), .failure(.tooLong))
    }

    func testLengthLimitIsUnicodeScalarsOfTheNormalizedURL() {
        // liveViewAddress.ts:23. Array.from(url).length counts Unicode scalars of the normalized href.
        // U+1F600 percent-encodes to 12 ASCII scalars (%F0%9F%98%80). 681 of them land on 8192.
        // 682 cross it, even though the raw input is still far under 8192 scalars and UTF-16 units.
        let prefix = "https://example.com/"
        let encoded = "%F0%9F%98%80"
        let under = prefix + String(repeating: encoded, count: 681)
        XCTAssertEqual(under.unicodeScalars.count, 8192)
        let rawUnder = prefix + String(repeating: "\u{1F600}", count: 681)
        XCTAssertEqual(RemoteBrowserAddress.parse(rawUnder), .success(under))

        let rawOver = prefix + String(repeating: "\u{1F600}", count: 682)
        XCTAssertLessThan(rawOver.unicodeScalars.count, RemoteBrowserAddress.maxCharacters)
        XCTAssertLessThan(rawOver.utf16.count, RemoteBrowserAddress.maxCharacters)
        XCTAssertEqual(RemoteBrowserAddress.parse(rawOver), .failure(.tooLong))

        let exactASCII = prefix + String(repeating: "a", count: 8172)
        XCTAssertEqual(exactASCII.unicodeScalars.count, 8192)
        XCTAssertEqual(RemoteBrowserAddress.parse(exactASCII), .success(exactASCII))
        XCTAssertEqual(
            RemoteBrowserAddress.parse(prefix + String(repeating: "a", count: 8173)),
            .failure(.tooLong)
        )
    }

    func testExplicitHttpsLocalhostStaysHttps() {
        // preview.ts:264. The http rewrite runs only when the input had no explicit scheme.
        assertParsed("https://localhost", "https://localhost/")
    }

    func testSchemelessIPv4LoopbackBecomesHttp() {
        // preview.ts:105 and 237-239. 127.0.0.1 is a loopback prefix, so the added scheme is http.
        assertParsed("127.0.0.1:8080", "http://127.0.0.1:8080/")
    }

    func testSchemelessLocalhostNameBecomesHttp() {
        // preview.ts:259-266. foo.localhost is not the loopback prefix, so the first candidate is https,
        // then the .localhost suffix reparses it as http.
        assertParsed("foo.localhost", "http://foo.localhost/")
    }

    func testUserinfoAndDefaultHttpsPortAreRemoved() {
        // preview.ts:267-269. Userinfo is cleared and the default https port is omitted.
        assertParsed("https://user:pw@Example.com:443/x", "https://example.com/x")
    }

    func testDefaultHttpPortIsRemoved() {
        // preview.ts:269. Port 80 on http is omitted and an empty path becomes /.
        assertParsed("http://example.com:80", "http://example.com/")
    }

    func testBareHostKeepsANonDefaultPort() {
        // preview.ts:237-239. example.com:8443/a is not a scheme. It becomes https and keeps 8443.
        assertParsed("example.com:8443/a", "https://example.com:8443/a")
    }

    func testStrippedUserinfoDoesNotCountTowardTheLimit() {
        // preview.ts:267-269 and liveViewAddress.ts:23. The raw string is over the limit. The normalized URL is not.
        let raw = "https://" + String(repeating: "a", count: 9000) + ":pw@example.com/x"
        XCTAssertGreaterThan(raw.unicodeScalars.count, RemoteBrowserAddress.maxCharacters)
        assertParsed(raw, "https://example.com/x")
    }

    // MARK: - Gestures

    func testDefaultsMatchTheRNTapSlopAndDoubleClickWindow() {
        // preview-stream.browser.ts:32-33. TAP_SLOP_PX is 8 and MULTI_CLICK_MS is 500.
        // MULTI_CLICK_SLOP_PX at line 34 is 4. This port measures the second tap with the 8 pt tap slop.
        let interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.tapSlop, 8)
        XCTAssertEqual(interpreter.doubleTapInterval, 0.5)
    }

    func testAPhaseWithNoFingerDownEmitsNothing() {
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.ended(at: CGPoint(x: 1, y: 1), time: 0), [])
        XCTAssertEqual(interpreter.began(at: CGPoint(x: 1, y: 1), time: 0), [])
    }

    func testLiftInsideTheSlopClicksOnceAtTheFingerUpPoint() {
        // preview-stream.browser.ts:453-458 and 507-511.
        // Motion under 8 pt is not a pan. The click is reported at the lift, with clickCount 1.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: CGPoint(x: 10, y: 10), time: 0), [])
        XCTAssertEqual(interpreter.changed(to: CGPoint(x: 12, y: 11), time: 0.05), [])
        XCTAssertEqual(
            interpreter.ended(at: CGPoint(x: 14, y: 13), time: 0.1),
            [.click(x: 14, y: 13, clickCount: 1)]
        )
    }

    func testSecondTapWithinTheWindowAndSlopClicksTwice() {
        // preview-stream.browser.ts:354-364. The port's distance is the 8 pt tap slop, not the 4 pt multi-click slop.
        // 0.2s and 7 pt from the previous lift is the second click.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: CGPoint(x: 0, y: 0), down: 0, up: 0.05), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(interpreter.began(at: CGPoint(x: 6, y: 0), time: 0.1), [])
        XCTAssertEqual(
            interpreter.ended(at: CGPoint(x: 7, y: 0), time: 0.2),
            [.click(x: 7, y: 0, clickCount: 2)]
        )
    }

    func testSecondTapExactlyEightPointsAwayStillDoubles() {
        // Within 8 pt includes 8. The second gesture itself does not move, so it is still a tap.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: CGPoint(x: 0, y: 0), down: 0, up: 0), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(
            lift(&interpreter, at: CGPoint(x: 8, y: 0), down: 0.1, up: 0.2),
            [.click(x: 8, y: 0, clickCount: 2)]
        )
    }

    func testSecondTapJustOutsideEightPointsStartsOver() {
        // Past 8 pt from the previous lift is a new single click. sqrt(65) is just over 8.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0, up: 0), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(
            lift(&interpreter, at: CGPoint(x: 8, y: 1), down: 0.1, up: 0.2),
            [.click(x: 8, y: 1, clickCount: 1)]
        )
    }

    func testTapJustInsideTheDoubleClickIntervalClicksTwice() {
        // preview-stream.browser.ts:359. The window is strict less-than 500 ms.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0, up: 1), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(
            lift(&interpreter, at: .zero, down: 1.4, up: 1.499),
            [.click(x: 0, y: 0, clickCount: 2)]
        )
    }

    func testTapAtExactlyTheDoubleClickIntervalStartsOver() {
        // preview-stream.browser.ts:359. event.timeStamp - last.time < 500, so exactly 0.5s is clickCount 1.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0, up: 1), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(
            lift(&interpreter, at: .zero, down: 1.4, up: 1.5),
            [.click(x: 0, y: 0, clickCount: 1)]
        )
    }

    func testThirdQuickTapRestartsAtOneAndTheFourthDoubles() {
        // preview-stream.browser.ts:356-362 would keep incrementing.
        // This port stops the run at 2, and the next quick tap starts again at 1.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0, up: 0), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0.1, up: 0.1), [.click(x: 0, y: 0, clickCount: 2)])
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0.2, up: 0.2), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0.3, up: 0.3), [.click(x: 0, y: 0, clickCount: 2)])
    }

    func testTravelBeyondTheSlopScrollsIncrementallyAndDoesNotClick() {
        // preview-stream.browser.ts:460-469 and 496-498.
        // delta is previous minus current, one step per move, and the lift of a pan is not a click.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: .zero, time: 0), [])
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 10, y: 0), time: 0.05),
            [.scroll(x: 10, y: 0, deltaX: -10, deltaY: 0)]
        )
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 10, y: 10), time: 0.1),
            [.scroll(x: 10, y: 10, deltaX: 0, deltaY: -10)]
        )
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 8, y: 16), time: 0.15),
            [.scroll(x: 8, y: 16, deltaX: 2, deltaY: -6)]
        )
        XCTAssertEqual(interpreter.ended(at: CGPoint(x: 8, y: 16), time: 0.2), [])
    }

    func testDraggingUpScrollsWithAPositiveDelta() {
        // preview-stream.browser.ts:465-466. deltaY is the previous y minus the current y.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: CGPoint(x: 0, y: 100), time: 0), [])
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 0, y: 80), time: 0.05),
            [.scroll(x: 0, y: 80, deltaX: 0, deltaY: 20)]
        )
    }

    func testExactlyEightPointsFromTheStartIsAlreadyAPan() {
        // preview-stream.browser.ts:453-458. The finger stays a tap only while hypot < TAP_SLOP_PX.
        // Distance 8 is not less than 8, so this move scrolls and the lift does not click.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: .zero, time: 0), [])
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 8, y: 0), time: 0.1),
            [.scroll(x: 8, y: 0, deltaX: -8, deltaY: 0)]
        )
        XCTAssertEqual(interpreter.ended(at: CGPoint(x: 8, y: 0), time: 0.2), [])
    }

    func testMotionInsideTheSlopDoesNotMoveTheScrollOrigin() {
        // preview-stream.browser.ts:453-469. An in-slop move returns before last is updated.
        // The first pan step is therefore measured from the finger-down point, not from (3, 0).
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: .zero, time: 0), [])
        XCTAssertEqual(interpreter.changed(to: CGPoint(x: 3, y: 0), time: 0.05), [])
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 9, y: 0), time: 0.1),
            [.scroll(x: 9, y: 0, deltaX: -9, deltaY: 0)]
        )
    }

    func testLiftThatLeavesTheSlopScrollsInsteadOfClicking() {
        // A lift that is itself past 8 pt is past the slop, so it scrolls from the start and does not click.
        // RN applies the slop on pointermove (preview-stream.browser.ts:453-458). This port also applies it on lift.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: .zero, time: 0), [])
        XCTAssertEqual(
            interpreter.ended(at: CGPoint(x: 10, y: 0), time: 0.1),
            [.scroll(x: 10, y: 0, deltaX: -10, deltaY: 0)]
        )
    }

    func testAPanDoesNotClickEvenIfTheFingerReturnsInsideTheSlop() {
        // preview-stream.browser.ts:460 and 496-498. Once panning, later samples stay a pan.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: .zero, time: 0), [])
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 20, y: 0), time: 0.05),
            [.scroll(x: 20, y: 0, deltaX: -20, deltaY: 0)]
        )
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 2, y: 0), time: 0.1),
            [.scroll(x: 2, y: 0, deltaX: 18, deltaY: 0)]
        )
        XCTAssertEqual(interpreter.ended(at: CGPoint(x: 2, y: 0), time: 0.15), [])
    }

    func testRepeatedPanSampleWithNoMovementEmitsNothing() {
        // preview-stream.browser.ts:465-466. A zero previous-minus-current step is not a wheel event.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: .zero, time: 0), [])
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 12, y: 0), time: 0.05),
            [.scroll(x: 12, y: 0, deltaX: -12, deltaY: 0)]
        )
        XCTAssertEqual(interpreter.changed(to: CGPoint(x: 12, y: 0), time: 0.1), [])
    }

    func testAPanDoesNotResetTheDoubleClickWindow() {
        // preview-stream.browser.ts:354-364 and 496-507. countClick runs only for a lift that was not a pan.
        // The pan is not a tap, so the next lift inside the window is still the second click.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: CGPoint(x: 4, y: 4), down: 0, up: 0.05), [.click(x: 4, y: 4, clickCount: 1)])
        XCTAssertEqual(interpreter.began(at: CGPoint(x: 4, y: 4), time: 0.1), [])
        XCTAssertEqual(
            interpreter.changed(to: CGPoint(x: 30, y: 4), time: 0.12),
            [.scroll(x: 30, y: 4, deltaX: -26, deltaY: 0)]
        )
        XCTAssertEqual(interpreter.ended(at: CGPoint(x: 30, y: 4), time: 0.14), [])
        XCTAssertEqual(
            lift(&interpreter, at: CGPoint(x: 4, y: 4), down: 0.2, up: 0.25),
            [.click(x: 4, y: 4, clickCount: 2)]
        )
    }

    func testCancelDropsTheOpenTap() {
        // preview-stream.browser.ts:486-498. pointercancel does not become a click.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(interpreter.began(at: CGPoint(x: 5, y: 5), time: 0), [])
        XCTAssertEqual(interpreter.changed(to: CGPoint(x: 6, y: 6), time: 0.1), [])
        interpreter.cancel()
        XCTAssertEqual(interpreter.ended(at: CGPoint(x: 6, y: 6), time: 0.2), [])
    }

    func testCancelClearsTheDoubleClickWindow() {
        // Native choice: the view cancels on a tab switch, stop or lease change, so a tap right after one of those
        // starts a fresh single click instead of completing a double click begun on the previous target.
        var interpreter = RemoteBrowserGestureInterpreter()
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0, up: 0), [.click(x: 0, y: 0, clickCount: 1)])
        interpreter.cancel()
        XCTAssertEqual(lift(&interpreter, at: .zero, down: 0.1, up: 0.2), [.click(x: 0, y: 0, clickCount: 1)])
    }

    func testCustomSlopAndIntervalUseTheSameRNComparisons() {
        // Same operators as preview-stream.browser.ts:359 and 455-456, with the caller's thresholds.
        // Distance 4 is already a pan. A second tap at exactly the interval is not a double click.
        var panning = RemoteBrowserGestureInterpreter(tapSlop: 4, doubleTapInterval: 0.2)
        XCTAssertEqual(panning.began(at: .zero, time: 0), [])
        XCTAssertEqual(
            panning.changed(to: CGPoint(x: 4, y: 0), time: 0.05),
            [.scroll(x: 4, y: 0, deltaX: -4, deltaY: 0)]
        )

        var doubling = RemoteBrowserGestureInterpreter(tapSlop: 4, doubleTapInterval: 0.2)
        XCTAssertEqual(lift(&doubling, at: .zero, down: 0, up: 0), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(
            lift(&doubling, at: CGPoint(x: 3, y: 0), down: 0.1, up: 0.199),
            [.click(x: 3, y: 0, clickCount: 2)]
        )

        var expired = RemoteBrowserGestureInterpreter(tapSlop: 4, doubleTapInterval: 0.2)
        XCTAssertEqual(lift(&expired, at: .zero, down: 0, up: 0), [.click(x: 0, y: 0, clickCount: 1)])
        XCTAssertEqual(
            lift(&expired, at: .zero, down: 0.1, up: 0.2),
            [.click(x: 0, y: 0, clickCount: 1)]
        )
    }

    private func lift(
        _ interpreter: inout RemoteBrowserGestureInterpreter,
        at point: CGPoint,
        down: Double,
        up: Double
    ) -> [RemoteBrowserGestureIntent] {
        let began = interpreter.began(at: point, time: down)
        return began + interpreter.ended(at: point, time: up)
    }

    private func assertParsed(
        _ raw: String,
        _ expected: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(RemoteBrowserAddress.parse(raw), .success(expected), raw, file: file, line: line)
    }
}

#if canImport(ImageIO)
import ImageIO
import SwiftUI

/// Opt-in ImageRenderer PNGs of the remote browser screen (Light and Dark at 2x). Set GOAT_SNAPSHOT_DIR to write
/// them; every CI and plain swift test run skips, and nothing is written to the repository.
@MainActor
final class Wave11ARemoteBrowserSnapshotTests: XCTestCase {
    func testRenderLightAndDarkScreens() async throws {
        guard let path = ProcessInfo.processInfo.environment["GOAT_SNAPSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set GOAT_SNAPSHOT_DIR to write remote browser evidence PNGs")
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let cases: [(String, GoatColorPalette, ColorScheme, Bool)] = [
            ("remote-browser-light-controlling", .light, .light, true),
            ("remote-browser-dark-controlling", .dark, .dark, true),
            ("remote-browser-light-watching", .light, .light, false),
            ("remote-browser-dark-curtain", .dark, .dark, false),
        ]
        for (name, palette, scheme, controlling) in cases {
            let service = PreviewRemoteBrowserService()
            let viewModel = RemoteBrowserViewModel(service: service, threadId: "thr-remote-browser")
            await viewModel.load()
            let deadline = Date().addingTimeInterval(2)
            while viewModel.frame == nil, Date() < deadline { try await Task.sleep(nanoseconds: 5_000_000) }
            if controlling { _ = await viewModel.takeControl() }
            if name.hasSuffix("curtain"), let tab = viewModel.activeTabId {
                await service.pushUnavailable(tabId: tab, reason: "private")
                while viewModel.unavailableReason == nil, Date() < deadline { try await Task.sleep(nanoseconds: 5_000_000) }
            }
            let view = RemoteBrowserScreenView(viewModel: viewModel, onClose: {}, managesLifecycle: false)
                .environment(\.goatPalette, palette)
                .environment(\.colorScheme, scheme)
                .frame(width: 390, height: 844)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.cgImage, "render \(name)")
            let url = directory.appendingPathComponent("\(name).png")
            let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(destination))
            XCTAssertEqual(image.width, 780)
            viewModel.teardown()
        }
    }
}
#endif
