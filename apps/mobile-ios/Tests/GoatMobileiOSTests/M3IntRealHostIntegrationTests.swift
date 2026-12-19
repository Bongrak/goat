import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// Live integration test driving the real compiled `GoatClientCore` UniFFI library (`UniFFINativeClientBridge`
/// + `LiveGoatCoreClient`) against an isolated scratch `goat2-host` on the `dev` Pen channel.
///
/// Activated when `GOAT_REAL_HOST_E2E_JSON` points to a JSON file containing
/// `{ "pairUrl": "goat2-native-dev://pair?pen=...", "environmentId": "...", "expectedMinThreads": 1 }`.
/// Skips cleanly in offline unit test runs when the env var is unset.
final class M3IntRealHostIntegrationTests: XCTestCase {
    private struct HarnessConfig: Decodable {
        let pairUrl: String
        let redPairUrl: String?
        let environmentId: String
        let expectedMinThreads: Int
    }

    private func loadConfigOrSkip() throws -> HarnessConfig {
        guard let path = ProcessInfo.processInfo.environment["GOAT_REAL_HOST_E2E_JSON"], !path.isEmpty else {
            throw XCTSkip("Set GOAT_REAL_HOST_E2E_JSON to run against an isolated scratch goat2-host.")
        }
        guard UniFFINativeClientBridge.isAvailable else {
            XCTFail("UniFFINativeClientBridge.isAvailable is false; link Vendor/GoatClientCoreFFI.xcframework first.")
            throw XCTSkip("GoatClientCore not linked")
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        return try JSONDecoder().decode(HarnessConfig.self, from: data)
    }

    /// Reproduces the exact pre-fix iOS 4401 failure against a real isolated scratch `goat2-host`:
    /// dialling `service: "goat"` instead of `"goat2"` is immediately refused by the Pen node with
    /// `ERR_PEN_REFUSED: the node refused this phone (4401)` before `POST /api/pen/pair` runs.
    func testPreFixServiceGoatFailsWith4401AgainstRealScratchHost() throws {
        let cfg = try loadConfigOrSkip()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("goat-real-host-red-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let bridge = try UniFFINativeClientBridge(
            conversationsDBPath: tempDir.appendingPathComponent("conversations.sqlite").path,
            shellStorePath: tempDir.appendingPathComponent("shell-store.sqlite").path,
            penChannel: .dev
        )
        let parsed = try PairingLinkParser.parse(cfg.redPairUrl ?? cfg.pairUrl, compiledRelays: bridge.compiledRelays())
        guard case .penQR(let qr) = parsed else {
            return XCTFail("Expected binary Pen QR payload")
        }
        let identity = try bridge.newPhoneIdentity()
        let brokenDial = PenPairingDialRequest(
            nodeID: qr.nodeID,
            remoteNoisePubB64: qr.serverNoisePubB64,
            secretB64: qr.secretB64,
            localNoiseKeyB64: identity.noiseKeyB64,
            relays: qr.relays.isEmpty ? bridge.compiledRelays() : qr.relays,
            direct: qr.direct,
            service: "goat",
            timeoutMs: 20_000
        )

        do {
            let opened = try bridge.pairOpen(request: brokenDial)
            bridge.pairClose(handleID: opened.handleID)
            XCTFail("Expected service=\"goat\" pairOpen to be refused with 4401, but it succeeded")
        } catch {
            let desc = String(describing: error)
            XCTAssertTrue(
                desc.contains("ERR_PEN_REFUSED") && desc.contains("4401"),
                "Expected ERR_PEN_REFUSED (4401) for service=\"goat\", got: \(desc)"
            )
        }
    }

    /// Proves the fixed client sequence end-to-end against a real isolated scratch `goat2-host`:
    /// `pairOpen(service: "goat2")` -> `POST /api/pen/pair` -> host accept -> `200` ->
    /// `PenTransportManager.openSocket(service: "goat2", wsPath: "/ws", localSignKeyB64: "")` ->
    /// `phone_hello` + `subscribe_cards` + `subscribe_inbox` -> connected socket + live thread list.
    func testFixedClientSequencePairsConnectsAndLoadsThreadsAgainstRealScratchHost() async throws {
        let cfg = try loadConfigOrSkip()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("goat-real-host-green-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let bridge = try UniFFINativeClientBridge(
            conversationsDBPath: tempDir.appendingPathComponent("conversations.sqlite").path,
            shellStorePath: tempDir.appendingPathComponent("shell-store.sqlite").path,
            penChannel: .dev
        )
        let store = NativePairedMachineStore(backend: InMemoryKeychainForRealHub())
        let client = LiveGoatCoreClient(bridge: bridge, identity: .dev, machineStore: store)

        let machine = try await client.pairMachine(input: .pairingURI(cfg.pairUrl))
        XCTAssertEqual(machine.id, cfg.environmentId)

        let deadline = Date().addingTimeInterval(20.0)
        var snapshot = try await client.loadWorkspaceSnapshot()
        while Date() < deadline {
            await client.waitForDrainIdle()
            snapshot = try await client.loadWorkspaceSnapshot()
            if snapshot.activeMachine?.status == .online && snapshot.threads.count >= cfg.expectedMinThreads {
                break
            }
            // discipline-allow: test-fixed-sleep polling external scratch goat2-host Pen WebSocket under bounded 20s deadline
            try await Task.sleep(nanoseconds: 250_000_000)
        }

        XCTAssertEqual(snapshot.activeMachine?.status, .online, "Expected Pen socket to reach .online")
        XCTAssertGreaterThanOrEqual(
            snapshot.threads.count,
            cfg.expectedMinThreads,
            "Expected live HostFrame::CardChanged threads from scratch host, got \(snapshot.threads.count)"
        )
        XCTAssertGreaterThan(client.ffiMetricsSnapshot().rustInternalEventsTotal, 0)

        // Path 3: Thread feed via `subscribe_thread` + `read_page` against real scratch host.
        let targetThread = try XCTUnwrap(snapshot.threads.first(where: { $0.title.contains("Real Hub Seed Thread") }) ?? snapshot.threads.first)
        let detail = try await client.loadThreadDetail(threadID: targetThread.id, machineID: machine.id)
        XCTAssertEqual(detail.summary.id, targetThread.id)
        XCTAssertGreaterThanOrEqual(
            detail.messages.count,
            1,
            "Expected read_page to project seeded messages from real scratch host, got \(detail.messages.count)"
        )

        // Path 4: Send message via Rust send-first outbox + canonical `send_input` against real scratch host.
        let sent = try await client.sendMessage(
            threadID: targetThread.id,
            text: "Hello from real-hub integration test",
            attachments: [],
            configuration: nil
        )
        XCTAssertEqual(sent.body, "Hello from real-hub integration test")
        let afterSend = try await client.loadThreadDetail(threadID: targetThread.id, machineID: machine.id)
        XCTAssertTrue(
            afterSend.messages.contains(where: { $0.body.contains("Hello from real-hub integration test") }),
            "Expected sent message in read_page after real send_input"
        )
    }
}
