import Foundation
import XCTest
@testable import GoatMobileiOSCore

// MARK: - Deterministic Fake NativeClientBridge

private final class FakeNativeClientBridge: NativeClientBridgeProtocol, @unchecked Sendable {
    struct RecordedRPC: Equatable {
        let environmentID: String
        let socketID: String
        let method: String
        let paramsJSON: String
    }

    private let lock = NSLock()
    var wakeCallback: (@Sendable () -> Void)?
    var pendingBatches: [NativeChangeBatch] = []
    var openedSockets: [PenOpenSocketRequest] = []
    var closedSockets: [String] = []
    var rawFramesSent: [(socketID: String, text: String)] = []
    var subscribedTopics: [(environmentID: String, topic: String)] = []
    var recordedRPCs: [RecordedRPC] = []
    var rpcResponder: (@Sendable (_ method: String, _ paramsJSON: String) -> (ok: Bool, resultJSON: String?, error: String?))?
    var pairHttpResponder: (@Sendable (_ method: String, _ path: String, _ body: String?) -> PenPairingHttpResponse)?
    var shellCards: [NativeShellCardRecord] = []
    var activityItems: [NativeActivityItemRecord] = []
    var markdownOverride: String?
    var outboxEntries: [NativeOutboxEntryRecord] = []
    var activeSurfaces: [NativeClientSurface] = []
    var quiesceReport = NativeQuiesceReport(totalOpenConnectionsAfter: 0, safeToSuspend: true)
    var throwOnQuiesce = false
    var nextReqSeq = 0

    func subscribeWake(_ onWake: @escaping @Sendable () -> Void) throws -> UInt64 {
        lock.withLock { wakeCallback = onWake }
        return 1
    }

    func unsubscribeWake(token: UInt64) {
        lock.withLock { wakeCallback = nil }
    }

    func triggerWake(with batch: NativeChangeBatch) {
        let cb = lock.withLock { () -> (@Sendable () -> Void)? in
            pendingBatches.append(batch)
            return wakeCallback
        }
        cb?()
    }

    func drainChanges(maxItems: UInt32) -> NativeChangeBatch {
        lock.withLock {
            guard !pendingBatches.isEmpty else {
                return NativeChangeBatch(changes: [], hasMore: false)
            }
            return pendingBatches.removeFirst()
        }
    }

    func setActiveSurface(_ surface: NativeClientSurface) {
        lock.withLock { activeSurfaces.append(surface) }
    }

    func metricsSnapshot() -> FfiBoundaryMetricsSnapshot {
        FfiBoundaryMetricsSnapshot(
            rustInternalEventsTotal: 42,
            ffiDrainBatchesTotal: 3,
            ffiDrainItemsTotal: 5,
            ffiDrainBytesTotal: 1024,
            ffiWakeSignalsTotal: 2,
            ffiWakeSignalsCoalesced: 1,
            rpcRequestsSentTotal: UInt64(lock.withLock { recordedRPCs.count }),
            rpcResponsesReceivedTotal: UInt64(lock.withLock { recordedRPCs.count }),
            quiesceCount: 1,
            activeOpenConnections: 0,
            activeSurface: "workspace"
        )
    }

    func canonicalMethodName(_ method: String) -> String { method }

    func openManagedSocket(environmentID: String, request: PenOpenSocketRequest) throws {
        lock.withLock { openedSockets.append(request) }
    }

    func closeManagedSocket(socketID: String, reason: String) {
        lock.withLock { closedSockets.append(socketID) }
    }

    func sendRawText(socketID: String, text: String) throws {
        lock.withLock { rawFramesSent.append((socketID, text)) }
    }

    func sendRpcRequest(
        socketID: String,
        environmentID: String,
        method: String,
        paramsJSON: String,
        timeoutMs: UInt64?
    ) throws -> String {
        let (reqID, responder) = lock.withLock { () -> (String, (@Sendable (String, String) -> (ok: Bool, resultJSON: String?, error: String?))?) in
            nextReqSeq += 1
            let id = "req-\(nextReqSeq)"
            recordedRPCs.append(RecordedRPC(environmentID: environmentID, socketID: socketID, method: method, paramsJSON: paramsJSON))
            return (id, rpcResponder)
        }
        if let responder {
            let reply = responder(method, paramsJSON)
            triggerWake(with: NativeChangeBatch(
                changes: [.rpcResponseReceived(
                    environmentID: environmentID,
                    requestID: reqID,
                    ok: reply.ok,
                    resultJSON: reply.resultJSON,
                    errorCode: reply.ok ? nil : "500",
                    errorMessage: reply.error
                )],
                hasMore: false
            ))
        }
        return reqID
    }

