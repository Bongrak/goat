import Foundation

public extension Notification.Name {
    /// Posted when live Pen host state (connection, cards, projects, bots, inbox) changes so the shell refreshes.
    static let goatLiveWorkspaceDidChange = Notification.Name("si.goat.native.liveWorkspaceDidChange")
    /// Posted when live `thread_event`, `thread_event_batch`, `thread_reset`, or streaming delta arrives for a thread.
    static let goatLiveThreadDidChange = Notification.Name("si.goat.native.liveThreadDidChange")
}

/// Host-authoritative metadata retained per `InboxDecisionItem.id` from `HostFrame::Inbox` so
/// Path 5 (`resolveDecision` / `answerDecision`) dispatches exact `ClientFrame::ResolveRequest`
/// payloads (`threadId`, `requestId`, `outcome`, `optionId`, `answers`).
struct InboxResolutionMeta: Sendable {
    let itemID: String
    let environmentID: String
    let threadID: String
    let requestID: String
    let source: String
    let firstQuestionID: String?
    let options: [(id: String, label: String)]
}

/// Decodes real `goat2-contracts` `HostFrame` subscription frames (`phone_hello`, `cards_reset`,
/// `card_changed`, `cards_changed`, `card_removed`, `cards_caught_up`, `inbox`, `thread_reset`,
/// `thread_event`, `thread_event_batch`, `error`) arriving over the live Pen WebSocket and
/// projects them into `LiveGoatCoreClient` (1:1 mirror of Android `LiveGoatCoreClientFrames.kt`).
final class LiveGoatCoreClientFrames: @unchecked Sendable {
    private struct PendingInboxParts {
        let snapshotID: String
        var nextIndex: Int
        var items: [[String: Any]]
    }

    private let lock = NSLock()
    private var cardsByEnv: [String: [String: (summary: ThreadSummary, updatedMs: Int64, projectID: String?)]] = [:]
    private var projectNamesByEnv: [String: [String: String]] = [:]
    private var inboxByEnv: [String: [InboxDecisionItem]] = [:]
    private var inboxMetaByID: [String: InboxResolutionMeta] = [:]
    private var threadRequestTargetsByID: [String: (environmentID: String, threadID: String)] = [:]
    private var pendingInboxParts: [String: PendingInboxParts] = [:]
    private var hostLabelsByEnv: [String: String] = [:]

    var onPhoneHello: (@Sendable (_ environmentID: String, _ socketID: String) -> Void)?
    var onWorkspaceChanged: (@Sendable () -> Void)?
    var onThreadChanged: (@Sendable (_ environmentID: String, _ rawThreadID: String) -> Void)?

