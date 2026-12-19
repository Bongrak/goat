import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Persisted paired machine descriptor stored in native Keychain (`si.goat.goat2.native.secure-store.v1`)
/// for zero-loss reconnect across app launches.
public struct PersistedPairedMachineRecord: Codable, Sendable, Equatable {
    public let environmentID: String
    public let nodeID: String
    public let displayName: String
    public let remoteNoisePubB64: String
    public let relays: [String]
    public let direct: [String]
    public let hostAddress: String
    public let routeKindRaw: String

    public init(
        environmentID: String,
        nodeID: String,
        displayName: String,
        remoteNoisePubB64: String,
        relays: [String],
        direct: [String],
        hostAddress: String,
        routeKindRaw: String
    ) {
        self.environmentID = environmentID
        self.nodeID = nodeID
        self.displayName = displayName
        self.remoteNoisePubB64 = remoteNoisePubB64
        self.relays = relays
        self.direct = direct
        self.hostAddress = hostAddress
        self.routeKindRaw = routeKindRaw
    }

    public func toMachineSummary(status: MachineConnectionStatus, activeThreadCount: Int) -> MachineSummary {
        let route = ConnectionRouteKind(rawValue: routeKindRaw) ?? .penRelay
        return MachineSummary(
            id: environmentID,
            name: displayName,
            transportLabel: route.rawValue,
            status: status,
            activeThreadCount: activeThreadCount,
            routeKind: route,
            hostAddress: hostAddress
        )
    }
}

/// Persists native phone Noise identity and paired machine catalog using `KeychainStorageBackend`.
public final class NativePairedMachineStore: Sendable {
    private static let nativeMachinesKey = "goat.native.ios.paired-machines.v1"

    private let backend: any KeychainStorageBackend
    private let accessGroup: String?
    private let service: String

    public init(
        backend: any KeychainStorageBackend = SecurityFrameworkKeychainBackend(),
        accessGroup: String? = nil,
        service: String = LegacyExpoSecureStoreReader.defaultNativeService
    ) {
        self.backend = backend
        self.accessGroup = accessGroup
        self.service = service
    }

    public func loadPhoneNoiseKeyB64() -> String? {
        guard let raw = readString(forKey: LegacyExpoSecureStoreKeys.phoneIdentityV1), !raw.isEmpty else {
            return nil
        }
        // Handle both raw base64 noise key or JSON `{ "noiseKeyB64": "..." }` written by RN cutover.
        if raw.hasPrefix("{"),
           let obj = LiveGoatCoreClientProjections.parseJSONObject(raw),
           let key = (obj["noiseKeyB64"] as? String) ?? (obj["noiseKey"] as? String),
           !key.isEmpty {
            return key
        }
        return raw
    }

    public func savePhoneNoiseKeyB64(_ noiseKeyB64: String) {
        writeString(noiseKeyB64, forKey: LegacyExpoSecureStoreKeys.phoneIdentityV1)
    }

    public func loadPairedMachines() -> [PersistedPairedMachineRecord] {
        guard let raw = readString(forKey: Self.nativeMachinesKey),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([PersistedPairedMachineRecord].self, from: data) else {
            return []
        }
        return decoded
    }

    public func savePairedMachines(_ machines: [PersistedPairedMachineRecord]) {
        guard let data = try? JSONEncoder().encode(machines),
              let raw = String(data: data, encoding: .utf8) else {
            return
        }
        writeString(raw, forKey: Self.nativeMachinesKey)
    }

    private func readString(forKey key: String) -> String? {
        let query = LegacyKeychainLookupQuery(service: service, logicalKey: key, accessGroup: accessGroup)
        guard case .found(let data) = backend.copyMatching(query) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func writeString(_ value: String, forKey key: String) {
        let item = NativeKeychainWriteItem(
            service: service,
            logicalKey: key,
            valueData: Data(value.utf8),
            accessGroup: accessGroup,
            accessibility: .afterFirstUnlock
        )
        _ = backend.upsert(item)
    }
}

/// Executes Path 1 (Pen QR v1/v2 + pairing link) real-hub pairing handshake over `PenPairingService`:
/// `pairOpen` -> `POST /api/pen/pair` -> `GET /api/pen/pair/result` (35s poll timeout > host 25s hold) ->
/// `openManagedSocket(localSignKeyB64: "", service: "goat2", wsPath: "/ws")`.
enum LiveGoatCoreClientPairing {
    private static let pairPostTimeoutMs: UInt32 = 20_000
    private static let pairResultPollTimeoutMs: UInt32 = 35_000
    private static let maxResultPollAttempts = 4

    static func loadOrCreatePhoneIdentity(
        bridge: any NativeClientBridgeProtocol,
        store: NativePairedMachineStore
    ) throws -> PenPhoneIdentityRecord {
        if let existingKey = store.loadPhoneNoiseKeyB64(),
           let identity = try? bridge.phoneIdentity(fromNoiseKeyB64: existingKey) {
            return identity
        }
        let created = try bridge.newPhoneIdentity()
        store.savePhoneNoiseKeyB64(created.noiseKeyB64)
        return created
    }

    /// Sanitizes device name to 1..64 non-control ASCII/UTF-8 characters matching `goat2_contracts::phone::valid_name`.
    static func sanitizedDeviceName(_ raw: String? = nil) -> String {
        let candidate: String
        if let raw, !raw.isEmpty {
            candidate = raw
        } else {
            #if canImport(UIKit)
            candidate = "iPhone"
            #else
            candidate = Host.current().localizedName ?? "GOAT iOS"
            #endif
        }
        let filteredScalars = candidate.unicodeScalars.filter { scalar in
            scalar.value >= 0x20 && scalar.value != 0x7F
        }
        let cleaned = String(String.UnicodeScalarView(filteredScalars))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            return "GOAT iPhone"
        }
        return String(cleaned.prefix(64))
    }

