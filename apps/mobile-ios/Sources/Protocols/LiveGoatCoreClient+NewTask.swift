import Foundation

/// Live `GoatCoreNewTaskClient` and `GoatCoreNewTaskFleetClient` implementation for
/// `LiveGoatCoreClient` (Pass 13 `L13-01`), backed by canonical `goat2-contracts` RPCs
/// (`list_refs`, `git_checkout_branch`, `start_thread`, `create_attachment_upload_url`)
/// and live `subscribe_projects` / `subscribe_providers` / `subscribe_fleet` frames.
extension LiveGoatCoreClient: GoatCoreNewTaskFleetClient {
    public func loadNewTaskContext() async throws -> NewTaskContextSnapshot {
        let (pairedEnvs, activeID) = lock.withLock { () -> ([NewTaskEnvironmentOption], String?) in
            let options = machineOrder.enumerated().compactMap { idx, envID -> NewTaskEnvironmentOption? in
                guard let rec = pairedMachines[envID] else { return nil }
                let status = connectionStatusByEnv[envID] ?? .offline
                let phase = Self.composerPhase(for: status)
                let label = frames.hostLabel(for: envID) ?? rec.displayName
                return NewTaskEnvironmentOption(
                    id: envID,
                    label: label,
                    kind: Self.environmentKind(for: label),
                    phase: phase,
                    canOperate: phase == .connected,
                    canWriteSourceControl: phase == .connected,
                    isDefault: envID == activeMachineID || (activeMachineID == nil && idx == 0)
                )
            }
            return (options, activeMachineID)
        }

        let pairedIDs = Set(pairedEnvs.map(\.id))
        let fleetPeers = frames.catalog.liveFleetPeers().compactMap { peer -> NewTaskEnvironmentOption? in
            guard !pairedIDs.contains(peer.nodeID) else { return nil }
            let transportOnline = lock.withLock { socketIDByEnv[peer.transportEnvironmentID] != nil }
            let connected = transportOnline && peer.isOnline
            return NewTaskEnvironmentOption(
                id: peer.nodeID,
                label: peer.label,
                kind: Self.environmentKind(for: peer.label),
                phase: connected ? .connected : .offline,
                canOperate: connected,
                canWriteSourceControl: connected,
                isDefault: peer.nodeID == activeID
            )
        }

        let projects: [NewTaskProjectOption] = frames.catalog.liveProjects().map { proj in
            NewTaskProjectOption(
                id: proj.id,
                environmentId: proj.environmentID,
                title: proj.title,
                workspaceRoot: proj.workspaceRoot,
                isGitRepository: proj.isGitRepository,
                repositoryIdentity: proj.repositoryIdentity,
                isPinned: proj.isPinned,
                isScratch: proj.isScratch,
                isArchived: proj.isArchived,
                cloneState: .none,
                defaultModelID: proj.defaultModelID
            )
        }

        let modelsByEnv = frames.catalog.liveModelsByEnvironment()
        let hasConnectedHost = (pairedEnvs + fleetPeers).contains(where: \.isConnected)
        return NewTaskContextSnapshot(
            environments: pairedEnvs + fleetPeers,
            projects: projects,
            modelsByEnvironment: modelsByEnv,
            supportsAttachmentImport: hasConnectedHost,
            maxAttachments: 10
        )
    }

    public func openScratchLocation(environmentId: String) async throws -> NewTaskStartLocation {
        let envID = try resolveEnvironmentID(explicit: environmentId)
        let known = lock.withLock { pairedMachines[envID] != nil } || frames.catalog.fleetPeer(nodeID: envID) != nil
        guard known else {
            throw GoatCoreError.environmentOffline(environmentID: envID)
        }
        if let existingScratch = frames.catalog.liveProjects(environmentID: envID).first(where: \.isScratch) {
            return NewTaskStartLocation(
                environmentId: envID,
                projectId: existingScratch.id,
                cwd: existingScratch.workspaceRoot.isEmpty ? "~" : existingScratch.workspaceRoot
            )
        }
        return NewTaskStartLocation(
            environmentId: envID,
            projectId: newTaskNoProjectStartLocationID,
            cwd: "~"
        )
    }

    public func loadNewTaskBranches(
        environmentId: String,
        cwd: String,
        query: String,
        refKind: NewTaskRefKind,
        cursor: Int?,
        refresh: Bool
    ) async throws -> NewTaskBranchPage {
        let (transportEnvID, remoteMachineNodeID) = try resolveNewTaskTransport(for: environmentId)
        var params: [String: Any] = [
            "cwd": cwd,
            "refKind": refKind.rawValue,
            "refresh": refresh,
        ]
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            params["query"] = trimmedQuery
        }
        if let cursor, cursor >= 0 {
            params["cursor"] = cursor
        }
        if let remoteMachineNodeID {
            params["machine"] = ["nodeId": remoteMachineNodeID]
        }

