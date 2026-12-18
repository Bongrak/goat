import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Test doubles (no fixed sleeps, no wall clock)

/// Bootstrap timer the test fires by hand.
final class ManualTimer: @unchecked Sendable {
    private let lock = NSLock()
    private var waiters: [UUID: CheckedContinuation<Void, any Error>] = [:]

    var pendingCount: Int { lock.withLock { waiters.count } }

    func park() async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                lock.withLock { waiters[id] = continuation }
                if Task.isCancelled {
                    lock.withLock { waiters.removeValue(forKey: id) }?.resume(throwing: CancellationError())
                }
            }
        } onCancel: {
            lock.withLock { waiters.removeValue(forKey: id) }?.resume(throwing: CancellationError())
        }
    }

    func fireAll() {
        let all = lock.withLock { () -> [CheckedContinuation<Void, any Error>] in
            let values = Array(waiters.values)
            waiters.removeAll()
            return values
        }
        all.forEach { $0.resume() }
    }
}

final class ManualClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt64 = 1_000_000
    var now: UInt64 { lock.withLock { value } }
    func advance(_ ms: UInt64) { lock.withLock { value += ms } }
}

enum DevicePreviewFixtures {
    static let simKey = ThreadDevicePreviews.key(hostId: "local", deviceId: "A1B2-SIM")
    static let emulatorKey = ThreadDevicePreviews.key(hostId: "mbp", deviceId: "emulator-5554")
    static let physicalKey = ThreadDevicePreviews.key(hostId: "local", deviceId: "00008140-IPHONE")

    /// A flat stand-in for a phone home screen, encoded as PNG.
    static func png(width: Int, height: Int) -> Data {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return Data() }
        context.setFillColor(CGColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let landscape = width > height
        let columns = landscape ? 6 : 4
        let rows = landscape ? 3 : 6
        let side = CGFloat(min(width, height)) * (landscape ? 0.16 : 0.15)
        let gapX = (CGFloat(width) - CGFloat(columns) * side) / CGFloat(columns + 1)
        let top = CGFloat(height) * 0.12
        for row in 0..<rows {
            for column in 0..<columns {
                let shade = 0.42 + 0.06 * CGFloat((row + column) % 5)
                context.setFillColor(CGColor(srgbRed: shade, green: shade + 0.02, blue: shade + 0.05, alpha: 1))
                let x = gapX + CGFloat(column) * (side + gapX)
                let y = CGFloat(height) - top - CGFloat(row + 1) * (side * 1.35)
                context.addPath(CGPath(
                    roundedRect: CGRect(x: x, y: y, width: side, height: side),
                    cornerWidth: side * 0.22, cornerHeight: side * 0.22, transform: nil
                ))
                context.fillPath()
            }
        }
        context.setFillColor(CGColor(srgbRed: 0.30, green: 0.32, blue: 0.36, alpha: 1))
        let dock = CGRect(x: CGFloat(width) * 0.05, y: CGFloat(height) * 0.02, width: CGFloat(width) * 0.9, height: side * 1.25)
        context.addPath(CGPath(roundedRect: dock, cornerWidth: side * 0.3, cornerHeight: side * 0.3, transform: nil))
        context.fillPath()
        guard let image = context.makeImage() else { return Data() }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, "public.png" as CFString, 1, nil) else {
            return Data()
        }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    static func frame(seq: UInt64, width: Int = 118, height: Int = 256) -> DevicePreviewFrame {
        DevicePreviewFrame(seq: seq, width: width, height: height, imageData: png(width: width, height: height))
    }

    /// Waits (bounded, by yielding) until the client really holds the device's stream, so emitted events arrive.
    static func waitForStream(_ client: PreviewDevicePreviewClient, key: String) async {
        for _ in 0..<20_000 {
            if await client.openStreamKeys.contains(key) { return }
            await Task.yield()
        }
        XCTFail("Stream for \(key) never opened")
    }
}

// MARK: - Pure logic

final class Wave11BDevicePreviewLogicTests: XCTestCase {
    func testCapabilityTableMatchesThreadDevicePreviews() {
        let table: [(DevicePreviewKind, [Bool])] = [
            (.iosSimulator, [true, true, false, true, false]),
            (.iosPhysical, [false, false, false, false, true]),
            (.androidEmulator, [false, true, true, true, false]),
            (.androidPhysical, [false, false, true, true, false]),
        ]
        for (kind, expected) in table {
            let c = kind.capabilities
            XCTAssertEqual([c.canRotate, c.canShutdown, c.canBack, c.supportsHubWebView, c.isPhysicalIos], expected, "\(kind)")
        }
        XCTAssertEqual(DevicePreviewKind(platform: .ios, physical: true), .iosPhysical)
        XCTAssertEqual(DevicePreviewKind(platform: .android, physical: false), .androidEmulator)
        XCTAssertEqual(DevicePreviewKind.allCases.map(\.defaultName), ["iPhone", "iOS Simulator", "Android Device", "Android Emulator"])
    }