    static func buildPongReplyIfPing(_ rawJSON: String) -> String? {
        guard rawJSON.contains("\"ping\""),
              let obj = LiveGoatCoreClientProjections.parseJSONObject(rawJSON),
              (obj["type"] as? String) == "ping" else {
            return nil
        }
        let at = (obj["at"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? currentRFC3339UTC()
        return LiveGoatCoreClientProjections.encodeJSON(["type": "pong", "at": at])
    }

    func inboxResolutionMeta(for itemID: String) -> InboxResolutionMeta? {
        lock.withLock { inboxMetaByID[itemID] }
    }

    func recordThreadRequestTarget(requestID: String, environmentID: String, threadID: String) {
        let req = requestID.trimmingCharacters(in: .whitespacesAndNewlines)
        let tid = threadID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !req.isEmpty, !tid.isEmpty else { return }
        lock.withLock {
            threadRequestTargetsByID[req] = (environmentID: environmentID, threadID: tid)
        }
    }

    func threadRequestTarget(for requestID: String) -> (environmentID: String, threadID: String)? {
        lock.withLock { threadRequestTargetsByID[requestID] }
    }

    func liveThreads(environmentID: String? = nil) -> [ThreadSummary] {
        lock.withLock {
            let entries: [(summary: ThreadSummary, updatedMs: Int64, projectID: String?)]
            if let environmentID {
                entries = Array((cardsByEnv[environmentID] ?? [:]).values)
            } else {
                entries = cardsByEnv.values.flatMap(\.values)
            }
            return entries.sorted { lhs, rhs in
                if lhs.summary.isPinned != rhs.summary.isPinned {
                    return lhs.summary.isPinned
                }
                return lhs.updatedMs > rhs.updatedMs
            }.map(\.summary)
        }
    }

    func liveInboxItems(environmentID: String? = nil) -> [InboxDecisionItem] {
        lock.withLock {
            if let environmentID {
                return inboxByEnv[environmentID] ?? []
            }
            return inboxByEnv.values.flatMap { $0 }
        }
    }

    func hasAuthoritativeInbox() -> Bool {
        lock.withLock { !inboxByEnv.isEmpty }
    }

    func hostLabel(for environmentID: String) -> String? {
        lock.withLock { hostLabelsByEnv[environmentID] }
    }

    func clearEnvironment(_ environmentID: String) {
        lock.withLock {
            cardsByEnv.removeValue(forKey: environmentID)
            projectNamesByEnv.removeValue(forKey: environmentID)
            inboxByEnv.removeValue(forKey: environmentID)
            pendingInboxParts.removeValue(forKey: environmentID)
            inboxMetaByID = inboxMetaByID.filter { $0.value.environmentID != environmentID }
            threadRequestTargetsByID = threadRequestTargetsByID.filter { $0.value.environmentID != environmentID }
        }
    }

    func handleInboundFrame(
        environmentID: String,
        socketID: String = "",
        rawJSON: String,
        machineNameLookup: (String) -> String
    ) {
        guard let root = LiveGoatCoreClientProjections.parseJSONObject(rawJSON),
              let frameType = root["type"] as? String else {
            return
        }
        switch frameType {
        case "phone_hello":
            let reportedEnv = (root["environmentId"] as? String) ?? ""
            let label = (root["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            GoatCoreLog.info("Received phone_hello env=\(environmentID) reportedEnv=\(reportedEnv) label=\(label)")
            if !label.isEmpty {
                lock.withLock { hostLabelsByEnv[environmentID] = label }
            }
            onPhoneHello?(environmentID, socketID)
            onWorkspaceChanged?()

        case "projects":
            handleProjectsFrame(root, environmentID: environmentID)
            onWorkspaceChanged?()

        case "cards_reset":
            let remoteNode = ((root["machine"] as? [String: Any])?["nodeId"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            lock.withLock {
                if remoteNode.isEmpty {
                    cardsByEnv.removeValue(forKey: environmentID)
                } else {
                    cardsByEnv[environmentID] = cardsByEnv[environmentID]?.filter {
                        $0.value.summary.machineID != remoteNode
                    }
                }
            }
            onWorkspaceChanged?()

        case "card_changed":
            if let card = root["card"] as? [String: Any] {
                upsertCards([card], environmentID: environmentID, machineNameLookup: machineNameLookup)
                onWorkspaceChanged?()
            }

        case "cards_changed":
            if let cards = root["cards"] as? [[String: Any]], !cards.isEmpty {
                upsertCards(cards, environmentID: environmentID, machineNameLookup: machineNameLookup)
                onWorkspaceChanged?()
            }

        case "card_removed":
            if let threadID = (root["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !threadID.isEmpty {
                let scoped = HostScopedThreadID.format(environmentID: environmentID, threadID: threadID)
                _ = lock.withLock { cardsByEnv[environmentID]?.removeValue(forKey: scoped) }
                onWorkspaceChanged?()
            }

        case "cards_caught_up":
            let count = lock.withLock { cardsByEnv[environmentID]?.count ?? 0 }
            GoatCoreLog.info("Cards caught up env=\(environmentID) count=\(count)")
            onWorkspaceChanged?()

        case "inbox":
            handleInboxFrame(root, environmentID: environmentID, machineNameLookup: machineNameLookup)
            onWorkspaceChanged?()

        case "thread_event":
            if let rawThreadID = (root["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !rawThreadID.isEmpty {
                if let line = root["line"] as? [String: Any] {
                    registerInlineRequestTargets(in: [line], environmentID: environmentID, rawThreadID: rawThreadID)
                }
                onThreadChanged?(environmentID, rawThreadID)
            }

        case "thread_event_batch":
            if let rawThreadID = (root["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !rawThreadID.isEmpty {
                if let lines = root["lines"] as? [[String: Any]] {
                    registerInlineRequestTargets(in: lines, environmentID: environmentID, rawThreadID: rawThreadID)
                }
                onThreadChanged?(environmentID, rawThreadID)
            }

        case "thread_reset":
            if let rawThreadID = (root["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !rawThreadID.isEmpty {
                onThreadChanged?(environmentID, rawThreadID)
            }

        case "error":
            let code = (root["code"] as? String) ?? "unknown"
            let msg = (root["message"] as? String) ?? ""
            let reqID = (root["reqId"] as? String) ?? ""
            let subID = (root["subId"] as? String) ?? ""
            GoatCoreLog.warning("Host error frame env=\(environmentID) code=\(code) reqId=\(reqID) subId=\(subID) msg=\(msg)")

        default:
            break
        }
    }

    private func registerInlineRequestTargets(in lines: [[String: Any]], environmentID: String, rawThreadID: String) {
        for line in lines {
            if let reqID = (line["requestId"] as? String)?.nilIfEmpty {
                recordThreadRequestTarget(requestID: reqID, environmentID: environmentID, threadID: rawThreadID)
            }
            if let nested = line["item"] as? [String: Any],
               let reqID = (nested["requestId"] as? String)?.nilIfEmpty {
                recordThreadRequestTarget(requestID: reqID, environmentID: environmentID, threadID: rawThreadID)
            }
        }
    }

    private func handleProjectsFrame(_ root: [String: Any], environmentID: String) {
        guard let projects = root["projects"] as? [[String: Any]] else { return }
        var map: [String: String] = [:]
        for project in projects {
            guard let id = (project["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else { continue }
            let title = (project["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? (project["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? (project["workspaceRoot"] as? String).flatMap(Self.lastPathComponentName)
            if let title { map[id] = title }
        }
        lock.withLock {
            projectNamesByEnv[environmentID] = map
            guard var envCards = cardsByEnv[environmentID] else { return }
            for (key, entry) in envCards {
                guard let pid = entry.projectID, let resolvedTitle = map[pid],
                      entry.summary.projectName != resolvedTitle else { continue }
                let s = entry.summary
                let updated = ThreadSummary(
                    id: s.id, title: s.title, projectName: resolvedTitle, machineName: s.machineName,
                    previewText: s.previewText, updatedRelativeLabel: s.updatedRelativeLabel, runState: s.runState,
                    unreadCount: s.unreadCount, isPinned: s.isPinned, isArchived: s.isArchived,
                    isOwnedAgent: s.isOwnedAgent, machineID: s.machineID
                )
                envCards[key] = (updated, entry.updatedMs, pid)
            }
            cardsByEnv[environmentID] = envCards
        }
    }

    private func upsertCards(
        _ cards: [[String: Any]],
        environmentID: String,
        machineNameLookup: (String) -> String
    ) {
        let (cachedLabel, projectNames) = lock.withLock {
            (hostLabelsByEnv[environmentID], projectNamesByEnv[environmentID] ?? [:])
        }
        let defaultName = cachedLabel ?? machineNameLookup(environmentID)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        var parsed: [(key: String, summary: ThreadSummary, updatedMs: Int64, projectID: String?)] = []
        parsed.reserveCapacity(cards.count)
        for obj in cards {
            if let entry = parseThreadCard(
                obj,
                environmentID: environmentID,
                defaultEnvName: defaultName,
                projectNames: projectNames,
                nowMs: nowMs
            ) {
                parsed.append(entry)
            }
        }
        guard !parsed.isEmpty else { return }
        lock.withLock {
            var envCards = cardsByEnv[environmentID] ?? [:]
            for entry in parsed {
                envCards[entry.key] = (entry.summary, entry.updatedMs, entry.projectID)
            }
            cardsByEnv[environmentID] = envCards
        }
    }

    private func handleInboxFrame(
        _ root: [String: Any],
        environmentID: String,
        machineNameLookup: (String) -> String
    ) {
        let itemsArr = (root["items"] as? [[String: Any]]) ?? []
        let completedItems: [[String: Any]]? = lock.withLock {
            guard let part = root["part"] as? [String: Any] else {
                pendingInboxParts.removeValue(forKey: environmentID)
                return itemsArr
            }
            let snapshotID = (part["snapshotId"] as? String) ?? ""
            let index = (part["index"] as? Int) ?? -1
            let last = (part["last"] as? Bool) ?? false
            var accumulator: PendingInboxParts
            if index == 0 {
                accumulator = PendingInboxParts(snapshotID: snapshotID, nextIndex: 1, items: itemsArr)
            } else if var existing = pendingInboxParts[environmentID],
                      existing.snapshotID == snapshotID,
                      existing.nextIndex == index {
                existing.items.append(contentsOf: itemsArr)
                existing.nextIndex = index + 1
                accumulator = existing
            } else {
                pendingInboxParts.removeValue(forKey: environmentID)
                return nil
            }
            if last {
                pendingInboxParts.removeValue(forKey: environmentID)
                return accumulator.items
            }
            pendingInboxParts[environmentID] = accumulator
            return nil
        }

        guard let completedItems else { return }
        let envName = lock.withLock { hostLabelsByEnv[environmentID] } ?? machineNameLookup(environmentID)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        var projected: [InboxDecisionItem] = []
        var metas: [InboxResolutionMeta] = []
        for obj in completedItems {
            let status = ((obj["status"] as? String) ?? "open").lowercased()
            guard status == "open" else { continue }
            if let (item, meta) = parseDecisionItem(obj, environmentID: environmentID, envName: envName, nowMs: nowMs) {
                projected.append(item)
                metas.append(meta)
            }
        }
        lock.withLock {
            inboxByEnv[environmentID] = projected
            inboxMetaByID = inboxMetaByID.filter { $0.value.environmentID != environmentID }
            for meta in metas {
                inboxMetaByID[meta.itemID] = meta
                if !meta.requestID.isEmpty {
                    inboxMetaByID[meta.requestID] = meta
                }
            }
        }
        GoatCoreLog.info("Inbox updated env=\(environmentID) openItems=\(projected.count)")
    }

    private func parseThreadCard(
        _ obj: [String: Any],
        environmentID: String,
        defaultEnvName: String,
        projectNames: [String: String],
        nowMs: Int64
    ) -> (key: String, summary: ThreadSummary, updatedMs: Int64, projectID: String?)? {
        guard let rawID = (obj["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawID.isEmpty else {
            return nil
        }
        let remoteMachine = obj["machine"] as? [String: Any]
        let envID = (remoteMachine?["nodeId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty ?? environmentID
        let envName = (remoteMachine?["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty ?? defaultEnvName
        let title = (obj["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty ?? "Untitled thread"
        let projectID = (obj["projectId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let rawFallback = projectID.flatMap { Self.looksLikeUUID($0) ? nil : $0 }
        let resolvedProjectName = projectID.flatMap { projectNames[$0] }
            ?? (obj["projectName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (obj["effectiveCwd"] as? String).flatMap(Self.lastPathComponentName)
            ?? (obj["repositoryKey"] as? String).flatMap(Self.lastPathComponentName)
            ?? rawFallback
            ?? ""
        let rawStatus = ((obj["status"] as? String) ?? "idle").lowercased()
        let openAsks = (obj["openAsks"] as? Int) ?? 0
        // JSONSerialization decodes explicit JSON `null` (`"needsYou": null`) as `NSNull`, which is `!= nil`.
        let needsYouObj = obj["needsYou"] as? [String: Any]
        let hasNeedsYou = (needsYouObj != nil) || openAsks > 0 || rawStatus == "needs_you"
        let activeRunID = (obj["activeRunId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let isRunning = !activeRunID.isEmpty || rawStatus == "running" || rawStatus == "working"
        let runState: ThreadRunState
        if hasNeedsYou {
            runState = .needsApproval
        } else if isRunning {
            runState = .running
        } else if rawStatus == "failed" || rawStatus == "error" {
            runState = .failed
        } else {
            runState = .idle
        }
        let updatedRaw = (obj["lastActivityAt"] as? String)?.nilIfEmpty ?? (obj["updatedAt"] as? String)
        let updatedMs = Self.parseRFC3339Ms(updatedRaw) ?? nowMs
        let unreadFlag = (obj["unread"] as? Bool) ?? false
        let unreadCount = max(openAsks, unreadFlag ? 1 : 0)
        let scopedID = HostScopedThreadID.format(environmentID: envID, threadID: rawID)
        let summary = ThreadSummary(
            id: scopedID,
            title: title,
            projectName: resolvedProjectName,
            machineName: envName,
            previewText: (obj["latestAnswerExcerpt"] as? String) ?? "",
            updatedRelativeLabel: LiveGoatCoreClientProjections.relativeTimestampLabel(epochMs: updatedMs),
            runState: runState,
            unreadCount: unreadCount,
            isPinned: ((obj["pinnedAt"] as? String)?.nilIfEmpty != nil),
            isArchived: ((obj["archivedAt"] as? String)?.nilIfEmpty != nil),
            isOwnedAgent: ((obj["kind"] as? String)?.lowercased() != "worker"),
            machineID: envID
        )
        return (scopedID, summary, updatedMs, projectID)
    }

    private static func lastPathComponentName(_ rawPath: String) -> String? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let component = URL(fileURLWithPath: trimmed).lastPathComponent
        return component.isEmpty || component == "/" ? nil : component
    }

    /// Rejects raw UUID project IDs (RN `projectFolderLabel` in `contracts-rs/src/folderPlacement.ts:55-77`).
    static func looksLikeUUID(_ value: String) -> Bool {
        UUID(uuidString: value) != nil
    }

    private func parseDecisionItem(
        _ obj: [String: Any],
        environmentID: String,
        envName: String,
        nowMs: Int64
    ) -> (InboxDecisionItem, InboxResolutionMeta)? {
        guard let itemID = (obj["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !itemID.isEmpty else {
            return nil
        }
        let source = ((obj["source"] as? String) ?? "pending_request").lowercased()
        let rawKind = ((obj["kind"] as? String) ?? "").lowercased()
        let fromObj = obj["from"] as? [String: Any]
        let dockObj = obj["dock"] as? [String: Any]
        let pendingObj = obj["pending"] as? [String: Any]
        let rawThreadID = (pendingObj?["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (dockObj?["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (fromObj?["threadId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? ""
        let requestID = (pendingObj?["requestId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (dockObj?["requestId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? itemID

        let rawQuestions = (pendingObj?["questions"] as? [[String: Any]]) ?? []
        let firstQuestion = rawQuestions.first
        let firstQuestionID = (firstQuestion?["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let approvalObj = pendingObj?["approval"] as? [String: Any]
        let hasApproval = approvalObj != nil

        let kind: InboxDecisionKind
        let requiresBio: Bool
        if rawKind == "approval" || hasApproval {
            kind = .approval
            requiresBio = true
        } else if source == "decision" || rawKind == "decision" {
            kind = .decision
            requiresBio = false
        } else if rawKind == "handoff" {
            kind = .handoff
            requiresBio = false
        } else if rawKind == "secret" {
            kind = .secret
            requiresBio = false
        } else if rawKind == "question" || rawKind == "user_input" || firstQuestion != nil {
            kind = .userInput
            requiresBio = false
        } else {
            kind = .approval
            requiresBio = true
        }

        var options: [(id: String, label: String)] = []
        var decisionOptions: [InboxDecisionOption] = []
        if let topOpts = obj["options"] as? [[String: Any]] {
            for opt in topOpts {
                let id = (opt["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let label = (opt["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? id
                let consequence = (opt["consequence"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                if !label.isEmpty {
                    let resolvedID = id.isEmpty ? label : id
                    options.append((resolvedID, label))
                    decisionOptions.append(InboxDecisionOption(id: resolvedID, label: label, consequence: consequence))
                }
            }
        }
        let projectedQuestions: [InboxQuestion] = rawQuestions.enumerated().compactMap { index, qObj in
            let qID = (qObj["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "q-\(index)"
            let qText = (qObj["question"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? (qObj["prompt"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? ""
            guard !qText.isEmpty else { return nil }
            let qHeader = (qObj["header"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            let qOpts: [InboxQuestionOption] = ((qObj["options"] as? [[String: Any]]) ?? []).compactMap { opt in
                let label = (opt["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                    ?? (opt["value"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                    ?? ""
                guard !label.isEmpty else { return nil }
                let desc = (opt["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                return InboxQuestionOption(label: label, description: desc)
            }
            let multi = (qObj["multiSelect"] as? Bool) ?? false
            let allowsCustom = (qObj["allowsCustomAnswer"] as? Bool) ?? true
            return InboxQuestion(
                id: qID,
                header: qHeader,
                question: qText,
                options: qOpts,
                multiSelect: multi,
                allowsCustomAnswer: allowsCustom
            )
        }
        if options.isEmpty, let qOpts = firstQuestion?["options"] as? [[String: Any]] {
            for opt in qOpts {
                let val = (opt["value"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let label = (opt["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? val
                if !label.isEmpty { options.append((val.isEmpty ? label : val, label)) }
            }
        }

        let threadTitle = (fromObj?["threadTitle"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let title = (obj["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? threadTitle
            ?? "Attention needed"
        let summary = (obj["context"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (approvalObj?["prompt"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (firstQuestion?["question"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? "Action required on \(envName)"
        let updatedRaw = (obj["updatedAt"] as? String)?.nilIfEmpty ?? (obj["createdAt"] as? String)
        let tsMs = Self.parseRFC3339Ms(updatedRaw) ?? nowMs
        let scopedThreadID = HostScopedThreadID.format(
            environmentID: environmentID,
            threadID: rawThreadID.isEmpty ? itemID : rawThreadID
        )

        let approvalRequest: InboxApprovalRequest? = kind == .approval
            ? InboxApprovalRequest(
                detail: (approvalObj?["prompt"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? summary,
                reason: (approvalObj?["reason"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
                isLive: true
            ) : nil
        let durableDecision: InboxDurableDecision? = kind == .decision
            ? InboxDurableDecision(title: title, context: summary, options: decisionOptions, recommendedOptionID: (obj["recommendedOptionId"] as? String)?.nilIfEmpty)
            : nil
        let item = InboxDecisionItem(
            id: itemID, threadID: scopedThreadID, kind: kind, title: title, summary: summary,
            sourceLabel: envName, ageLabel: LiveGoatCoreClientProjections.relativeTimestampLabel(epochMs: tsMs),
            requiresBiometricApproval: requiresBio, machineID: environmentID, threadTitle: threadTitle,
            approval: approvalRequest, questions: projectedQuestions, decision: durableDecision
        )
        let meta = InboxResolutionMeta(
            itemID: itemID, environmentID: environmentID, threadID: rawThreadID, requestID: requestID,
            source: source, firstQuestionID: firstQuestionID, options: options
        )
        return (item, meta)
    }

    static func parseRFC3339Ms(_ raw: String?) -> Int64? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return Int64(date.timeIntervalSince1970 * 1000.0) }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text).map { Int64($0.timeIntervalSince1970 * 1000.0) }
    }

    private static func currentRFC3339UTC() -> String {
        let fmt = ISO8601DateFormatter()
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.formatOptions = [.withInternetDateTime]
        return fmt.string(from: Date())
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
