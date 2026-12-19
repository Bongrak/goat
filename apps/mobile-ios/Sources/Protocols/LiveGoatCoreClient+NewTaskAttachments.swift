import Foundation

/// Verified host `ChatAttachmentInput` wire metadata cached after a Pen-authenticated upload.
struct UploadedAttachmentWireMetadata: Sendable, Equatable {
    let type: String
    let id: String
    let name: String
    let mimeType: String
    let sizeBytes: UInt64
    let blob: [String: String]?

    func wireDictionary() -> [String: Any] {
        var dict: [String: Any] = [
            "type": type,
            "id": id,
            "name": name,
            "mimeType": mimeType,
            "sizeBytes": sizeBytes,
        ]
        if let blob, !blob.isEmpty {
            dict["blob"] = blob
        }
        return dict
    }
}

/// Closed-contract attachment upload & validation helpers matching `crates/goat2-contracts/src/attachment_upload.rs`
/// and `ChatAttachmentInput` (`crates/goat2-contracts/src/subscribe.rs`).
extension LiveGoatCoreClient {
    private static let supportedImageWireMimeTypes: Set<String> = [
        "image/gif",
        "image/jpeg",
        "image/png",
        "image/webp",
    ]
    private static let maxImageUploadBytes: UInt64 = 10_485_760
    private static let maxFileUploadBytes: UInt64 = 52_428_800
    private static let maxAttachmentNameUTF16 = 255
    private static let maxAttachmentMimeUTF16 = 100
    private static let maxAttachmentIDUTF16 = 256
    private static let maxUploadPathBytes = 4_096
    private static let uploadPathPrefix = "/api/attachments/upload/"