    func testPreviewsKeyNameDescriptionAndMissingDevice() {
        XCTAssertEqual(ThreadDevicePreviews.key(hostId: "local", deviceId: "A1B2-SIM"), #"["local","A1B2-SIM"]"#)
        XCTAssertEqual(ThreadDevicePreviews.key(hostId: "a/b", deviceId: "x\"y"), #"["a/b","x\"y"]"#)

        var snapshot = DeviceServiceSnapshot.preview
        snapshot.sessions.append(DeviceSessionRecord(threadId: "other", hostId: "local", deviceId: "zzz", platform: .ios, openedAt: ""))
        snapshot.sessions.append(DeviceSessionRecord(
            threadId: DeviceServiceSnapshot.previewThreadId, hostId: "mbp", deviceId: "gone", platform: .ios, openedAt: ""
        ))
        let previews = ThreadDevicePreviews.previews(snapshot: snapshot, threadId: DeviceServiceSnapshot.previewThreadId)
        XCTAssertEqual(previews.map(\.name), ["iPhone 17 Pro", "Pixel 9", "Jun's iPhone", "iOS Simulator"])
        XCTAssertEqual(previews[0].description, "26.1 · mac-studio")
        XCTAssertEqual(previews[2].kind, .iosPhysical)
        let missing = previews[3]
        XCTAssertEqual(missing.kind, .iosSimulator)
        XCTAssertFalse(missing.capabilities.canShutdown, "RN drops shutdown when the host no longer lists the device")
        XCTAssertEqual(missing.description, "MacBook Pro")
        XCTAssertEqual(ThreadDevicePreviews.selected(previews, key: "nope")?.key, previews[0].key)
        XCTAssertEqual(ThreadDevicePreviews.selected(previews, key: previews[1].key)?.name, "Pixel 9")
        XCTAssertNil(ThreadDevicePreviews.selected([], key: nil))
        XCTAssertTrue(ThreadDevicePreviews.previews(snapshot: nil, threadId: "x").isEmpty)
    }

    func testLiveAccessGateMatchesRemoteLiveAccessLogic() {
        for reading: DeviceLiveAccessReading in [.loading, .unsupported, .unavailable, .outdated, .supported(.control)] {
            XCTAssertEqual(DeviceLiveAccessGate.gate(reading: reading, remoteThread: false), .open, "\(reading)")
        }
        XCTAssertEqual(DeviceLiveAccessGate.gate(reading: .supported(.off), remoteThread: false), DeviceLiveAccessGate(isBlocked: true, viewOnly: false))
        XCTAssertEqual(DeviceLiveAccessGate.gate(reading: .supported(.view), remoteThread: false), DeviceLiveAccessGate(isBlocked: false, viewOnly: true))
        XCTAssertEqual(DeviceLiveAccessGate.gate(reading: .supported(.off), remoteThread: true), .open, "another machine's thread follows its own setting")
    }

    func testContainRectPortraitLandscapeAndLetterboxing() throws {
        // Portrait phone frame in a landscape viewport: pillarboxed.
        let pillar = try XCTUnwrap(DevicePreviewGeometry.containRect(container: CGSize(width: 800, height: 400), media: CGSize(width: 1179, height: 2556)))
        XCTAssertEqual(pillar.height, 400, accuracy: 0.001)
        XCTAssertEqual(pillar.width, 400 * 1179 / 2556, accuracy: 0.001)
        XCTAssertEqual(pillar.minX, (800 - pillar.width) / 2, accuracy: 0.001)
        // Landscape frame in a portrait viewport: letterboxed.
        let letter = try XCTUnwrap(DevicePreviewGeometry.containRect(container: CGSize(width: 390, height: 700), media: CGSize(width: 1440, height: 900)))
        XCTAssertEqual(letter.width, 390, accuracy: 0.001)
        XCTAssertEqual(letter.height, 390 * 900 / 1440, accuracy: 0.001)
        XCTAssertEqual(letter.minY, (700 - letter.height) / 2, accuracy: 0.001)
        // Unknown media covers the viewport; an empty viewport has no rect.
        XCTAssertEqual(DevicePreviewGeometry.containRect(container: CGSize(width: 10, height: 20), media: nil), CGRect(x: 0, y: 0, width: 10, height: 20))
        XCTAssertNil(DevicePreviewGeometry.containRect(container: .zero, media: CGSize(width: 1, height: 1)))
    }

    func testNormalizedPointsClampRoundAndRejectNonFinite() throws {
        let container = CGSize(width: 390, height: 700)
        let media = CGSize(width: 1440, height: 900)
        let rect = try XCTUnwrap(DevicePreviewGeometry.containRect(container: container, media: media))
        let center = DevicePreviewGeometry.normalizedPoint(CGPoint(x: rect.midX, y: rect.midY), container: container, media: media)
        XCTAssertEqual(center, DeviceNormalizedPoint(x: 0.5, y: 0.5))
        // A tap on the letterbox bar clamps onto the screen edge, like mapPhysicalIosTap.
        XCTAssertEqual(DevicePreviewGeometry.normalizedPoint(CGPoint(x: 100, y: 5), container: container, media: media)?.y, 0)
        XCTAssertEqual(DevicePreviewGeometry.normalizedPoint(CGPoint(x: 100, y: 699), container: container, media: media)?.y, 1)
        let third = DevicePreviewGeometry.normalizedPoint(CGPoint(x: 130, y: rect.midY), container: container, media: media)
        XCTAssertEqual(third?.x, 0.3333)
        XCTAssertNil(DevicePreviewGeometry.normalizedPoint(CGPoint(x: CGFloat.nan, y: 1), container: container, media: media))
        XCTAssertNil(DevicePreviewGeometry.normalizedPoint(CGPoint(x: 1, y: 1), container: .zero, media: media))
        // Portrait frame in a landscape viewport.
        let wide = CGSize(width: 800, height: 400)
        let phone = CGSize(width: 1179, height: 2556)
        let pillar = try XCTUnwrap(DevicePreviewGeometry.containRect(container: wide, media: phone))
        XCTAssertEqual(DevicePreviewGeometry.normalizedPoint(CGPoint(x: pillar.maxX, y: 100), container: wide, media: phone), DeviceNormalizedPoint(x: 1, y: 0.25))
    }

    func testGestureClassificationTapSwipeAndPhysicalTapOnly() {
        let size = CGSize(width: 300, height: 600)
        let tap = DevicePreviewGeometry.command(start: CGPoint(x: 150, y: 300), end: CGPoint(x: 155, y: 303), durationSeconds: 0.1, container: size, media: nil, allowsSwipe: true)
        XCTAssertEqual(tap, .tap(DeviceNormalizedPoint(x: 0.5, y: 0.5)))
        let swipe = DevicePreviewGeometry.command(start: CGPoint(x: 150, y: 590), end: CGPoint(x: 150, y: 300), durationSeconds: 0.32, container: size, media: nil, allowsSwipe: true)
        XCTAssertEqual(swipe, .swipe(from: DeviceNormalizedPoint(x: 0.5, y: 0.9833), to: DeviceNormalizedPoint(x: 0.5, y: 0.5), durationMs: 320))
        let quick = DevicePreviewGeometry.command(start: .zero, end: CGPoint(x: 0, y: 200), durationSeconds: 0.001, container: size, media: nil, allowsSwipe: true)
        guard case .swipe(_, _, let quickMs)? = quick else { return XCTFail("expected swipe") }
        XCTAssertEqual(quickMs, DevicePreviewGeometry.minSwipeDurationMs)
        let slow = DevicePreviewGeometry.command(start: .zero, end: CGPoint(x: 0, y: 200), durationSeconds: 9, container: size, media: nil, allowsSwipe: true)
        guard case .swipe(_, _, let slowMs)? = slow else { return XCTFail("expected swipe") }
        XCTAssertEqual(slowMs, DevicePreviewGeometry.maxSwipeDurationMs)
        XCTAssertNil(DevicePreviewGeometry.command(start: .zero, end: CGPoint(x: 0, y: 200), durationSeconds: 0.3, container: size, media: nil, allowsSwipe: false))
    }

    func testPhysicalIosEndpointsBackoffAndActCommands() throws {
        XCTAssertEqual(PhysicalIosDeviceEndpoints.screenshotURL(httpBase: "https://h.example:3773/api/device-hub/", deviceId: "a b/c"),
                       "https://h.example:3773/api/device/physical-ios/a%20b%2Fc/screenshot")
        XCTAssertEqual(PhysicalIosDeviceEndpoints.actURL(httpBase: "http://10.0.0.2:3773", deviceId: "UDID", query: [("token", "x y&z"), ("empty", "")]),
                       "http://10.0.0.2:3773/api/device/physical-ios/UDID/act?token=x+y%26z")
        XCTAssertEqual([0, 1, 2, 3, 4, 5, 40].map { PhysicalIosDeviceEndpoints.retryDelayMs(consecutiveErrors: $0) },
                       [1_000, 1_000, 2_000, 4_000, 8_000, 10_000, 10_000])

        XCTAssertEqual(PhysicalIosActCommand(.button(.home)), .home)
        XCTAssertEqual(PhysicalIosActCommand(.button(.appSwitcher)), .swipe(x1: 0.5, y1: 0.98, x2: 0.5, y2: 0.55, durationMs: 450))
        XCTAssertNil(PhysicalIosActCommand(.button(.back)))
        XCTAssertNil(PhysicalIosActCommand(.button(.rotate)))
        XCTAssertEqual(PhysicalIosActCommand(.tap(DeviceNormalizedPoint(x: 0.25, y: 0.75))), .tap(x: 0.25, y: 0.75))

        let url = try XCTUnwrap(URL(string: "http://h/api/device/physical-ios/U/act"))
        let request = try PhysicalIosDeviceEndpoints.actRequest(url: url, command: .home, authToken: "tok")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "authorization"), "Bearer tok")
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: [String: String]])
        XCTAssertEqual(json["command"], ["type": "button", "name": "home"])
        let noToken = try PhysicalIosDeviceEndpoints.actRequest(url: url, command: .tap(x: 0.5, y: 0.5), authToken: nil)
        XCTAssertNil(noToken.value(forHTTPHeaderField: "authorization"))
    }

    func testImageDimensionsFromPngAndJpegHeaders() throws {
        let png = DevicePreviewFixtures.png(width: 37, height: 81)
        let size = try XCTUnwrap(PhysicalIosDeviceEndpoints.imageDimensions(png))
        XCTAssertEqual(size.width, 37)
        XCTAssertEqual(size.height, 81)
        // SOI, APP0 (length 4), SOF0 with height 0x0500 and width 0x02D0.
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xC0, 0x00, 0x11, 0x08, 0x05, 0x00, 0x02, 0xD0, 0x03,
                         0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01, 0x00, 0x00])
        let jpegSize = try XCTUnwrap(PhysicalIosDeviceEndpoints.imageDimensions(jpeg))
        XCTAssertEqual(jpegSize.width, 720)
        XCTAssertEqual(jpegSize.height, 1280)
        XCTAssertNil(PhysicalIosDeviceEndpoints.imageDimensions(Data([1, 2, 3])))
    }

    func testHubWireTableAndDoubleTapHome() {
        XCTAssertEqual(DeviceHardwareButton.allCases.map { DeviceHubWire.buttonMessage($0, platform: .ios) }, ["home", nil, "app_switcher", nil])
        XCTAssertEqual(DeviceHardwareButton.allCases.map { DeviceHubWire.buttonMessage($0, platform: .android) }, ["home", "back", "recents", nil])
        XCTAssertEqual(DeviceHubWire.nextOrientation(after: "portrait"), "landscape_left")
        XCTAssertEqual(DeviceHubWire.nextOrientation(after: "landscape_right"), "portrait")

        var detector = HomeDoubleTapDetector()
        XCTAssertEqual(detector.resolve(.home, nowMs: 1_000), .home)
        XCTAssertEqual(detector.resolve(.home, nowMs: 1_399), .appSwitcher)
        XCTAssertEqual(detector.resolve(.home, nowMs: 1_500), .home, "the press after a double tap starts over")
        XCTAssertEqual(detector.resolve(.home, nowMs: 1_900), .home, "400 ms apart is two single presses")
        XCTAssertEqual(detector.resolve(.back, nowMs: 1_950), .back)
        XCTAssertEqual(detector.resolve(.home, nowMs: 1_960), .home, "another key in between resets the window")
    }

    func testToolVersionTextMatchesClientRuntime() {
        XCTAssertEqual(DeviceToolVersionText.labels(nil), ["Device tool versions have not been checked."])
        XCTAssertEqual(DeviceToolVersionText.policy(nil), "Versions have not been checked. Reconnect the host and check versions.")
        let current = DeviceToolVersions(
            hub: DeviceToolVersion(requiredVersion: "1.2.0", installedVersions: ["1.1.0", "1.2.0"], runningVersion: "1.2.0"),
            agent: DeviceToolVersion(requiredVersion: "", installedVersions: [], runningVersion: nil)
        )
        XCTAssertEqual(DeviceToolVersionText.labels(current), ["Device hub: installed 1.1.0, 1.2.0; required 1.2.0; running 1.2.0."])
        XCTAssertTrue(DeviceToolVersionText.policy(current).hasPrefix("Required tools are installed automatically"))
        let outdated = DeviceToolVersions(
            hub: DeviceToolVersion(requiredVersion: "1.3.0", installedVersions: ["1.2.0"], runningVersion: nil),
            agent: DeviceToolVersion(requiredVersion: "2.0.0", installedVersions: [], runningVersion: nil)
        )
        XCTAssertEqual(DeviceToolVersionText.labels(outdated), [
            "Device hub: installed 1.2.0; required 1.3.0.", "Agent tools: installed none; required 2.0.0.",
        ])
        XCTAssertTrue(DeviceToolVersionText.policy(outdated).hasPrefix("Update pending."))
        var snapshot = DeviceServiceSnapshot.preview
        snapshot.hosts[0] = DeviceHostRecord(id: "local", label: "mac-studio", tools: outdated, toolInspectionError: "ssh: timeout")
        let message = DeviceToolVersionText.dialogMessage(snapshot: snapshot, hostId: "local")
        XCTAssertTrue(message.hasPrefix(DeviceToolVersionText.ownership + "\n\nUpdate pending."))
        XCTAssertTrue(message.hasSuffix("Agent tools: installed none; required 2.0.0.\nssh: timeout"))
    }

    func testShakeDetectorNeedsTwoJoltsThenCoolsDown() {
        var detector = DeviceShakeDetector()
        XCTAssertFalse(detector.isShake(x: 0, y: 0, z: 1, timestampMs: 0), "gravity alone is not a jolt")
        XCTAssertFalse(detector.isShake(x: 2, y: 0, z: 0, timestampMs: 100))
        XCTAssertTrue(detector.isShake(x: 0, y: 2, z: 0, timestampMs: 300))
        XCTAssertFalse(detector.isShake(x: 2, y: 0, z: 0, timestampMs: 900), "cooldown")
        XCTAssertFalse(detector.isShake(x: 2, y: 0, z: 0, timestampMs: 1_400))
        XCTAssertFalse(detector.isShake(x: 2, y: 0, z: 0, timestampMs: 2_100), "jolts 700 ms apart are not one shake")
        XCTAssertTrue(detector.isShake(x: 2, y: 0, z: 0, timestampMs: 2_500))
    }

    func testUnconfiguredClientRefusesEveryCall() async {
        let client = UnconfiguredDevicePreviewClient()
        do {
            _ = try await client.loadSnapshot(threadId: "t")
            XCTFail("expected bridgeUnavailable")
        } catch {
            XCTAssertEqual(error as? DevicePreviewError, .bridgeUnavailable(operation: "loadSnapshot"))
        }
        do {
            try await client.send(.button(.home), deviceKey: "k")
            XCTFail("expected bridgeUnavailable")
        } catch {
            XCTAssertEqual(error as? DevicePreviewError, .bridgeUnavailable(operation: "send"))
        }
        let reading = await client.liveAccess()
        XCTAssertEqual(reading, .unavailable)
    }

    func testDevicePreviewSourcesPassNativeDesignGate() throws {
        let directory = NativeDesignGateTests.sourcesDirectory.appendingPathComponent("Features/DevicePreview", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        XCTAssertEqual(files.count, 5)
        var violations: [String] = []
        for file in files {
            violations += try NativeDesignGateTests.violations(in: String(contentsOf: file, encoding: .utf8), path: file.lastPathComponent)
        }
        XCTAssertEqual(violations, [])
    }

    func testDisabledControlsAndMessagesKeepReadableContrast() {
        for palette in [GoatColorPalette.light, GoatColorPalette.dark] {
            // Disabled Home on the floating bar: iconMuted on the groupedCard circle inside the card.
            XCTAssertGreaterThanOrEqual(palette.iconMuted.contrastRatio(against: palette.groupedCard), 3.0)
            XCTAssertGreaterThanOrEqual(palette.iconMuted.contrastRatio(against: palette.card), 3.0)
            // Status text on the sheet and banner text on its fill.
            XCTAssertGreaterThanOrEqual(palette.foregroundMuted.contrastRatio(against: palette.sheet), 4.5)
            XCTAssertGreaterThanOrEqual(palette.foregroundMuted.contrastRatio(against: palette.groupedCard), 4.5)
            XCTAssertGreaterThanOrEqual(palette.foreground.contrastRatio(against: palette.card), 4.5)
        }
    }
}

