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
        let expectedProjectTitle: String?
        let expectPendingApproval: Bool?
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
            let hasExpectedProject = cfg.expectedProjectTitle == nil
                || snapshot.threads.contains(where: { $0.projectName == cfg.expectedProjectTitle })
            let hasExpectedApproval = cfg.expectPendingApproval != true || !snapshot.inboxItems.isEmpty
            if snapshot.activeMachine?.status == .online
                && snapshot.threads.count >= cfg.expectedMinThreads
                && hasExpectedProject
                && hasExpectedApproval {
                break
            }
            // discipline-allow: test-fixed-sleep polling external scratch goat2-host Pen WebSocket under bounded 20s deadline
            try await Task.sleep(nanoseconds: 250_000_000)
        }

        // P1: UI reads online machine count (must be 1/1, not 0/1).
        XCTAssertEqual(snapshot.activeMachine?.status, .online, "Expected Pen socket to reach .online")
        XCTAssertEqual(
            snapshot.machines.filter { $0.status == .online }.count,
            1,
            "UI machine pill reads online count; expected 1/1 online"
        )
        // P2: Unique thread IDs, resolved project title (no raw UUID), idle rows NOT marked .needsApproval.
        XCTAssertGreaterThanOrEqual(
            snapshot.threads.count,
            cfg.expectedMinThreads,
            "Expected live HostFrame::CardChanged threads from scratch host, got \(snapshot.threads.count)"
        )
        XCTAssertEqual(
            Set(snapshot.threads.map(\.id)).count,
            snapshot.threads.count,
            "Thread list must have unique host-scoped IDs"
        )
        for thread in snapshot.threads {
            XCTAssertFalse(
                LiveGoatCoreClientFrames.looksLikeUUID(thread.projectName),
                "Thread '\(thread.title)' leaked raw project UUID '\(thread.projectName)' to UI"
            )
        }
        if let expectedProject = cfg.expectedProjectTitle {
            XCTAssertTrue(
                snapshot.threads.contains(where: { $0.projectName == expectedProject }),
                "Expected resolved projectName '\(expectedProject)', got \(snapshot.threads.map(\.projectName))"
            )
        }
        if let idleThread = snapshot.threads.first(where: { $0.title.contains("Real Hub Seed Thread 1") }) {
            XCTAssertNotEqual(
                idleThread.runState,
                .needsApproval,
                "Idle thread with JSON null needsYou must not render as Needs you"
            )
        }
        XCTAssertGreaterThan(client.ffiMetricsSnapshot().rustInternalEventsTotal, 0)

        // Path 3 & L8-01/L8-05: Thread feed via `subscribe_thread` + `read_page` with typed feed work log + real Dates.
        let targetThread = try XCTUnwrap(
            snapshot.threads.first(where: { $0.title.contains("Real Hub Seed Thread 1") }) ?? snapshot.threads.first
        )
        let detail = try await client.loadThreadDetail(threadID: targetThread.id, machineID: machine.id)
        XCTAssertEqual(detail.summary.id, targetThread.id)
        XCTAssertGreaterThanOrEqual(
            detail.messages.count,
            1,
            "Expected read_page to project seeded messages from real scratch host, got \(detail.messages.count)"
        )
        let feed = try XCTUnwrap(detail.feed, "Expected ThreadDetailSnapshot.feed to be populated for work-log folds")
        XCTAssertFalse(feed.entries.isEmpty, "Expected typed feed entries from real HostFrame::Page lines")

        // Path 4: Send message via Rust send-first outbox + canonical `send_input` -> server inputId, empty outbox, live thread_event!
        final class LiveEventLatch: @unchecked Sendable {
            private let lock = NSLock()
            private var seen = false
            func mark() { lock.withLock { seen = true } }
            var isSeen: Bool { lock.withLock { seen } }
        }
        let liveLatch = LiveEventLatch()
        let rawTargetThread = HostScopedThreadID.parse(targetThread.id)?.threadID ?? targetThread.id
        let threadObserver = NotificationCenter.default.addObserver(
            forName: .goatLiveThreadDidChange,
            object: nil,
            queue: nil
        ) { notif in
            if (notif.userInfo?["rawThreadId"] as? String) == rawTargetThread {
                liveLatch.mark()
            }
        }
        defer { NotificationCenter.default.removeObserver(threadObserver) }

        let sent = try await client.sendMessage(
            threadID: targetThread.id,
            text: "Hello from real-hub integration test",
            attachments: [],
            configuration: nil
        )
        XCTAssertEqual(sent.body, "Hello from real-hub integration test")
        XCTAssertFalse(sent.id.hasPrefix("local-"), "Expected real server inputId, got \(sent.id)")

        let eventDeadline = Date().addingTimeInterval(15.0)
        while Date() < eventDeadline && !liveLatch.isSeen {
            // discipline-allow: test-fixed-sleep waiting for real scratch goat2-host live thread_event over Pen WS
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        XCTAssertTrue(liveLatch.isSeen, "Expected live HostFrame::ThreadEvent notification after send_input")

        let afterSend = try await client.loadThreadDetail(threadID: targetThread.id, machineID: machine.id)
        XCTAssertTrue(afterSend.outboxEntries.isEmpty, "Expected delivered send_input to ack outbox cleanly")
        XCTAssertTrue(
            afterSend.messages.contains(where: { $0.body.contains("Hello from real-hub integration test") }),
            "Expected sent message in read_page after real send_input"
        )

        // Path 5: Real Inbox item count, deduplicated inline approval card (1 not 2), and `resolve_request` by raw requestId.
        if cfg.expectPendingApproval == true {
            XCTAssertGreaterThanOrEqual(snapshot.inboxItems.count, 1, "Expected live Inbox item from real pending approval")
            let approvalThread = try XCTUnwrap(
                snapshot.threads.first(where: { $0.title.contains("Approval Thread") }),
                "Expected seeded Approval Thread in workspace threads"
            )
            let approvalDetail = try await client.loadThreadDetail(threadID: approvalThread.id, machineID: machine.id)
            let inlineApprovals = approvalDetail.messages.compactMap(\.inlineApproval)
            XCTAssertEqual(
                inlineApprovals.count,
                1,
                "Pending approval must render once (not duplicated); got ids=\(inlineApprovals.map(\.decisionID)) messages=\(approvalDetail.messages.map { "\($0.id):\($0.authorLabel):\($0.inlineApproval?.decisionID ?? "none")" })"
            )
            let rawRequestID = try XCTUnwrap(inlineApprovals.first?.decisionID)
            do {
                try await client.resolveDecision(decisionID: rawRequestID, action: .approve)
            } catch {
                XCTFail("resolveDecision(\(rawRequestID), .approve) threw: \(error)")
                throw error
            }

            let inboxClearDeadline = Date().addingTimeInterval(15.0)
            var cleared = false
            while Date() < inboxClearDeadline {
                await client.waitForDrainIdle()
                let refreshed = try await client.loadWorkspaceSnapshot()
                if refreshed.inboxItems.isEmpty {
                    cleared = true
                    break
                }
                // discipline-allow: test-fixed-sleep polling real host Inbox frame after resolve_request
                try await Task.sleep(nanoseconds: 250_000_000)
            }
            XCTAssertTrue(cleared, "Expected real goat2-host Inbox to clear after resolve_request(\(rawRequestID), accept)")
        }
    }
}