    func subscribeTopic(socketID: String, environmentID: String, topic: String, cursor: String?) throws {
        lock.withLock { subscribedTopics.append((environmentID, topic)) }
    }

    func newPhoneIdentity() throws -> PenPhoneIdentityRecord {
        PenPhoneIdentityRecord(noiseKeyB64: "bG9jYWxub2lzZWtleQ==", noisePubB64: "bm9pc2VwdWI=", signPubB64: "c2lnbnB1Yg==")
    }

    func phoneIdentity(fromNoiseKeyB64 noiseKeyB64: String) throws -> PenPhoneIdentityRecord {
        PenPhoneIdentityRecord(noiseKeyB64: noiseKeyB64, noisePubB64: "bm9pc2VwdWI=", signPubB64: "c2lnbnB1Yg==")
    }

    func pairOpen(request: PenPairingDialRequest) throws -> PenPairingOpenedRecord {
        PenPairingOpenedRecord(handleID: "pair-1", sasCode: "123456")
    }

    func pairHttp(handleID: String, method: String, path: String, bodyText: String?, timeoutMs: UInt32) throws -> PenPairingHttpResponse {
        if let responder = lock.withLock({ pairHttpResponder }) {
            return responder(method, path, bodyText)
        }
        return PenPairingHttpResponse(status: 200, bodyText: "{\"status\":\"approved\",\"environmentId\":\"env-mbp\",\"hostName\":\"MacBook Pro\"}")
    }

    func pairClose(handleID: String) {}

    func queryShellCards(environmentID: String?, limit: UInt32) throws -> [NativeShellCardRecord] {
        lock.withLock {
            guard let environmentID else { return shellCards }
            return shellCards.filter { $0.environmentID == environmentID }
        }
    }

    func listActivityItems(environmentID: String?) throws -> [NativeActivityItemRecord] {
        lock.withLock {
            guard let environmentID else { return activityItems }
            return activityItems.filter { $0.environmentID == environmentID }
        }
    }

    func activeMarkdownSnapshot(environmentID: String, threadID: String) -> String? {
        lock.withLock { markdownOverride }
    }

    func enqueueOutbox(
        entryID: String, clientRequestID: String, environmentID: String, scopeID: String,
        kind: NativeOutboxKind, payloadJSON: String, attachmentPaths: [String]
    ) throws -> NativeOutboxEntryRecord {
        let rec = NativeOutboxEntryRecord(
            entryID: entryID, clientRequestID: clientRequestID, environmentID: environmentID,
            scopeID: scopeID, kind: kind, payloadJSON: payloadJSON, status: "queued"
        )
        lock.withLock { outboxEntries.append(rec) }
        return rec
    }

    func listOutbox(environmentID: String, scopeID: String) throws -> [NativeOutboxEntryRecord] {
        lock.withLock { outboxEntries.filter { $0.environmentID == environmentID && $0.scopeID == scopeID } }
    }

    func cancelOutbox(entryID: String) throws -> Bool {
        lock.withLock { outboxEntries.removeAll { $0.entryID == entryID } }
        return true
    }

    func retryOutbox(entryID: String) throws -> Bool { true }
    func pauseWrites() -> NativeLifecycleReport { NativeLifecycleReport(lifecycleGeneration: 1, openConnections: 1) }

    func quiesceAndClose(generation: UInt64, deadlineMs: UInt32) throws -> NativeQuiesceReport {
        if lock.withLock({ throwOnQuiesce }) {
            throw GoatCoreError.rpcFailure(message: "quiesce failed")
        }
        return lock.withLock { quiesceReport }
    }

    func willEnterForeground() -> NativeLifecycleReport { NativeLifecycleReport(lifecycleGeneration: 2, openConnections: 0) }
    func didBecomeActive() -> NativeLifecycleReport { NativeLifecycleReport(lifecycleGeneration: 2, openConnections: 0) }
    func trimMemory() -> NativeTrimReport { NativeTrimReport(freedBytes: 512) }
}