// MARK: - View model

@MainActor
final class Wave11BDevicePreviewViewModelTests: XCTestCase {
    private func waitUntil(_ what: String, _ condition: () -> Bool) async {
        for _ in 0..<20_000 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for: \(what)")
    }

    private func makeLoaded(
        snapshot: DeviceServiceSnapshot = .preview,
        liveAccess: DeviceLiveAccessReading = .supported(.control),
        remoteThread: Bool = false,
        initialKey: String? = nil,
        clock: ManualClock = ManualClock(),
        timer: ManualTimer = ManualTimer(),
        initialStatus: DeviceStreamStatus? = .connecting
    ) async -> (DevicePreviewViewModel, PreviewDevicePreviewClient) {
        let client = PreviewDevicePreviewClient(snapshot: snapshot, liveAccess: liveAccess)
        await client.setInitialStatus(initialStatus)
        let model = DevicePreviewViewModel(
            threadId: DeviceServiceSnapshot.previewThreadId, isRemoteThread: remoteThread, client: client,
            initialDeviceKey: initialKey, nowProvider: { clock.now }, sleeper: { _ in try await timer.park() }
        )
        await model.load()
        return (model, client)
    }

    private func streamLive(_ model: DevicePreviewViewModel, _ client: PreviewDevicePreviewClient, key: String, seq: UInt64 = 1) async {
        await DevicePreviewFixtures.waitForStream(client, key: key)
        await client.emit(.status(.streaming), deviceKey: key)
        await client.emit(.frame(DevicePreviewFixtures.frame(seq: seq)), deviceKey: key)
        await client.emit(.inputConnected(true), deviceKey: key)
        await waitUntil("input connected") { model.inputConnected && model.displayedImage != nil }
    }