    public func uploadDraftAttachment(
        transportEnvironmentId: String,
        attachment: ComposerAttachmentItem,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> NewTaskUploadedAttachment {
        let envID = try requireExplicitEnvironmentID(transportEnvironmentId)
        guard let machine = lock.withLock({ pairedMachines[envID] }) else {
            throw GoatCoreError.environmentOffline(environmentID: envID)
        }
        let fileURL = Self.resolveLocalAttachmentFileURL(from: attachment.localURI)
        let fileData = try Data(contentsOf: fileURL)
        let sizeBytes = UInt64(fileData.count)
        let classified = try Self.classifyAttachmentUpload(attachment: attachment, sizeBytes: sizeBytes)

        progress(0.05)
        let uploadSpec: [String: Any] = [
            "attachment": [
                "type": classified.wireType,
                "name": classified.name,
                "mimeType": classified.mimeType,
                "sizeBytes": sizeBytes,
            ]
        ]
        let raw = try await performCanonicalRPC(
            environmentID: envID,
            method: "create_attachment_upload_url",
            paramsJSON: LiveGoatCoreClientProjections.encodeJSON(uploadSpec),
            clientRequestID: UUID().uuidString
        )
        guard let root = LiveGoatCoreClientProjections.parseJSONObject(raw),
              let uploadObj = root["attachmentUpload"] as? [String: Any],
              let attachmentID = (uploadObj["attachmentId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !attachmentID.isEmpty,
              attachmentID.utf16.count <= Self.maxAttachmentIDUTF16,
              let relativeURL = uploadObj["relativeUrl"] as? String,
              Self.isValidAttachmentUploadPath(relativeURL) else {
            throw GoatCoreError.rpcFailure(message: "Host returned an invalid attachment upload target.")
        }

        let phoneIdentity = try LiveGoatCoreClientPairing.loadOrCreatePhoneIdentity(
            bridge: bridge,
            store: machineStore
        )
        let fallbackRelays = bridge.compiledRelays()
        let relays = machine.relays.isEmpty
            ? (fallbackRelays.isEmpty ? PairingLinkParser.defaultPenRelays : fallbackRelays)
            : machine.relays
        let uploadReq = PenHttpUploadRequest(
            requestID: "attach-\(UUID().uuidString)",
            nodeID: machine.nodeID,
            remoteNoisePubB64: machine.remoteNoisePubB64,
            localNoiseKeyB64: phoneIdentity.noiseKeyB64,
            relays: relays,
            direct: machine.direct,
            service: "goat2",
            method: "POST",
            path: relativeURL,
            headers: ["Content-Type": classified.mimeType],
            sourcePath: fileURL.path,
            timeoutMs: 120_000
        )
        let response = try await bridge.penHttpUpload(request: uploadReq) { bytesSent, totalBytes in
            guard totalBytes > 0 else { return }
            let ratio = min(0.99, max(0.05, Double(bytesSent) / Double(totalBytes)))
            progress(ratio)
        }
        guard (200..<300).contains(response.status) else {
            throw GoatCoreError.rpcFailure(message: "Attachment upload failed (HTTP \(response.status)).")
        }
        progress(1.0)

        let bodyObj = LiveGoatCoreClientProjections.parseJSONObject(response.body)
        let resolvedBlob = Self.parseBlobRef(bodyObj?["blob"] as? [String: Any])
        let metadata = UploadedAttachmentWireMetadata(
            type: classified.wireType,
            id: attachmentID,
            name: classified.name,
            mimeType: classified.mimeType,
            sizeBytes: sizeBytes,
            blob: resolvedBlob
        )
        lock.withLock {
            uploadedAttachmentsByKey[Self.uploadedAttachmentKey(environmentID: envID, attachmentID: attachmentID)] = metadata
        }
        return NewTaskUploadedAttachment(
            id: attachment.id,
            uploadedAttachmentId: attachmentID,
            transportEnvironmentId: envID,
            fileName: classified.name,
            mimeType: classified.mimeType
        )
    }

    func cachedUploadedAttachmentMetadata(
        environmentID: String,
        uploadedAttachmentID: String
    ) -> UploadedAttachmentWireMetadata? {
        lock.withLock {
            uploadedAttachmentsByKey[Self.uploadedAttachmentKey(environmentID: environmentID, attachmentID: uploadedAttachmentID)]
        }
    }

    static func uploadedAttachmentKey(environmentID: String, attachmentID: String) -> String {
        "\(environmentID)::\(attachmentID)"
    }

    static func resolveLocalAttachmentFileURL(from rawURI: String) -> URL {
        let trimmed = rawURI.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = URL(string: trimmed), parsed.isFileURL {
            return parsed
        }
        return URL(fileURLWithPath: trimmed)
    }

    /// Mirrors `crates/goat2-contracts/src/attachment_upload.rs:143-154` (`valid_upload_path`) 1:1.
    static func isValidAttachmentUploadPath(_ path: String) -> Bool {
        guard path.hasPrefix(uploadPathPrefix),
              path.utf8.count <= maxUploadPathBytes else {
            return false
        }
        let token = String(path.dropFirst(uploadPathPrefix.count))
        guard !token.isEmpty, token != ".", token != ".." else {
            return false
        }
        return token.utf8.allSatisfy { byte in
            (byte >= 48 && byte <= 57) // 0-9
                || (byte >= 65 && byte <= 90) // A-Z
                || (byte >= 97 && byte <= 122) // a-z
                || byte == 95 // _
                || byte == 46 // .
                || byte == 45 // -
        }
    }

    static func classifyAttachmentUpload(
        attachment: ComposerAttachmentItem,
        sizeBytes: UInt64
    ) throws -> (wireType: String, name: String, mimeType: String) {
        let trimmedName = attachment.fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, trimmedName.utf16.count <= maxAttachmentNameUTF16 else {
            throw GoatCoreError.rpcFailure(message: "Invalid attachment name.")
        }
        let rawMime = attachment.mimeType.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedMime = rawMime.isEmpty ? "application/octet-stream" : rawMime
        guard normalizedMime.utf16.count <= maxAttachmentMimeUTF16 else {
            throw GoatCoreError.rpcFailure(message: "Invalid attachment MIME type.")
        }
        guard sizeBytes >= 1 else {
            throw GoatCoreError.rpcFailure(message: "Cannot upload an empty attachment.")
        }
        let lowerMime = normalizedMime.lowercased()
        let isContractImage = supportedImageWireMimeTypes.contains(lowerMime)
        let maxSize = isContractImage ? maxImageUploadBytes : maxFileUploadBytes
        guard sizeBytes <= maxSize else {
            throw GoatCoreError.rpcFailure(message: "Attachment '\(trimmedName)' exceeds the host upload size limit.")
        }
        return (
            wireType: isContractImage ? "image" : "file",
            name: trimmedName,
            mimeType: isContractImage ? lowerMime : normalizedMime
        )
    }

    private static func parseBlobRef(_ raw: [String: Any]?) -> [String: String]? {
        guard let raw else { return nil }
        var out: [String: String] = [:]
        for (key, value) in raw {
            if let str = value as? String {
                out[key] = str
            }
        }
        return out.isEmpty ? nil : out
    }
}
