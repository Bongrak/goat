import Foundation

/// Pure wire JSON & Rust FFI projection helpers for `LiveGoatCoreClient`.
/// Aligned 1:1 with `crates/goat2-contracts` (`HostFrame::Page`, `LogLine`, `FfiShellCard`, `FfiActivityItem`).
enum LiveGoatCoreClientProjections {
    static let maxSafeWireInteger: Int64 = 9_007_199_254_740_991

    static func encodeJSON(_ object: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    static func parseJSONObject(_ raw: String?) -> [String: Any]? {
        guard let raw, !raw.isEmpty, let data = raw.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func parseJSONArray(_ raw: String?) -> [[String: Any]] {
        guard let raw, !raw.isEmpty, let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return arr
    }

    static func projectThreadSummary(
        from card: NativeShellCardRecord,
        machineNameLookup: (String) -> String
    ) -> ThreadSummary {
        let scopedID = HostScopedThreadID.format(environmentID: card.environmentID, threadID: card.threadID)
        let runState: ThreadRunState
        let lower = card.status.lowercased()
        if card.needsYou || lower == "needs_approval" || lower == "needs_you" {
            runState = .needsApproval
        } else if card.running || lower == "running" {
            runState = .running
        } else if lower == "failed" || lower == "error" {
            runState = .failed
        } else {
            runState = .idle
        }
        let cleanedProject = UUID(uuidString: card.projectName) == nil ? card.projectName : ""
        return ThreadSummary(
            id: scopedID,
            title: card.title.isEmpty ? "Untitled thread" : card.title,
            projectName: cleanedProject,
            machineName: machineNameLookup(card.environmentID),
            previewText: card.previewText,
            updatedRelativeLabel: relativeTimestampLabel(epochMs: card.updatedAtMs),
            runState: runState,
            unreadCount: max(0, card.unreadCount),
            isPinned: card.pinned,
            isArchived: card.archived,
            isOwnedAgent: card.ownedAgent,
            machineID: card.environmentID
        )
    }

    static func projectInboxItem(
        from item: NativeActivityItemRecord,
        machineNameLookup: (String) -> String
    ) -> InboxDecisionItem {
        let scopedThreadID = HostScopedThreadID.format(environmentID: item.environmentID, threadID: item.threadID)
        let kind: InboxDecisionKind
        let requiresBio: Bool
        switch (item.reason ?? "").lowercased() {
        case "approval", "pending_approval", "actionable_proposed_plan":
            kind = .approval
            requiresBio = true
        case "decision":
            kind = .decision
            requiresBio = false
        case "handoff":
            kind = .handoff
            requiresBio = false
        case "secret":
            kind = .secret
            requiresBio = false
        case "question", "pending_user_input", "pending_guest_message":
            kind = .userInput
            requiresBio = false
        default:
            kind = .userInput
            requiresBio = false
        }
        return InboxDecisionItem(
            id: item.id,
            threadID: scopedThreadID,
            kind: kind,
            title: item.title.isEmpty ? "Activity" : item.title,
            summary: item.summary,
            sourceLabel: machineNameLookup(item.environmentID),
            ageLabel: relativeTimestampLabel(epochMs: item.updatedAtMs),
            requiresBiometricApproval: requiresBio,
            machineID: item.environmentID,
            approval: kind == .approval ? InboxApprovalRequest(detail: item.summary) : nil,
            questions: kind == .userInput && !item.summary.isEmpty
                ? [InboxQuestion(id: item.id, question: item.summary, allowsCustomAnswer: true)]
                : []
        )
    }

    /// Projects `HostFrame::Page` (`lines: Vec<LogLine>`) — and also tolerates `items`/`messages` envelopes —
    /// returning both mapped messages and the highest observed `seq` for `mark_read`.
    static func projectThreadPage(
        json: String?,
        activeMarkdownOverride: String?
    ) -> (messages: [ThreadMessageItem], maxSeq: UInt64) {
        let root = parseJSONObject(json)
        let pageObj = (root?["page"] as? [String: Any]) ?? root
        let rawEntries: [[String: Any]]
        if let lines = pageObj?["lines"] as? [[String: Any]] {
            rawEntries = lines
        } else if let items = pageObj?["items"] as? [[String: Any]] {
            rawEntries = items
        } else if let msgs = pageObj?["messages"] as? [[String: Any]] {
            rawEntries = msgs
        } else {
            rawEntries = []
        }

        var maxSeq: UInt64 = 0
        var hostRequestIDByItemID: [String: String] = [:]
        for entry in rawEntries {
            let tag = (entry["type"] as? String ?? "").lowercased()
            if tag == "request.opened" || tag == "request_opened",
               let reqID = (entry["requestId"] as? String), !reqID.isEmpty,
               let itemID = (entry["itemId"] as? String), !itemID.isEmpty {
                hostRequestIDByItemID[itemID] = reqID
            }
        }
        var messages: [ThreadMessageItem] = []
        messages.reserveCapacity(rawEntries.count)

        for (index, entry) in rawEntries.enumerated() {
            if let seq = uint64Value(entry["seq"]), seq > maxSeq { maxSeq = seq }
            let typeTag = (entry["type"] as? String ?? entry["role"] as? String ?? "").lowercased()
            if typeTag == "request.resolved" {
                applyRequestResolution(entry, into: &messages)
                continue
            }
            if ignoredLogLineTypes.contains(typeTag) { continue }
            if typeTag == "item.completed", let nested = entry["item"] as? [String: Any] {
                if let completedMsg = projectCompletedTurnItem(
                    nested,
                    seq: uint64Value(entry["seq"]),
                    index: index,
                    timestamp: formatTimestampLabel(entry["at"] ?? entry["timestamp"] ?? entry["createdAtMs"]),
                    hostRequestIDByItemID: hostRequestIDByItemID
                ) {
                    appendOrDeduplicateDecisionMessage(completedMsg, into: &messages)
                }
                continue
            }
            let id = (entry["id"] as? String)
                ?? (entry["itemId"] as? String)
                ?? (entry["inputId"] as? String)
                ?? (entry["requestId"] as? String)
                ?? uint64Value(entry["seq"]).map { "seq-\($0)" }
                ?? "msg-\(index)"
            let timestamp = formatTimestampLabel(entry["at"] ?? entry["timestamp"] ?? entry["createdAtMs"])
            let text = extractLineBody(entry)
            let role = mapRole(typeTag: typeTag)
            let author = (entry["author"] as? String)
                ?? (role == .user ? "You" : (role == .assistant ? "GOAT" : (role == .tool ? "Tool" : "System")))

            let inlineApproval = parseInlineApproval(entry, typeTag: typeTag)
            let askRequest = parseAskRequest(entry, typeTag: typeTag)
            if text.isEmpty && inlineApproval == nil && askRequest == nil {
                continue
            }

            appendOrDeduplicateDecisionMessage(
                ThreadMessageItem(
                    id: id,
                    role: role,
                    authorLabel: author,
                    body: text,
                    timestampLabel: timestamp,
                    isStreaming: (entry["streaming"] as? Bool) ?? (entry["isStreaming"] as? Bool) ?? false,
                    toolCalls: [],
                    diffPreview: nil,
                    inlineApproval: inlineApproval,
                    askRequest: askRequest
                ),
                into: &messages
            )
        }

        if let activeMarkdownOverride, !activeMarkdownOverride.isEmpty {
            if let lastIdx = messages.lastIndex(where: { $0.role == .assistant && $0.isStreaming }) {
                let existing = messages[lastIdx]
                messages[lastIdx] = ThreadMessageItem(
                    id: existing.id,
                    role: existing.role,
                    authorLabel: existing.authorLabel,
                    body: activeMarkdownOverride,
                    timestampLabel: existing.timestampLabel,
                    isStreaming: true,
                    toolCalls: existing.toolCalls,
                    diffPreview: existing.diffPreview,
                    inlineApproval: existing.inlineApproval,
                    askRequest: existing.askRequest
                )
            } else {
                messages.append(ThreadMessageItem(
                    id: "streaming-tail",
                    role: .assistant,
                    authorLabel: "GOAT",
                    body: activeMarkdownOverride,
                    timestampLabel: "Now",
                    isStreaming: true
                ))
            }
        }

        return (messages, maxSeq)
    }

    static func projectBots(
        json: String?,
        machineName: String
    ) -> [BotRosterItem] {
        guard let root = parseJSONObject(json) else { return [] }
        let items = (root["bots"] as? [[String: Any]])
            ?? (root["items"] as? [[String: Any]])
            ?? []
        return items.compactMap { dict in
            guard let id = (dict["id"] as? String) ?? (dict["botId"] as? String), !id.isEmpty else {
                return nil
            }
            let name = (dict["name"] as? String) ?? id
            let role = (dict["description"] as? String) ?? (dict["role"] as? String) ?? "Host agent"
            let stateStr = (dict["status"] as? String ?? "idle").lowercased()
            let state: BotActivityState
            switch stateStr {
            case "working", "running": state = .working
            case "needs_attention", "needs_you", "waiting": state = .needsAttention
            case "offline": state = .offline
            default: state = .idle
            }
            return BotRosterItem(
                id: id,
                name: name,
                roleSummary: role,
                machineName: machineName,
                activityState: state,
                needsYou: state == .needsAttention,
                unreadCount: (dict["unreadCount"] as? Int) ?? 0,
                activeThreadID: dict["activeThreadId"] as? String,
                isOwnedAgent: (dict["owned"] as? Bool) ?? true,
                defaultModelLabel: (dict["defaultModel"] as? String) ?? "Default"
            )
        }
    }

    /// Projects only thread message outbox entries (filtering out `offlineApproval` records).
    static func projectOutboxEntries(_ records: [NativeOutboxEntryRecord]) -> [OutboxMessageEntry] {
        records.compactMap { rec in
            guard rec.kind == .threadMessage else { return nil }
            let payload = parseJSONObject(rec.payloadJSON)
            let text = (payload?["text"] as? String) ?? ""
            let status: OutboxEntryStatus
            switch rec.status.lowercased() {
            case "sending", "in_flight":
                status = .sending
            case "failed", "failed_permanent":
                status = .failed(rec.lastError ?? "Delivery failed")
            case "delivered":
                return nil
            default:
                status = .queued
            }
            return OutboxMessageEntry(
                id: rec.entryID,
                threadID: HostScopedThreadID.format(environmentID: rec.environmentID, threadID: rec.scopeID),
                text: text,
                attachments: [],
                createdLabel: status == .sending ? "Sending" : "Queued",
                status: status
            )
        }
    }

    /// Converts UI snooze duration label (`15m`, `1h`, `4h`, `Tomorrow`, etc.) into a strict RFC 3339 UTC timestamp.
    static func snoozedUntilRFC3339(durationLabel: String, now: Date = Date()) -> String {
        let lower = durationLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let seconds: TimeInterval
        if lower.contains("15") {
            seconds = 15 * 60
        } else if lower.contains("30") {
            seconds = 30 * 60
        } else if lower.contains("4h") || lower.contains("4 hour") {
            seconds = 4 * 3600
        } else if lower.contains("tomorrow") || lower.contains("24h") || lower.contains("1d") {
            seconds = 24 * 3600
        } else {
            seconds = 3600
        }
        let target = now.addingTimeInterval(seconds)
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: target)
    }

    /// Maps UI execution/composer mode strictly onto `goat2-contracts` `InputMode` (`steer|followup|collect|interrupt`).
    static func wireInputMode(for config: ComposerConfiguration?) -> String {
        guard let config else { return "followup" }
        switch config.mode {
        case .auto: return "followup"
        case .plan: return "collect"
        case .ask: return "steer"
        }
    }

    static func defaultLibrarySections(threadCount: Int, machineCount: Int) -> [LibrarySectionSummary] {
        [
            LibrarySectionSummary(
                id: "files",
                title: "Files",
                subtitle: "Workspace files across paired machines",
                sfSymbol: "folder",
                itemCount: threadCount
            ),
            LibrarySectionSummary(
                id: "machines",
                title: "Machines",
                subtitle: "\(machineCount) paired host\(machineCount == 1 ? "" : "s")",
                sfSymbol: "desktopcomputer",
                itemCount: machineCount
            ),
        ]
    }

    /// Extracts the host-assigned `inputId` returned by `send_input` (`CommandValue.input_id`) so
    /// optimistic user messages reconcile 1:1 against `input.accepted` in `read_page`.
    static func extractInputID(from rpcJSON: String?) -> String? {
        guard let root = parseJSONObject(rpcJSON) else { return nil }
        if let direct = (root["inputId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !direct.isEmpty {
            return direct
        }
        if let value = root["value"] as? [String: Any],
           let nested = (value["inputId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !nested.isEmpty {
            return nested
        }
        return nil
    }

    // MARK: - Private Helpers

    private static let ignoredLogLineTypes: Set<String> = [
        "thread.created", "thread.changed", "run.started", "run.accepted", "run.finished",
        "input.delivered", "input.changed", "input.steering", "input.steer_read",
        "checkpoint", "goal.updated", "provider.switched", "session.cleared",
        "branch.switched", "child.started", "child.reported",
    ]

    /// Deduplicates `request.opened` and `item.completed(approval_request|user_input_request)`
    /// sharing the same `requestId` so a single approval/question never renders twice in the feed.
    private static func appendOrDeduplicateDecisionMessage(
        _ message: ThreadMessageItem,
        into messages: inout [ThreadMessageItem]
    ) {
        if let apprID = message.inlineApproval?.decisionID,
           let idx = messages.firstIndex(where: { $0.inlineApproval?.decisionID == apprID }) {
            let existing = messages[idx]
            let mergedBody = existing.body.count >= message.body.count ? existing.body : message.body
            let existingAppr = existing.inlineApproval
            let nextAppr = message.inlineApproval
            let mergedAppr = ThreadInlineApprovalCard(
                decisionID: apprID,
                title: existingAppr?.title ?? nextAppr?.title ?? "Approval required",
                summary: (existingAppr?.summary.count ?? 0) >= (nextAppr?.summary.count ?? 0)
                    ? (existingAppr?.summary ?? mergedBody)
                    : (nextAppr?.summary ?? mergedBody),
                requiresBiometricApproval: true,
                resolutionLabel: nextAppr?.resolutionLabel ?? existingAppr?.resolutionLabel
            )
            messages[idx] = ThreadMessageItem(
                id: existing.id, role: existing.role, authorLabel: existing.authorLabel, body: mergedBody,
                timestampLabel: existing.timestampLabel, isStreaming: false,
                inlineApproval: mergedAppr, askRequest: existing.askRequest
            )
            return
        }
        if let askID = message.askRequest?.decisionID,
           let idx = messages.firstIndex(where: { $0.askRequest?.decisionID == askID }) {
            let existing = messages[idx]
            if (message.askRequest?.questions.count ?? 0) > (existing.askRequest?.questions.count ?? 0) {
                messages[idx] = message
            }
            return
        }
        messages.append(message)
    }

    private static func applyRequestResolution(
        _ entry: [String: Any],
        into messages: inout [ThreadMessageItem]
    ) {
        guard let reqID = (entry["requestId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !reqID.isEmpty else { return }
        let outcome = ((entry["outcome"] as? String) ?? "").lowercased()
        let resolutionLabel: String = switch outcome {
        case "accept", "acceptforsession", "acceptalways", "approved": "Approved"
        case "decline", "denied": "Denied"
        case "cancel", "cancelled", "withdrawn", "expired": "Cancelled"
        case "answered", "decided": (entry["text"] as? String) ?? "Answered"
        default: outcome.isEmpty ? "Resolved" : outcome.capitalized
        }
        for idx in messages.indices {
            let msg = messages[idx]
            if let appr = msg.inlineApproval, appr.decisionID == reqID {
                let updated = ThreadInlineApprovalCard(
                    decisionID: appr.decisionID, title: appr.title, summary: appr.summary,
                    requiresBiometricApproval: appr.requiresBiometricApproval, resolutionLabel: resolutionLabel
                )
                messages[idx] = ThreadMessageItem(
                    id: msg.id, role: msg.role, authorLabel: msg.authorLabel, body: msg.body,
                    timestampLabel: msg.timestampLabel, isStreaming: false,
                    inlineApproval: updated, askRequest: msg.askRequest
                )
            }
        }
    }

    private static func projectCompletedTurnItem(
        _ item: [String: Any],
        seq: UInt64?,
        index: Int,
        timestamp: String,
        hostRequestIDByItemID: [String: String]
    ) -> ThreadMessageItem? {
        let id = (item["id"] as? String) ?? seq.map { "seq-\($0)" } ?? "item-\(index)"
        let bodyType = ((item["type"] as? String) ?? "").lowercased()
        switch bodyType {
        case "user_message":
            let text = (item["text"] as? String) ?? ""
            guard !text.isEmpty else { return nil }
            return ThreadMessageItem(id: id, role: .user, authorLabel: "You", body: text, timestampLabel: timestamp, isStreaming: false)
        case "assistant_message":
            let text = (item["text"] as? String) ?? ""
            guard !text.isEmpty else { return nil }
            return ThreadMessageItem(id: id, role: .assistant, authorLabel: "GOAT", body: text, timestampLabel: timestamp, isStreaming: (item["streaming"] as? Bool) ?? false)
        case "proposed_plan":
            let md = (item["markdown"] as? String) ?? ""
            guard !md.isEmpty else { return nil }
            return ThreadMessageItem(id: id, role: .assistant, authorLabel: "Plan", body: md, timestampLabel: timestamp, isStreaming: false)
        case "command_execution":
            let cmd = (item["input"] as? String) ?? ""
            let out = (item["output"] as? String) ?? ""
            return ThreadMessageItem(id: id, role: .tool, authorLabel: "Command", body: out.isEmpty ? cmd : "\(cmd)\n\(out)", timestampLabel: timestamp, isStreaming: false)
        case "approval_request":
            let reqID = hostRequestIDByItemID[id] ?? (item["requestId"] as? String) ?? id
            let prompt = (item["prompt"] as? String) ?? (item["reason"] as? String) ?? "Approval required"
            return ThreadMessageItem(
                id: reqID, role: .assistant, authorLabel: "Approval", body: prompt, timestampLabel: timestamp, isStreaming: false,
                inlineApproval: ThreadInlineApprovalCard(decisionID: reqID, title: "Approval required", summary: prompt, requiresBiometricApproval: true, resolutionLabel: nil)
            )
        case "user_input_request":
            let reqID = hostRequestIDByItemID[id] ?? (item["requestId"] as? String) ?? id
            let q0 = (item["questions"] as? [[String: Any]])?.first
            let question = (q0?["question"] as? String) ?? "Input requested"
            let opts = ((q0?["options"] as? [[String: Any]]) ?? []).compactMap { ($0["label"] as? String) ?? ($0["value"] as? String) }
            return ThreadMessageItem(
                id: reqID, role: .assistant, authorLabel: "Question", body: question, timestampLabel: timestamp, isStreaming: false,
                askRequest: ThreadAskRequestCard(
                    decisionID: reqID,
                    question: question,
                    options: opts,
                    allowCustomAnswer: true,
                    answeredText: nil
                )
            )
        default:
            return nil
        }
    }

    private static func mapRole(typeTag: String) -> ThreadMessageRole {
        if typeTag.contains("user") || typeTag.contains("input") {
            return .user
        }
        if typeTag.contains("tool") {
            return .tool
        }
        if typeTag.contains("system") || typeTag.contains("status") || typeTag.contains("error") {
            return .system
        }
        return .assistant
    }

    private static func extractLineBody(_ entry: [String: Any]) -> String {
        if let text = entry["text"] as? String, !text.isEmpty { return text }
        if let body = entry["body"] as? String, !body.isEmpty { return body }
        if let content = entry["content"] as? String, !content.isEmpty { return content }
        if let summary = entry["summary"] as? String, !summary.isEmpty { return summary }
        if let message = entry["message"] as? String, !message.isEmpty { return message }
        if let payload = entry["payload"] as? [String: Any] {
            if let text = payload["text"] as? String, !text.isEmpty { return text }
            if let summary = payload["summary"] as? String, !summary.isEmpty { return summary }
            if let prompt = payload["prompt"] as? String, !prompt.isEmpty { return prompt }
        }
        return ""
    }

    private static func parseInlineApproval(_ entry: [String: Any], typeTag: String) -> ThreadInlineApprovalCard? {
        let reqKind = (entry["kind"] as? String ?? "").lowercased()
        let isRequestApproval = (typeTag == "request.opened" || typeTag == "request_opened") && reqKind != "question" && reqKind != "decision"
        guard typeTag.contains("approval") || typeTag.contains("permission") || isRequestApproval else {
            return nil
        }
        let requestID = (entry["requestId"] as? String) ?? (entry["id"] as? String) ?? ""
        guard !requestID.isEmpty else { return nil }
        let approvalKind = ((entry["approval"] as? [String: Any])?["kind"] as? String ?? reqKind).lowercased()
        let title: String = switch approvalKind {
        case "command", "exec", "shell": "Run a command"
        case "file", "file_change", "edit": "Edit files"
        default: (entry["title"] as? String) ?? "Approval required"
        }
        let summary = ((entry["approval"] as? [String: Any])?["prompt"] as? String)
            ?? (entry["context"] as? String)
            ?? extractLineBody(entry)
        return ThreadInlineApprovalCard(
            decisionID: requestID,
            title: title,
            summary: summary.isEmpty ? title : summary,
            requiresBiometricApproval: true,
            resolutionLabel: entry["resolution"] as? String
        )
    }

    private static func parseAskRequest(_ entry: [String: Any], typeTag: String) -> ThreadAskRequestCard? {
        let reqKind = (entry["kind"] as? String ?? "").lowercased()
        let isRequestAsk = (typeTag == "request.opened" || typeTag == "request_opened") && (reqKind == "question" || reqKind == "decision")
        guard typeTag.contains("question") || typeTag.contains("user_input") || typeTag.contains("decision") || isRequestAsk else {
            return nil
        }
        let requestID = (entry["requestId"] as? String) ?? (entry["id"] as? String) ?? ""
        guard !requestID.isEmpty else { return nil }
        let question = (entry["question"] as? String) ?? extractLineBody(entry)
        let options = (entry["options"] as? [String]) ?? []
        return ThreadAskRequestCard(
            decisionID: requestID,
            question: question.isEmpty ? "Host requested input" : question,
            options: options,
            allowCustomAnswer: (entry["allowCustomAnswer"] as? Bool) ?? true,
            answeredText: entry["answeredText"] as? String
        )
    }

    static func uint64Value(_ value: Any?) -> UInt64? {
        if let num = value as? NSNumber {
            guard CFGetTypeID(num) != CFBooleanGetTypeID() else { return nil }
            let val = num.int64Value
            return val >= 0 ? UInt64(val) : nil
        }
        if let str = value as? String {
            return UInt64(str)
        }
        return nil
    }

    private static func formatTimestampLabel(_ raw: Any?) -> String {
        if let ms = uint64Value(raw), ms > 0 {
            return relativeTimestampLabel(epochMs: Int64(ms))
        }
        if let str = raw as? String, !str.isEmpty {
            return str
        }
        return "Now"
    }

    static func relativeTimestampLabel(epochMs: Int64, now: Date = Date()) -> String {
        guard epochMs > 0 else { return "Now" }
        let delta = max(0, Int(now.timeIntervalSince1970 - Double(epochMs) / 1000.0))
        if delta < 60 { return "Now" }
        if delta < 3600 { return "\(delta / 60)m" }
        if delta < 86400 { return "\(delta / 3600)h" }
        return "\(delta / 86400)d"
    }

    private static func relativeFutureLabel(epochMs: Int64, now: Date = Date()) -> String {
        let delta = max(0, Int(Double(epochMs) / 1000.0 - now.timeIntervalSince1970))
        if delta < 3600 { return "\(max(1, delta / 60))m" }
        return "\(delta / 3600)h"
    }
}