    private func sends(_ client: PreviewDevicePreviewClient) async -> [PreviewDevicePreviewClient.Call] {
        await client.calls.filter { if case .send = $0 { return true } else { return false } }
    }

    private func openCount(_ client: PreviewDevicePreviewClient, _ key: String) async -> Int {
        await client.calls.filter { $0 == .openStream(key) }.count
    }

    func testLoadOpensFirstDeviceAndTapMapsThroughTheFrame() async {
        let (model, client) = await makeLoaded()
        XCTAssertEqual(model.selectedPreview?.key, DevicePreviewFixtures.simKey)
        XCTAssertFalse(model.canControl, "no input before the stream says input connected")
        await streamLive(model, client, key: DevicePreviewFixtures.simKey)
        XCTAssertTrue(model.canControl)
        // Frame 118x256 in a 300x300 viewport: pillarboxed, width 138.28.
        XCTAssertTrue(model.perform(gestureFrom: CGPoint(x: 150, y: 75), to: CGPoint(x: 151, y: 75), durationSeconds: 0.05, in: CGSize(width: 300, height: 300)))
        await waitUntil("tap delivered") { model.deliveredCommandCount == 1 }
        let calls = await sends(client)
        XCTAssertEqual(calls, [.send(.tap(DeviceNormalizedPoint(x: 0.5, y: 0.25)), deviceKey: DevicePreviewFixtures.simKey)])
    }