private final class InMemoryKeychainForRealHub: KeychainStorageBackend, @unchecked Sendable {
    private let lock = NSLock()
    var values: [String: Data] = [:]

    private func slot(_ service: String, _ account: Data) -> String {
        "\(service)::\(String(decoding: account, as: UTF8.self))"
    }

    func copyMatching(_ query: LegacyKeychainLookupQuery) -> KeychainLookupOutcome {
        lock.withLock {
            if let data = values[slot(query.service, query.accountData)] { return .found(data) }
            return .notFound
        }
    }

    func upsert(_ item: NativeKeychainWriteItem) -> OSStatus {
        lock.withLock { values[slot(item.service, item.accountData)] = item.valueData }
        return errSecSuccess
    }

    func addIfAbsent(_ item: NativeKeychainWriteItem) -> OSStatus {
        lock.withLock {
            let key = slot(item.service, item.accountData)
            if values[key] != nil { return errSecDuplicateItem }
            values[key] = item.valueData
            return errSecSuccess
        }
    }

    func delete(_ query: LegacyKeychainLookupQuery) -> OSStatus {
        lock.withLock { _ = values.removeValue(forKey: slot(query.service, query.accountData)) }
        return errSecSuccess
    }
}

private final class MutableProtectedDataProvider: ProtectedDataAvailabilityProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var available: Bool
    private var handlers: [@Sendable () -> Void] = []

    init(initial: Bool) { self.available = initial }

    var isProtectedDataAvailable: Bool {
        lock.withLock { available }
    }

    func observeAvailability(_ handler: @escaping @Sendable () -> Void) -> AnyObject {
        lock.withLock { handlers.append(handler) }
        return NSObject()
    }

    func unlock() {
        let callbacks = lock.withLock { () -> [@Sendable () -> Void] in
            available = true
            return handlers
        }
        for cb in callbacks { cb() }
    }
}

private final class NoOpBgTaskRunner: SuspensionBackgroundTaskRunner, @unchecked Sendable {
    func begin(name: String, expiration: @escaping @Sendable () -> Void) -> Int? { 1 }
    func end(_ taskID: Int) {}
}

// MARK: - M3-INT iOS Real-Hub End-to-End & Security Tests