    static func pairWithPenQR(
        qr: ParsedPenQrPayload,
        bridge: any NativeClientBridgeProtocol,
        store: NativePairedMachineStore,
        deviceName: String? = nil
    ) throws -> PersistedPairedMachineRecord {
        let phoneIdentity = try loadOrCreatePhoneIdentity(bridge: bridge, store: store)
        let dial = PenPairingDialRequest(
            nodeID: qr.nodeID,
            remoteNoisePubB64: qr.serverNoisePubB64,
            secretB64: qr.secretB64,
            localNoiseKeyB64: phoneIdentity.noiseKeyB64,
            relays: qr.relays,
            direct: qr.direct,
            service: "goat",
            timeoutMs: pairPostTimeoutMs
        )
        let opened = try bridge.pairOpen(request: dial)
        defer { bridge.pairClose(handleID: opened.handleID) }

        let safeName = sanitizedDeviceName(deviceName)
        let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        // Exact `PairBody` contract (`crates/goat2-host-ws/src/phone_pairing.rs:193-209`):
        // omit `signPub` unless accompanied by a valid `PhoneBindPairV1` `signPubProof`.
        let requestBody = LiveGoatCoreClientProjections.encodeJSON([
            "name": safeName,
            "platform": "ios",
            "appVersion": appVersion,
        ])
        let postResp = try bridge.pairHttp(
            handleID: opened.handleID,
            method: "POST",
            path: "/api/pen/pair",
            bodyText: requestBody,
            timeoutMs: pairPostTimeoutMs
        )
        guard (200..<300).contains(postResp.status) else {
            throw GoatCoreError.rpcFailure(
                message: "Host pairing request rejected (HTTP \(postResp.status))."
            )
        }

        let postObj = LiveGoatCoreClientProjections.parseJSONObject(postResp.bodyText)
        var finalObj: [String: Any]?
        if postResp.status == 200, let env = postObj?["environmentId"] as? String, !env.isEmpty {
            finalObj = postObj
        } else {
            // Poll `GET /api/pen/pair/result` (bound to Pen stream; 204 = pending, 200 = approved, 409 = refused).
            var approved = false
            for _ in 0..<maxResultPollAttempts {
                let pollResp = try bridge.pairHttp(
                    handleID: opened.handleID,
                    method: "GET",
                    path: "/api/pen/pair/result",
                    bodyText: nil,
                    timeoutMs: pairResultPollTimeoutMs
                )
                if pollResp.status == 204 {
                    continue
                }
                if pollResp.status == 409 {
                    let errObj = LiveGoatCoreClientProjections.parseJSONObject(pollResp.bodyText)
                    let reason = (errObj?["reason"] as? String) ?? "declined"
                    throw GoatCoreError.rpcFailure(message: "Pairing request was \(reason) on the host.")
                }
                guard pollResp.status == 200 else {
                    throw GoatCoreError.rpcFailure(
                        message: "Pairing approval poll failed (HTTP \(pollResp.status))."
                    )
                }
                let pollObj = LiveGoatCoreClientProjections.parseJSONObject(pollResp.bodyText)
                if let env = pollObj?["environmentId"] as? String, !env.isEmpty {
                    finalObj = pollObj
                    approved = true
                    break
                }
                let legacyStatus = ((pollObj?["status"] as? String) ?? "").lowercased()
                if legacyStatus == "denied" || legacyStatus == "rejected" || legacyStatus == "expired" {
                    throw GoatCoreError.rpcFailure(message: "Pairing request was \(legacyStatus) on the host.")
                }
            }
            if !approved {
                throw GoatCoreError.rpcFailure(message: "Timed out waiting for pairing approval on the host (SAS \(opened.sasCode)).")
            }
        }

        let envID = (finalObj?["environmentId"] as? String)
            ?? (finalObj?["machineId"] as? String)
            ?? qr.nodeID
        let displayName = (finalObj?["label"] as? String)
            ?? (finalObj?["hostName"] as? String)
            ?? (finalObj?["machineName"] as? String)
            ?? "Host \(qr.nodeID.prefix(6))"
        let relays = (finalObj?["relays"] as? [String]).flatMap { $0.isEmpty ? nil : $0 } ?? qr.relays
        let direct = (finalObj?["direct"] as? [String]).flatMap { $0.isEmpty ? nil : $0 } ?? qr.direct
        let hostAddress = direct.first ?? relays.first ?? qr.nodeID

        return PersistedPairedMachineRecord(
            environmentID: envID,
            nodeID: qr.nodeID,
            displayName: displayName,
            remoteNoisePubB64: qr.serverNoisePubB64,
            relays: relays,
            direct: direct,
            hostAddress: hostAddress,
            routeKindRaw: qr.inferredRouteKind.rawValue
        )
    }

    static func openSocketRequest(
        for machine: PersistedPairedMachineRecord,
        generation: UInt64,
        localNoiseKeyB64: String
    ) -> PenOpenSocketRequest {
        PenOpenSocketRequest(
            socketID: "pen-\(machine.environmentID)-\(generation)",
            generation: generation,
            nodeID: machine.nodeID,
            remoteNoisePubB64: machine.remoteNoisePubB64,
            localNoiseKeyB64: localNoiseKeyB64,
            localSignKeyB64: "",
            relays: machine.relays.isEmpty ? PairingLinkParser.defaultPenRelays : machine.relays,
            fallbackRelays: PairingLinkParser.defaultPenRelays,
            direct: machine.direct,
            service: "goat2",
            wsPath: "/ws",
            timeoutMs: 15_000
        )
    }
}