    func testViewOnlyShowsThePictureButSendsNothing() async {
        let (model, client) = await makeLoaded(liveAccess: .supported(.view))
        await DevicePreviewFixtures.waitForStream(client, key: DevicePreviewFixtures.simKey)
        await client.emit(.status(.streaming), deviceKey: DevicePreviewFixtures.simKey)
        await client.emit(.frame(DevicePreviewFixtures.frame(seq: 1)), deviceKey: DevicePreviewFixtures.simKey)
        await client.emit(.inputConnected(true), deviceKey: DevicePreviewFixtures.simKey)
        await waitUntil("frame") { model.displayedImage != nil && model.inputConnected }
        XCTAssertTrue(model.liveAccessGate.viewOnly)
        XCTAssertFalse(model.canControl)
        XCTAssertFalse(model.canShutDown, "view only withholds shutdown")
        XCTAssertFalse(model.press(.home))
        XCTAssertFalse(model.perform(gestureFrom: .zero, to: .zero, durationSeconds: 0, in: CGSize(width: 10, height: 10)))
        let calls = await sends(client)
        XCTAssertTrue(calls.isEmpty)
    }

    func testLiveAccessOffNeverOpensAStream() async {
        let (model, client) = await makeLoaded(liveAccess: .supported(.off))
        XCTAssertTrue(model.liveAccessGate.isBlocked)
        XCTAssertEqual(model.streamStatus, .idle)
        let calls = await client.calls
        XCTAssertTrue(calls.isEmpty, "off must not open a stream: \(calls)")
        XCTAssertNil(model.displayedImage)
        model.reconnect()
        let after = await client.calls
        XCTAssertTrue(after.isEmpty)

        let (remote, remoteClient) = await makeLoaded(liveAccess: .supported(.off), remoteThread: true)
        XCTAssertEqual(remote.liveAccessGate, .open)
        await DevicePreviewFixtures.waitForStream(remoteClient, key: DevicePreviewFixtures.simKey)
        let opened = await remoteClient.openStreamKeys
        XCTAssertEqual(opened, [DevicePreviewFixtures.simKey])
    }

    func testSwitchingDeviceDropsQueuedInputAndOpensTheNewStream() async {
        let (model, client) = await makeLoaded()
        await streamLive(model, client, key: DevicePreviewFixtures.simKey)
        await client.holdNextSend()
        let size = CGSize(width: 100, height: 100)
        for x in [10.0, 20.0, 30.0] {
            XCTAssertTrue(model.perform(gestureFrom: CGPoint(x: x, y: 50), to: CGPoint(x: x, y: 50), durationSeconds: 0, in: size))
        }
        await waitUntil("first send held") { model.pendingCommands.count == 2 }
        var held = await client.isSendHeld
        for _ in 0..<20_000 where !held {
            await Task.yield()
            held = await client.isSendHeld
        }
        XCTAssertTrue(held)

        model.select(DevicePreviewFixtures.emulatorKey)
        XCTAssertTrue(model.pendingCommands.isEmpty)
        XCTAssertNil(model.displayedImage, "the old device's picture goes with it")
        XCTAssertFalse(model.canControl)
        await client.resumeHeldSend()
        await model.waitForRetiredInput()
        let calls = await sends(client)
        XCTAssertEqual(calls.count, 1, "only the send already in flight reached the client")
        XCTAssertEqual(model.deliveredCommandCount, 0, "a send that answers after the switch is not counted")
        let keys = await client.openStreamKeys
        XCTAssertTrue(keys.contains(DevicePreviewFixtures.emulatorKey))
    }

    func testInputDisconnectShowsControlsAndClearsQueue() async {
        let (model, client) = await makeLoaded()
        await streamLive(model, client, key: DevicePreviewFixtures.simKey)
        model.hideControls()
        XCTAssertFalse(model.controlsVisible)
        model.toggleControls()
        XCTAssertTrue(model.controlsVisible)
        model.hideControls()
        await client.emit(.inputConnected(false), deviceKey: DevicePreviewFixtures.simKey)
        await waitUntil("input lost") { !model.inputConnected }
        XCTAssertTrue(model.controlsVisible, "RN shows the controls again when input disconnects")
        model.hideControls()
        XCTAssertTrue(model.controlsVisible, "nothing to hide the controls for without input")
    }