        let raw = try await performCanonicalRPC(
            environmentID: transportEnvID,
            method: "list_refs",
            paramsJSON: LiveGoatCoreClientProjections.encodeJSON(params),
            clientRequestID: UUID().uuidString
        )
        return Self.parseBranchPage(from: raw)
    }

    public func switchNewTaskBranch(environmentId: String, cwd: String, refName: String) async throws -> String? {
        let (transportEnvID, remoteMachineNodeID) = try resolveNewTaskTransport(for: environmentId)
        var params: [String: Any] = [
            "cwd": cwd,
            "branch": refName,
        ]
        if let remoteMachineNodeID {
            params["machine"] = ["nodeId": remoteMachineNodeID]
        }
        let raw = try await performCanonicalRPC(
            environmentID: transportEnvID,
            method: "git_checkout_branch",
            paramsJSON: LiveGoatCoreClientProjections.encodeJSON(params),
            clientRequestID: UUID().uuidString
        )
        guard let root = LiveGoatCoreClientProjections.parseJSONObject(raw) else { return nil }
        let container = (root["gitCheckoutBranch"] as? [String: Any]) ?? root
        return (container["branch"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func enqueueNewThread(_ request: NewTaskEnqueueRequest) async throws -> GoatThreadRef {
        if let existing = lock.withLock({ newThreadEnqueuedByMessageID[request.messageId] }) {
            return existing
        }
        let envID = try resolveEnvironmentID(explicit: request.environmentId)
        let entryID = Self.newThreadOutboxEntryID(messageId: request.messageId)
        let params = buildStartThreadParams(
            environmentID: envID,
            remoteMachineNodeID: nil,
            projectId: request.projectId,
            cwd: request.cwd,
            workspace: request.workspace,
            configuration: request.configuration,
            text: request.text,
            uploadedAttachments: []
        )
        let payloadJSON = LiveGoatCoreClientProjections.encodeJSON(params)

        _ = try bridge.enqueueOutbox(
            entryID: entryID,
            clientRequestID: request.commandId,
            environmentID: envID,
            scopeID: request.threadId,
            kind: .threadMessage,
            payloadJSON: payloadJSON,
            attachmentPaths: request.attachments.map(\.localURI)
        )

        var resolvedThreadID = request.threadId
        if lock.withLock({ socketIDByEnv[envID] != nil }) {
            let rpcJSON = try await performCanonicalRPC(
                environmentID: envID,
                method: "start_thread",
                paramsJSON: payloadJSON,
                clientRequestID: request.commandId
            )
            try? bridge.ackOutboxDelivered(clientRequestID: request.commandId)
            if let serverThreadID = Self.extractThreadID(from: rpcJSON) {
                resolvedThreadID = serverThreadID
            }
        }

        let ref = GoatThreadRef(environmentId: envID, threadId: resolvedThreadID)
        lock.withLock {
            newThreadEnqueuedByMessageID[request.messageId] = ref
        }
        notifyWorkspaceChanged()
        return ref
    }

    public func newThreadEnqueueStatus(messageId: String) async throws -> GoatThreadRef? {
        if let cached = lock.withLock({ newThreadEnqueuedByMessageID[messageId] }) {
            return cached
        }
        let targetEntryID = Self.newThreadOutboxEntryID(messageId: messageId)
        let envIDs = lock.withLock { machineOrder }
        for envID in envIDs {
            let entries = (try? bridge.listOutbox(environmentID: envID, scopeID: "")) ?? []
            if let match = entries.first(where: { $0.entryID == targetEntryID }) {
                let ref = GoatThreadRef(environmentId: match.environmentID, threadId: match.scopeID)
                lock.withLock { newThreadEnqueuedByMessageID[messageId] = ref }
                return ref
            }
        }
        return nil
    }

    public var projectsManagerClient: (any ProjectsManagerClient)? {
        LiveProjectsManagerClient(client: self)
    }

    // MARK: - GoatCoreNewTaskFleetClient

    public func fleetTarget(environmentId: String) -> NewTaskFleetTarget? {
        guard let peer = frames.catalog.fleetPeer(nodeID: environmentId) else { return nil }
        return NewTaskFleetTarget(
            environmentId: peer.nodeID,
            machineLabel: peer.label,
            transportEnvironmentId: peer.transportEnvironmentID
        )
    }

    public func uploadDraftAttachment(
        transportEnvironmentId: String,
        attachment: ComposerAttachmentItem,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> NewTaskUploadedAttachment {
        let envID = try resolveEnvironmentID(explicit: transportEnvironmentId)
        let fileURL = URL(fileURLWithPath: attachment.localURI)
        let fileData = try Data(contentsOf: fileURL)
        progress(0.15)
        let uploadSpec: [String: Any] = [
            "attachment": [
                "fileName": attachment.fileName,
                "mimeType": attachment.mimeType,
                "sizeBytes": fileData.count,
            ]
        ]
        let raw = try await performCanonicalRPC(
            environmentID: envID,
            method: "create_attachment_upload_url",
            paramsJSON: LiveGoatCoreClientProjections.encodeJSON(uploadSpec),
            clientRequestID: UUID().uuidString
        )
        guard let obj = LiveGoatCoreClientProjections.parseJSONObject(raw),
              let urlString = (obj["uploadUrl"] as? String) ?? (obj["url"] as? String),
              let uploadURL = URL(string: urlString),
              let scheme = uploadURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            throw GoatCoreError.rpcFailure(message: "Host did not return a valid attachment upload URL.")
        }

        var urlRequest = URLRequest(url: uploadURL)
        urlRequest.httpMethod = "PUT"
        urlRequest.setValue(attachment.mimeType, forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = fileData
        let (responseData, response) = try await URLSession.shared.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw GoatCoreError.rpcFailure(message: "Attachment upload failed.")
        }
        progress(1.0)
        let uploadedObj = LiveGoatCoreClientProjections.parseJSONObject(String(data: responseData, encoding: .utf8))
        let uploadedID = (uploadedObj?["id"] as? String)
            ?? (obj["attachmentId"] as? String)
            ?? (obj["id"] as? String)
            ?? attachment.id
        return NewTaskUploadedAttachment(
            id: attachment.id,
            uploadedAttachmentId: uploadedID,
            transportEnvironmentId: envID,
            fileName: attachment.fileName,
            mimeType: attachment.mimeType
        )
    }

    public func startFleetThread(_ request: NewTaskFleetStartRequest) async throws -> GoatThreadRef {
        let transportEnvID = try resolveEnvironmentID(explicit: request.transportEnvironmentId)
        let params = buildStartThreadParams(
            environmentID: request.environmentId,
            remoteMachineNodeID: request.environmentId,
            projectId: request.projectId,
            cwd: request.cwd,
            workspace: request.workspace,
            configuration: request.configuration,
            text: request.text,
            uploadedAttachments: request.uploadedAttachments
        )
        do {
            let rpcJSON = try await performCanonicalRPC(
                environmentID: transportEnvID,
                method: "start_thread",
                paramsJSON: LiveGoatCoreClientProjections.encodeJSON(params),
                clientRequestID: request.commandId
            )
            let resolvedID = Self.extractThreadID(from: rpcJSON) ?? request.threadId
            notifyWorkspaceChanged()
            return GoatThreadRef(environmentId: request.environmentId, threadId: resolvedID)
        } catch let error as GoatCoreError {
            switch error {
            case .environmentOffline:
                throw NewTaskFleetStartError.unknownOutcome(error.localizedDescription)
            case .rpcFailure(let msg):
                if msg.lowercased().contains("timed out") {
                    throw NewTaskFleetStartError.unknownOutcome(msg)
                }
                throw NewTaskFleetStartError.refused(msg)
            default:
                throw NewTaskFleetStartError.refused(error.localizedDescription)
            }
        } catch {
            throw NewTaskFleetStartError.unknownOutcome(error.localizedDescription)
        }
    }

    // MARK: - Helpers

    func resolveNewTaskTransport(for environmentID: String) throws -> (transportEnvironmentID: String, remoteMachineNodeID: String?) {
        if lock.withLock({ pairedMachines[environmentID] != nil }) {
            return (environmentID, nil)
        }
        if let peer = frames.catalog.fleetPeer(nodeID: environmentID) {
            return (peer.transportEnvironmentID, peer.nodeID)
        }
        let resolved = try resolveEnvironmentID(explicit: environmentID)
        return (resolved, nil)
    }

    private func buildStartThreadParams(
        environmentID: String,
        remoteMachineNodeID: String?,
        projectId: String,
        cwd: String?,
        workspace: NewTaskWorkspaceSelection,
        configuration: ComposerConfiguration,
        text: String,
        uploadedAttachments: [NewTaskUploadedAttachment]
    ) -> [String: Any] {
        var params: [String: Any] = [
            "kind": "agent",
            "runtimeMode": configuration.runtimeMode.rawValue,
            "interactionMode": configuration.interactionMode.rawValue,
        ]
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedText.isEmpty {
            params["text"] = trimmedText
        }
        if let remoteMachineNodeID, !remoteMachineNodeID.isEmpty {
            params["machine"] = ["nodeId": remoteMachineNodeID]
        }
        if !projectId.isEmpty && projectId != newTaskNoProjectStartLocationID {
            params["projectId"] = projectId
        }
        if let resolvedCwd = (workspace.worktreePath ?? cwd)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !resolvedCwd.isEmpty {
            params["cwd"] = resolvedCwd
        }
        if !configuration.modelID.isEmpty, configuration.modelID != "default" {
            let lookupEnv = remoteMachineNodeID ?? environmentID
            let instanceID = frames.catalog.providerInstanceID(forModelID: configuration.modelID, environmentID: lookupEnv) ?? "default"
            var selection: [String: Any] = [
                "instanceId": instanceID,
                "model": configuration.modelID,
            ]
            if !configuration.optionSelections.isEmpty {
                selection["options"] = configuration.optionSelections.map { opt -> [String: Any] in
                    let encodedValue: Any = switch opt.value {
                    case .string(let s): s
                    case .bool(let b): b
                    }
                    return ["id": opt.id, "value": encodedValue]
                }
            }
            params["modelSelection"] = selection
        }
        switch workspace.mode {
        case .local:
            var strategy: [String: Any] = ["type": "root"]
            if let branchName = workspace.branch?.name, !branchName.isEmpty {
                strategy["branch"] = branchName
            }
            params["workspaceStrategy"] = strategy
        case .worktree:
            var strategy: [String: Any] = ["type": "worktree"]
            if let branchName = workspace.branch?.name, !branchName.isEmpty {
                strategy["baseRef"] = branchName
            }
            params["workspaceStrategy"] = strategy
        }
        if !uploadedAttachments.isEmpty {
            params["attachments"] = uploadedAttachments.map { att in
                [
                    "id": att.uploadedAttachmentId,
                    "name": att.fileName,
                    "mimeType": att.mimeType,
                ]
            }
        }
        return params
    }

    private static func newThreadOutboxEntryID(messageId: String) -> String {
        "new-thread-\(messageId)"
    }

    private static func extractThreadID(from rawJSON: String?) -> String? {
        guard let root = LiveGoatCoreClientProjections.parseJSONObject(rawJSON) else { return nil }
        if let direct = (root["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !direct.isEmpty {
            return direct
        }
        if let threadObj = root["thread"] as? [String: Any],
           let nested = (threadObj["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !nested.isEmpty {
            return nested
        }
        return (root["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseBranchPage(from rawJSON: String?) -> NewTaskBranchPage {
        guard let root = LiveGoatCoreClientProjections.parseJSONObject(rawJSON) else {
            return NewTaskBranchPage(refs: [], nextCursor: nil, isAtRepositoryRoot: nil)
        }
        let container = (root["listRefs"] as? [String: Any]) ?? root
        let rawRefs = (container["refs"] as? [[String: Any]]) ?? []
        let refs: [NewTaskBranchRef] = rawRefs.compactMap { obj in
            guard let name = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
                return nil
            }
            return NewTaskBranchRef(
                name: name,
                isRemote: (obj["isRemote"] as? Bool) ?? false,
                remoteName: obj["remoteName"] as? String,
                upstreamRef: obj["upstreamRef"] as? String,
                current: (obj["current"] as? Bool) ?? false,
                worktreePath: obj["worktreePath"] as? String,
                isDefault: (obj["isDefault"] as? Bool) ?? false
            )
        }
        let nextCursor = (container["nextCursor"] as? Int)
            ?? (container["nextCursor"] as? NSNumber)?.intValue
        let isAtRoot = container["isAtRepositoryRoot"] as? Bool
        return NewTaskBranchPage(refs: refs, nextCursor: nextCursor, isAtRepositoryRoot: isAtRoot)
    }

    private static func composerPhase(for status: MachineConnectionStatus) -> ComposerConnectionPhase {
        switch status {
        case .online: return .connected
        case .connecting: return .connecting
        case .degraded: return .reconnecting
        case .offline: return .offline
        case .authExpired: return .refused
        }
    }

    private static func environmentKind(for label: String) -> NewTaskEnvironmentOption.Kind {
        let lower = label.lowercased()
        if lower.contains("book") || lower.contains("mbp") || lower.contains("laptop") { return .laptop }
        if lower.contains("linux") || lower.contains("server") || lower.contains("oracle") { return .server }
        if lower.contains("cloud") { return .cloud }
        return .desktop
    }
}