final class M3IntiOSRealHubTests: XCTestCase {
    private func buildSamplePenQrV2Base64URL(
        relay: String = "wss://158-180-76-7.sslip.io",
        directIPv4: [UInt8] = [100, 64, 1, 9],
        directPort: UInt16 = 47021,
        expiresAt: UInt32 = UInt32(Date().timeIntervalSince1970) + 600
    ) -> String {
        var bytes: [UInt8] = [2] // v2
        bytes.append(contentsOf: Array(repeating: 0x11, count: 16)) // nodeId (16 bytes -> 26 base32 chars)
        bytes.append(contentsOf: Array(repeating: 0x22, count: 32)) // serverNoisePub
        bytes.append(contentsOf: Array(repeating: 0x33, count: 32)) // secret (32 bytes)
        bytes.append(UInt8((expiresAt >> 24) & 0xFF))
        bytes.append(UInt8((expiresAt >> 16) & 0xFF))
        bytes.append(UInt8((expiresAt >> 8) & 0xFF))
        bytes.append(UInt8(expiresAt & 0xFF))
        let relayASCII = Array(relay.utf8)
        bytes.append(1) // 1 relay
        bytes.append(UInt8(relayASCII.count))
        bytes.append(contentsOf: relayASCII)
        bytes.append(1) // 1 direct addr
        bytes.append(4) // IPv4
        bytes.append(contentsOf: directIPv4)
        bytes.append(UInt8((directPort >> 8) & 0xFF))
        bytes.append(UInt8(directPort & 0xFF))
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    func testPairingLinkParserDecodesPenQrV2AndRejectsSmugglingAndEmptyAllowlist() throws {
        let b64 = buildSamplePenQrV2Base64URL()
        let link = "goat2://pair?pen=\(b64)"
        let parsed = try PairingLinkParser.parse(link)
        guard case .penQR(let qr) = parsed else {
            return XCTFail("Expected .penQR")
        }
        XCTAssertEqual(qr.version, 2)
        XCTAssertEqual(qr.relays, ["wss://158-180-76-7.sslip.io"])
        XCTAssertEqual(qr.direct, ["100.64.1.9:47021"])
        XCTAssertEqual(qr.inferredRouteKind, .tailscaleDirect)

        // Fail closed on empty compiled relay allowlist!
        XCTAssertThrowsError(try PairingLinkParser.parse(link, compiledRelays: []))
        // Reject scheme smuggling inside `url=`!
        XCTAssertThrowsError(try PairingLinkParser.parse("goat2://host?url=file:///etc/passwd"))
        XCTAssertThrowsError(try PairingLinkParser.parse("goat2://host?url=javascript:alert(1)"))
        // Reject public domain starting with `fd` over cleartext HTTP (IPv6 ULA check requires `:`)!
        XCTAssertThrowsError(try PairingLinkParser.parse("http://fd-evil.com/pair"))
        // Allow localhost / LAN / Tailscale HTTP
        XCTAssertNoThrow(try PairingLinkParser.parse("http://100.64.1.9:8787/pair#token=abc%26def"))
    }

    func testAllFivePriorityRealHubPathsEndToEnd() async throws {
        let bridge = FakeNativeClientBridge()
        let keychain = InMemoryKeychainForRealHub()
        let store = NativePairedMachineStore(backend: keychain)
        let client = LiveGoatCoreClient(bridge: bridge, identity: .preview, machineStore: store)

        bridge.rpcResponder = { method, _ in
            switch method {
            case "list_bots":
                return (true, "{\"bots\":[{\"id\":\"bot-1\",\"name\":\"Builder\",\"status\":\"idle\"}]}", nil)
            case "read_page":
                return (true, "{\"lines\":[{\"seq\":7,\"type\":\"user\",\"text\":\"hello\"},{\"seq\":8,\"type\":\"assistant\",\"text\":\"hi there\"}]}", nil)
            default:
                return (true, "{\"ok\":true}", nil)
            }
        }

        // Path 1: Pairing over Pen QR v2 -> POST /api/pen/pair -> openManagedSocket(localSignKeyB64: "", service: "goat2", wsPath: "/ws")
        let qrURL = "goat2://pair?pen=\(buildSamplePenQrV2Base64URL())"
        let machine = try await client.pairMachine(input: .qrPayload(qrURL))
        XCTAssertEqual(machine.id, "env-mbp")
        XCTAssertEqual(machine.name, "MacBook Pro")
        XCTAssertEqual(bridge.openedSockets.count, 1)
        XCTAssertEqual(bridge.openedSockets[0].localSignKeyB64, "")
        XCTAssertEqual(bridge.openedSockets[0].service, "goat2")
        XCTAssertEqual(bridge.openedSockets[0].wsPath, "/ws")
        XCTAssertTrue(bridge.subscribedTopics.contains(where: { $0.topic == "cards" }))
        XCTAssertTrue(bridge.subscribedTopics.contains(where: { $0.topic == "inbox" }))

        // Path 2: Thread list + Inbox population from hot-shell cards & listActivityItems
        bridge.shellCards = [
            NativeShellCardRecord(
                environmentID: "env-mbp", threadID: "thr-1", title: "Real Hub Thread",
                projectName: "goat", previewText: "Latest output", status: "running",
                running: true, needsYou: false, archived: false, pinned: true,
                ownedAgent: true, unreadCount: 2, updatedAtMs: Int64(Date().timeIntervalSince1970 * 1000)
            ),
        ]
        bridge.activityItems = [
            NativeActivityItemRecord(
                id: "req-approve-1", environmentID: "env-mbp", threadID: "thr-1",
                title: "Approve git push", summary: "Push to origin", bucket: "needs_you",
                reason: "approval", unread: true, snoozedUntilMs: nil,
                updatedAtMs: Int64(Date().timeIntervalSince1970 * 1000)
            ),
        ]
        let ws = try await client.loadWorkspaceSnapshot()
        XCTAssertEqual(ws.threads.count, 1)
        XCTAssertEqual(ws.threads[0].id, "env-mbp::thr-1")
        XCTAssertEqual(ws.threads[0].machineID, "env-mbp")
        XCTAssertEqual(ws.inboxItems.count, 1)
        XCTAssertEqual(ws.needsYouCount, 1)
        XCTAssertEqual(ws.bots.count, 1)

        // Path 3: Thread feed (`read_page` sends `before`, projects `lines` + active Markdown tail)
        bridge.markdownOverride = "Streaming delta..."
        let detail = try await client.loadThreadDetail(threadID: "env-mbp::thr-1", machineID: "env-mbp")
        XCTAssertEqual(detail.messages.count, 3)
        XCTAssertEqual(detail.messages[0].body, "hello")
        XCTAssertEqual(detail.messages[2].body, "Streaming delta...")
        let readPageRPC = try XCTUnwrap(bridge.recordedRPCs.first(where: { $0.method == "read_page" }))
        XCTAssertTrue(readPageRPC.paramsJSON.contains("\"before\":9007199254740991"))

        // Path 4: Send-first outbox + `send_input` with canonical `InputMode` + `cancel_queued` with `threadId` & `inputId`
        _ = try await client.sendMessage(
            threadID: "env-mbp::thr-1",
            text: "ship it",
            attachments: [],
            configuration: ComposerConfiguration(mode: .plan)
        )
        let sendRPC = try XCTUnwrap(bridge.recordedRPCs.first(where: { $0.method == "send_input" }))
        XCTAssertTrue(sendRPC.paramsJSON.contains("\"mode\":\"collect\""))
        XCTAssertEqual(bridge.outboxEntries.filter { $0.kind == .threadMessage }.count, 1)
        let entryID = bridge.outboxEntries[0].entryID
        try await client.cancelOutboxMessage(entryID: entryID)
        let cancelRPC = try XCTUnwrap(bridge.recordedRPCs.first(where: { $0.method == "cancel_queued" }))
        XCTAssertTrue(cancelRPC.paramsJSON.contains("\"inputId\":\"\(entryID)\""))
        XCTAssertTrue(cancelRPC.paramsJSON.contains("\"threadId\":\"thr-1\""))

        // Path 5: Inbox resolve_request (`outcome` + `threadId`), snooze_thread (RFC3339 `snoozedUntil`), mark_read (`seq`)
        try await client.resolveDecision(decisionID: "req-approve-1", action: .approve)
        let resolveRPC = try XCTUnwrap(bridge.recordedRPCs.first(where: { $0.method == "resolve_request" }))
        XCTAssertTrue(resolveRPC.paramsJSON.contains("\"outcome\":\"accept\""))
        XCTAssertTrue(resolveRPC.paramsJSON.contains("\"threadId\":\"thr-1\""))

        try await client.snoozeInboxItem(itemID: "req-approve-1", durationLabel: "1h")
        let snoozeRPC = try XCTUnwrap(bridge.recordedRPCs.first(where: { $0.method == "snooze_thread" }))
        XCTAssertTrue(snoozeRPC.paramsJSON.contains("\"snoozedUntil\""))
        XCTAssertFalse(snoozeRPC.paramsJSON.contains("\"duration\""))

        try await client.markInboxItemRead(itemID: "req-approve-1")
        let markReadRPC = try XCTUnwrap(bridge.recordedRPCs.first(where: { $0.method == "mark_read" }))
        XCTAssertTrue(markReadRPC.paramsJSON.contains("\"seq\":8"))

        // M4-A closed wire schemas + fire-and-forget `terminal_input` + `pull_request_submit_review`
        _ = try await client.loadDiffSnapshot(threadID: "env-mbp::thr-1", scope: .workingTree)
        let diffRPC = try XCTUnwrap(bridge.recordedRPCs.first(where: { $0.method == "vcs_diff" }))
        XCTAssertTrue(diffRPC.paramsJSON.contains("\"scope\":\"uncommitted\""))

        _ = try await client.sendTerminalInput(sessionID: "term-1", input: "ls\n")
        XCTAssertTrue(bridge.rawFramesSent.contains(where: { $0.text.contains("\"type\":\"terminal_input\"") }))

        _ = try await client.performPullRequestAction(prID: "goat-si/goat#6558", action: .approve(expectedHeadSHA: "abc123"))
        XCTAssertTrue(bridge.recordedRPCs.contains(where: { $0.method == "pull_request_submit_review" }))
    }

    func testOfflineApprovalEnqueuesOfflineApprovalKindAndDisconnectResubscribes() async throws {
        let bridge = FakeNativeClientBridge()
        let store = NativePairedMachineStore(backend: InMemoryKeychainForRealHub())
        let client = LiveGoatCoreClient(bridge: bridge, identity: .preview, machineStore: store)
        bridge.rpcResponder = { _, _ in (true, "{\"lines\":[]}", nil) }

        _ = try await client.pairMachine(input: .qrPayload("goat2://pair?pen=\(buildSamplePenQrV2Base64URL())"))
        _ = try await client.loadThreadDetail(threadID: "env-mbp::thr-1", machineID: "env-mbp")
        XCTAssertEqual(bridge.subscribedTopics.filter { $0.topic == "thread:thr-1" }.count, 1)

        // Simulate disconnect -> must clear subscribedThreads & enqueue offlineApproval when resolving offline!
        bridge.triggerWake(with: NativeChangeBatch(
            changes: [.socketStateChanged(environmentID: "env-mbp", state: "disconnected", detail: "eof")],
            hasMore: false
        ))
        await client.waitForDrainIdle()

        bridge.activityItems = [
            NativeActivityItemRecord(
                id: "req-off-1", environmentID: "env-mbp", threadID: "thr-1",
                title: "Offline approval", summary: "Run cmd", bucket: "needs_you",
                reason: "approval", unread: true, snoozedUntilMs: nil, updatedAtMs: 0
            ),
        ]
        try await client.resolveDecision(decisionID: "req-off-1", action: .approve)
        XCTAssertEqual(bridge.outboxEntries.last?.kind, .offlineApproval)

        // Reconnect and verify thread re-subscribes!
        _ = try await client.reconnectMachine(id: "env-mbp")
        _ = try await client.loadThreadDetail(threadID: "env-mbp::thr-1", machineID: "env-mbp")
        XCTAssertEqual(bridge.subscribedTopics.filter { $0.topic == "thread:thr-1" }.count, 2)
    }

    func testSuspensionParticipantFailsClosedAndPreservesActiveSurface() {
        let bridge = FakeNativeClientBridge()
        let participant = NativeClientSuspensionParticipant(bridge: bridge)
        let threadSurface = NativeClientSurface.thread(environmentID: "env-mbp", threadID: "thr-9")
        participant.recordForegroundSurface(threadSurface)

        bridge.quiesceReport = NativeQuiesceReport(totalOpenConnectionsAfter: 0, safeToSuspend: false)
        participant.quiesceAndClose(generation: 1, deadlineMs: 1500)
        XCTAssertGreaterThanOrEqual(participant.openConnectionCount, 1)

        bridge.throwOnQuiesce = true
        participant.quiesceAndClose(generation: 2, deadlineMs: 1500)
        XCTAssertGreaterThanOrEqual(participant.openConnectionCount, 1)

        bridge.throwOnQuiesce = false
        bridge.quiesceReport = NativeQuiesceReport(totalOpenConnectionsAfter: 0, safeToSuspend: true)
        participant.quiesceAndClose(generation: 3, deadlineMs: 1500)
        XCTAssertEqual(participant.openConnectionCount, 0)

        participant.didBecomeActive()
        XCTAssertEqual(bridge.activeSurfaces.last, threadSurface)
    }

    func testBootstrapDefersSQLiteUntilPostCutoverAndMigratesV0AndOutboxDEK() async throws {
        let keychain = InMemoryKeychainForRealHub()
        // Seed legacy `goat.connections` v0 and its offline outbox DEK in Expo `app:no-auth` service.
        let v0JSON = "[{\"environmentId\":\"env-legacy-1\",\"label\":\"Old Mac\"}]"
        let dekKey = LegacyExpoSecureStoreKeys.offlineOutboxDekKey(
            encodedEnvironmentID: LegacyExpoSecureStoreKeys.encodeSecureKeySegment("env-legacy-1")
        )
        _ = keychain.upsert(NativeKeychainWriteItem(
            service: "app:no-auth", logicalKey: LegacyExpoSecureStoreKeys.legacyConnectionsV0,
            valueData: Data(v0JSON.utf8), accessGroup: nil, accessibility: .whenUnlocked
        ))
        _ = keychain.upsert(NativeKeychainWriteItem(
            service: "app:no-auth", logicalKey: dekKey,
            valueData: Data("dek-secret-base64".utf8), accessGroup: nil, accessibility: .whenUnlocked
        ))

        let tempCache = FileManager.default.temporaryDirectory.appendingPathComponent("goat-bootstrap-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempCache) }

        final class Counter: @unchecked Sendable {
            private let lock = NSLock()
            var count = 0
            func inc() { lock.withLock { count += 1 } }
        }
        let bridgeInits = Counter()
        let provider = MutableProtectedDataProvider(initial: false)
        let gate = ProtectedDataGate(provider: provider)
        let bootstrap = GoatAppBootstrap(
            identity: .preview,
            protectedDataGate: gate,
            taskRunner: NoOpBgTaskRunner(),
            keychainBackend: keychain,
            cacheDirectoryOverride: tempCache,
            bridgeFactory: { _, _, _ in
                bridgeInits.inc()
                return FakeNativeClientBridge()
            }
        )

        // Accessing `coreClient` while locked MUST NOT open SQLite or invoke bridgeFactory!
        let client = bootstrap.coreClient
        XCTAssertEqual(bridgeInits.count, 0)
        do {
            _ = try await client.loadWorkspaceSnapshot()
            XCTFail("Expected cutover gate to block while device is locked")
        } catch {
            XCTAssertEqual(bridgeInits.count, 0)
        }

        // Unlock -> migration succeeds for BOTH `goat.connections` v0 and outbox DEK -> bridge initializes ONCE post-cutover!
        provider.unlock()
        _ = try await client.loadWorkspaceSnapshot()
        XCTAssertEqual(bridgeInits.count, 1)
        let state = await bootstrap.currentCutoverMigrationState()
        guard case .completed(let report) = state else {
            return XCTFail("Expected .completed migration state, got \(state)")
        }
        XCTAssertTrue(report.migratedKeys.contains(LegacyExpoSecureStoreKeys.legacyConnectionsV0))
        XCTAssertTrue(report.migratedKeys.contains(dekKey))
        XCTAssertTrue(bootstrap.suspensionCoordinator.isQuiescent)
    }

    func testPreviewGoatCoreClientUsesRealMachineIDOnLaunchBotPrompt() async throws {
        let machine = MachineSummary(
            id: "env-mbp-real-42",
            name: "MacBook Pro Display Name",
            transportLabel: "Tailscale Direct",
            status: .online,
            activeThreadCount: 1
        )
        let bot = BotRosterItem(
            id: "bot-distinct",
            name: "Builder",
            roleSummary: "CI",
            machineName: machine.name,
            activityState: .idle,
            needsYou: false,
            unreadCount: 0,
            activeThreadID: nil
        )
        let customSnapshot = WorkspaceSnapshot(
            accountInitials: "G2",
            activeMachine: machine,
            machines: [machine],
            bots: [bot],
            threads: [],
            inboxItems: [],
            librarySections: []
        )
        let preview = PreviewGoatCoreClient(snapshot: customSnapshot)
        let thread = try await preview.launchBotPrompt(botID: bot.id, prompt: "Check build", modelID: nil)
        XCTAssertEqual(thread.machineID, "env-mbp-real-42")
        XCTAssertNotEqual(thread.machineID, bot.machineName)
    }

    func testStrictHostIsolationNeverFallsBackToAnotherConnectedMachine() async throws {
        let bridge = FakeNativeClientBridge()
        let store = NativePairedMachineStore(backend: InMemoryKeychainForRealHub())
        let client = LiveGoatCoreClient(bridge: bridge, identity: .preview, machineStore: store)
        bridge.rpcResponder = { _, _ in (true, "{\"ok\":true}", nil) }

        _ = try await client.pairMachine(input: .qrPayload("goat2://pair?pen=\(buildSamplePenQrV2Base64URL())"))
        do {
            _ = try await client.setThreadPinned(threadID: "env-offline-other::thr-9", isPinned: true)
            XCTFail("Expected environmentOffline for offline host")
        } catch let error as GoatCoreError {
            XCTAssertEqual(error, .environmentOffline(environmentID: "env-offline-other"))
        }
    }
}