    func testBootstrapTimeoutFiresOnlyWhenTheViewerNeverReports() async {
        // A viewer that never sends a status: the 15 s timer fails it.
        let timer = ManualTimer()
        let (model, client) = await makeLoaded(timer: timer, initialStatus: nil)
        await DevicePreviewFixtures.waitForStream(client, key: DevicePreviewFixtures.simKey)
        await waitUntil("timer armed") { timer.pendingCount == 1 }
        timer.fireAll()
        await waitUntil("timed out") { model.streamStatus == .error(DevicePreviewViewModel.bootstrapTimeoutMessage) }
        XCTAssertNil(model.displayedImage)

        // Any status, even connecting, clears the timer (DeviceStreamWebView.tsx clearBootstrapTimer).
        let reportingTimer = ManualTimer()
        let (reporting, reportingClient) = await makeLoaded(timer: reportingTimer, initialStatus: nil)
        await DevicePreviewFixtures.waitForStream(reportingClient, key: DevicePreviewFixtures.simKey)
        await waitUntil("timer armed") { reportingTimer.pendingCount == 1 }
        await reportingClient.emit(.status(.connecting), deviceKey: DevicePreviewFixtures.simKey)
        await waitUntil("timer cleared by the status") { reportingTimer.pendingCount == 0 }
        reportingTimer.fireAll()
        XCTAssertEqual(reporting.streamStatus, .connecting)

        // The physical iOS poll never times out the viewer.
        let physicalTimer = ManualTimer()
        let (physical, physicalClient) = await makeLoaded(
            initialKey: DevicePreviewFixtures.physicalKey, timer: physicalTimer, initialStatus: nil
        )
        await DevicePreviewFixtures.waitForStream(physicalClient, key: DevicePreviewFixtures.physicalKey)
        XCTAssertEqual(physicalTimer.pendingCount, 0)
        XCTAssertEqual(physical.streamStatus, .connecting)
    }

    func testHubViewerHidesItsPictureWhileReconnecting() async {
        let (model, client) = await makeLoaded()
        await streamLive(model, client, key: DevicePreviewFixtures.simKey)
        await client.emit(.status(.connecting), deviceKey: DevicePreviewFixtures.simKey)
        await waitUntil("reconnecting") { model.streamStatus == .connecting }
        XCTAssertNil(model.displayedImage)
        await client.emit(.status(.streaming), deviceKey: DevicePreviewFixtures.simKey)
        await waitUntil("streaming") { model.streamStatus == .streaming }
        XCTAssertNotNil(model.displayedImage)
    }

    func testUnauthorizedRefreshesOnceAndPhysicalKeepsThePicture() async {
        let (model, client) = await makeLoaded(initialKey: DevicePreviewFixtures.physicalKey)
        await streamLive(model, client, key: DevicePreviewFixtures.physicalKey)
        await client.emit(.unauthorized, deviceKey: DevicePreviewFixtures.physicalKey)
        var opens = await openCount(client, DevicePreviewFixtures.physicalKey)
        for _ in 0..<20_000 where opens < 2 {
            await Task.yield()
            opens = await openCount(client, DevicePreviewFixtures.physicalKey)
        }
        XCTAssertEqual(opens, 2, "unauthorized reopens with fresh access")
        XCTAssertNotNil(model.displayedImage, "a physical iPhone keeps its last picture while it polls again")
        await DevicePreviewFixtures.waitForStream(client, key: DevicePreviewFixtures.physicalKey)
        await client.emit(.unauthorized, deviceKey: DevicePreviewFixtures.physicalKey)
        await client.emit(.frame(DevicePreviewFixtures.frame(seq: 1)), deviceKey: DevicePreviewFixtures.physicalKey)
        await waitUntil("next poll") { model.streamStatus == .streaming }
        let after = await openCount(client, DevicePreviewFixtures.physicalKey)
        XCTAssertEqual(after, 2, "a second unauthorized before streaming again does not loop")

        await client.emit(.retry, deviceKey: DevicePreviewFixtures.physicalKey)
        for _ in 0..<20_000 where opens < 3 {
            await Task.yield()
            opens = await openCount(client, DevicePreviewFixtures.physicalKey)
        }
        XCTAssertEqual(opens, 3, "the viewer's retry message reopens it")
    }

    func testLoadThatAnswersAfterStopOpensNothing() async {
        let (model, client) = await makeLoaded()
        await DevicePreviewFixtures.waitForStream(client, key: DevicePreviewFixtures.simKey)
        model.stop()
        XCTAssertEqual(model.streamStatus, .idle)
        await client.holdNextLoad()
        let load = Task { await model.load() }
        var held = await client.isLoadHeld
        for _ in 0..<20_000 where !held {
            await Task.yield()
            held = await client.isLoadHeld
        }
        XCTAssertTrue(held)
        model.stop()
        await client.resumeHeldLoad()
        await load.value
        XCTAssertEqual(model.streamStatus, .idle, "the screen went away while the host answered")
        let opens = await openCount(client, DevicePreviewFixtures.simKey)
        XCTAssertEqual(opens, 1)
    }

    func testSuccessfulShutdownMovesOnOrClosesLikeRN() async {
        let (model, client) = await makeLoaded()
        await model.shutDownDevice()
        XCTAssertNil(model.alert)
        XCTAssertEqual(model.previews.count, 2)
        XCTAssertEqual(model.selectedPreview?.key, DevicePreviewFixtures.emulatorKey)
        XCTAssertFalse(model.shouldClose)
        let calls = await client.calls
        XCTAssertTrue(calls.contains(.shutdown(DevicePreviewFixtures.simKey)))

        var single = DeviceServiceSnapshot.preview
        single.sessions = [single.sessions[0]]
        let (only, _) = await makeLoaded(snapshot: single)
        await only.shutDownDevice()
        XCTAssertTrue(only.shouldClose, "the thread has no device left")
    }

    func testEndedStreamRecoversOnceThenReportsTheStop() async {
        let (model, client) = await makeLoaded()
        await waitUntil("open") { model.streamStatus == .connecting }
        var opens = await openCount(client, DevicePreviewFixtures.simKey)
        for _ in 0..<20_000 where opens < 1 {
            await Task.yield()
            opens = await openCount(client, DevicePreviewFixtures.simKey)
        }
        await client.finishStream(deviceKey: DevicePreviewFixtures.simKey)
        for _ in 0..<20_000 where opens < 2 {
            await Task.yield()
            opens = await openCount(client, DevicePreviewFixtures.simKey)
        }
        XCTAssertEqual(opens, 2, "the viewer is reopened once")
        XCTAssertEqual(model.streamStatus, .connecting)
        var stillOpen = await client.openStreamKeys
        for _ in 0..<20_000 where stillOpen.isEmpty {
            await Task.yield()
            stillOpen = await client.openStreamKeys
        }
        await client.finishStream(deviceKey: DevicePreviewFixtures.simKey)
        await waitUntil("stopped") { model.streamStatus == .error(DevicePreviewViewModel.streamStoppedMessage) }
        model.reconnect()
        XCTAssertEqual(model.streamStatus, .connecting)
    }

    func testHomeDoubleTapOnHubButNotOnPhysicalIphone() async {
        let clock = ManualClock()
        let (model, client) = await makeLoaded(clock: clock)
        await streamLive(model, client, key: DevicePreviewFixtures.simKey)
        XCTAssertTrue(model.press(.home))
        clock.advance(200)
        XCTAssertTrue(model.press(.home))
        XCTAssertFalse(model.press(.back), "iOS has no Back")
        await waitUntil("hub keys") { model.deliveredCommandCount == 2 }
        let hub = await sends(client)
        XCTAssertEqual(hub, [
            .send(.button(.home), deviceKey: DevicePreviewFixtures.simKey),
            .send(.button(.appSwitcher), deviceKey: DevicePreviewFixtures.simKey),
        ])

        let (physical, physicalClient) = await makeLoaded(initialKey: DevicePreviewFixtures.physicalKey, clock: clock)
        await streamLive(physical, physicalClient, key: DevicePreviewFixtures.physicalKey)
        XCTAssertTrue(physical.press(.home))
        clock.advance(100)
        XCTAssertTrue(physical.press(.home))
        XCTAssertFalse(physical.press(.rotate))
        XCTAssertFalse(physical.perform(gestureFrom: CGPoint(x: 5, y: 90), to: CGPoint(x: 5, y: 10), durationSeconds: 0.3, in: CGSize(width: 100, height: 100)),
                       "a physical iPhone takes taps only")
        await waitUntil("physical keys") { physical.deliveredCommandCount == 2 }
        let direct = await sends(physicalClient)
        XCTAssertEqual(direct, [
            .send(.button(.home), deviceKey: DevicePreviewFixtures.physicalKey),
            .send(.button(.home), deviceKey: DevicePreviewFixtures.physicalKey),
        ])
    }

    func testActionFailureShowsBannerUntilTheNextSuccess() async {
        let (model, client) = await makeLoaded(initialKey: DevicePreviewFixtures.emulatorKey)
        await streamLive(model, client, key: DevicePreviewFixtures.emulatorKey)
        await client.setActionFailure(.transport("HTTP 502"))
        XCTAssertTrue(model.press(.back))
        await waitUntil("failed") { model.actionError }
        await client.setActionFailure(nil)
        XCTAssertTrue(model.press(.back))
        await waitUntil("cleared") { !model.actionError && model.deliveredCommandCount == 1 }
    }

    func testStalledPollKeepsThePictureAndAFreshFrameClearsIt() async {
        let (model, client) = await makeLoaded(initialKey: DevicePreviewFixtures.physicalKey)
        await streamLive(model, client, key: DevicePreviewFixtures.physicalKey)
        await client.emit(.stalled("Physical iOS preview timed out."), deviceKey: DevicePreviewFixtures.physicalKey)
        await waitUntil("stalled") { model.stalledMessage != nil }
        XCTAssertNotNil(model.displayedImage)
        XCTAssertFalse(model.canControl)
        await client.emit(.frame(DevicePreviewFixtures.frame(seq: 1)), deviceKey: DevicePreviewFixtures.physicalKey)
        await client.emit(.frame(DevicePreviewFixtures.frame(seq: 2)), deviceKey: DevicePreviewFixtures.physicalKey)
        await waitUntil("recovered") { model.frame?.seq == 2 }
        XCTAssertNil(model.stalledMessage)
    }

    func testStaleFramesAreDropped() async {
        let (model, client) = await makeLoaded()
        await streamLive(model, client, key: DevicePreviewFixtures.simKey, seq: 5)
        await client.emit(.frame(DevicePreviewFixtures.frame(seq: 4, width: 50, height: 50)), deviceKey: DevicePreviewFixtures.simKey)
        await client.emit(.frame(DevicePreviewFixtures.frame(seq: 6, width: 60, height: 120)), deviceKey: DevicePreviewFixtures.simKey)
        await waitUntil("seq 6") { model.frame?.seq == 6 }
        XCTAssertEqual(model.frame?.width, 60)
    }

    func testShutdownGatingAndFailureAlert() async {
        let (model, client) = await makeLoaded()
        XCTAssertTrue(model.canShutDown, "a simulator can be shut down without a stream or control")
        await client.setActionFailure(.transport("simctl: device busy"))
        await model.shutDownDevice()
        XCTAssertEqual(model.alert, DevicePreviewAlert(title: "Could not shut down device", message: "simctl: device busy"))
        XCTAssertFalse(model.isShuttingDown)

        let (physical, _) = await makeLoaded(initialKey: DevicePreviewFixtures.physicalKey)
        XCTAssertFalse(physical.canShutDown)
    }

    func testToolVersionsRetryHostAndEmptyThreadClose() async {
        var snapshot = DeviceServiceSnapshot.preview
        snapshot.hostStatuses["mbp"] = DeviceHostStatusRecord(status: .failed, detail: "ssh: connection refused")
        let (model, client) = await makeLoaded(snapshot: snapshot)
        XCTAssertEqual(model.snapshot?.retryableHosts.map(\.id), ["mbp"])
        await model.retry(host: DeviceHostRecord(id: "mbp", label: "MacBook Pro"))
        await model.checkToolVersions()
        let calls = await client.calls.filter { $0 == .retryHost("mbp") || $0 == .inspectTools }
        XCTAssertEqual(calls, [.retryHost("mbp"), .inspectTools])
        model.showToolVersions()
        XCTAssertEqual(model.alert?.title, "Device tool versions")
        XCTAssertTrue(model.alert?.message.contains("Device hub: installed 0.9.4; required 0.9.4; running 0.9.4.") == true)

        let empty = DeviceServiceSnapshot(hosts: [], devices: [], sessions: [])
        let (closing, _) = await makeLoaded(snapshot: empty)
        XCTAssertTrue(closing.shouldClose)
    }
}

// MARK: - Opt-in snapshot evidence

/// Writes 2x PNGs of the screen when GOAT_SNAPSHOT_DIR is set (TEST_RUNNER_GOAT_SNAPSHOT_DIR on an iOS Simulator
/// run). macOS renders with ImageRenderer; iOS renders through UIHostingController and CALayer like
/// ComposerPickerSnapshotTests, because iOS ImageRenderer draws UIKit-backed views such as Menu as placeholders.
/// Without the variable the case skips and nothing is written.
@MainActor
final class Wave11BDevicePreviewSnapshotTests: XCTestCase {
    private func outputDirectory() throws -> URL {
        guard let path = ProcessInfo.processInfo.environment["GOAT_SNAPSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set GOAT_SNAPSHOT_DIR (TEST_RUNNER_GOAT_SNAPSHOT_DIR on a simulator) to write evidence PNGs")
        }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func settle(_ condition: () -> Bool) async {
        for _ in 0..<20_000 where !condition() { await Task.yield() }
        XCTAssertTrue(condition(), "snapshot state never settled")
    }

    private func model(
        key: String, liveAccess: DeviceLiveAccessReading = .supported(.control), frameSize: CGSize?, inputConnected: Bool,
        controlsVisible: Bool, stalled: String? = nil, failure: String? = nil
    ) async -> DevicePreviewViewModel {
        let client = PreviewDevicePreviewClient(liveAccess: liveAccess)
        let timer = ManualTimer()
        let model = DevicePreviewViewModel(
            threadId: DeviceServiceSnapshot.previewThreadId, client: client, initialDeviceKey: key,
            sleeper: { _ in try await timer.park() }
        )
        await model.load()
        if liveAccess != .supported(.off) {
            await DevicePreviewFixtures.waitForStream(client, key: key)
            if let failure {
                await client.emit(.status(.error(failure)), deviceKey: key)
                await settle { model.streamStatus != .connecting }
            } else if let frameSize {
                await client.emit(.status(.streaming), deviceKey: key)
                await client.emit(.frame(DevicePreviewFrame(
                    seq: 1, width: Int(frameSize.width), height: Int(frameSize.height),
                    imageData: DevicePreviewFixtures.png(width: Int(frameSize.width), height: Int(frameSize.height))
                )), deviceKey: key)
                await client.emit(.inputConnected(inputConnected), deviceKey: key)
                await settle { model.displayedImage != nil && model.inputConnected == inputConnected }
                if let stalled {
                    await client.emit(.stalled(stalled), deviceKey: key)
                    await settle { model.stalledMessage != nil }
                }
            }
        }
        model.controlsVisible = controlsVisible
        return model
    }

    func testWriteDevicePreviewSnapshots() async throws {
        let directory = try outputDirectory()
        let phone = CGSize(width: 393, height: 852)
        let shots: [(String, CGSize, DevicePreviewViewModel)] = [
            ("streaming-controls", phone, await model(key: DevicePreviewFixtures.simKey, frameSize: CGSize(width: 1179, height: 2556), inputConnected: true, controlsVisible: true)),
            ("streaming-hidden", phone, await model(key: DevicePreviewFixtures.simKey, frameSize: CGSize(width: 1179, height: 2556), inputConnected: true, controlsVisible: false)),
            ("landscape-1440x900", phone, await model(key: DevicePreviewFixtures.emulatorKey, frameSize: CGSize(width: 1440, height: 900), inputConnected: false, controlsVisible: true)),
            ("view-only", phone, await model(key: DevicePreviewFixtures.emulatorKey, liveAccess: .supported(.view), frameSize: CGSize(width: 1080, height: 2400), inputConnected: true, controlsVisible: true)),
            ("physical-stalled", phone, await model(key: DevicePreviewFixtures.physicalKey, frameSize: CGSize(width: 1179, height: 2556), inputConnected: true, controlsVisible: false, stalled: "Physical iOS preview timed out.")),
            ("stream-error", phone, await model(key: DevicePreviewFixtures.simKey, frameSize: nil, inputConnected: false, controlsVisible: true, failure: DevicePreviewViewModel.bootstrapTimeoutMessage)),
            ("live-access-off", phone, await model(key: DevicePreviewFixtures.simKey, liveAccess: .supported(.off), frameSize: nil, inputConnected: false, controlsVisible: true)),
        ]
        var written: [String] = []
        for (theme, palette, scheme) in [("light", GoatColorPalette.light, ColorScheme.light), ("dark", GoatColorPalette.dark, ColorScheme.dark)] {
            for (name, size, model) in shots {
                let view = DevicePreviewScreenView(viewModel: model, onClose: {})
                    .environment(\.goatPalette, palette)
                    .environment(\.colorScheme, scheme)
                    .environment(\.devicePreviewPrefersFrostedBar, true)
                    .frame(width: size.width, height: size.height)
                let file = directory.appendingPathComponent("wave11b-device-preview-\(name)-\(theme)@2x.png")
                try render(view, size: size, scheme: scheme, to: file)
                written.append(file.lastPathComponent)
            }
        }
        for (_, _, model) in shots { model.stop() }
        XCTAssertEqual(written.count, 14)
    }

    private func render<V: View>(_ view: V, size: CGSize, scheme: ColorScheme, to url: URL) throws {
        #if canImport(UIKit)
        let controller = UIHostingController(rootView: view)
        controller.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        controller.safeAreaRegions = []
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = controller.overrideUserInterfaceStyle
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.frame = window.bounds
        controller.view.layoutIfNeeded()
        // Let SwiftUI finish its first layout pass (GeometryReader sizes) before drawing.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            controller.view.layer.render(in: context.cgContext)
        }
        try XCTUnwrap(image.pngData()).write(to: url)
        window.isHidden = true
        #else
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(size)
        let image = try XCTUnwrap(renderer.cgImage, "ImageRenderer produced no image for \(url.lastPathComponent)")
        XCTAssertEqual(image.width, Int(size.width) * 2)
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        #endif
    }
}
