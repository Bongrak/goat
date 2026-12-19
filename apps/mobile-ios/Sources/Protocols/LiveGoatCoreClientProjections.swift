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
        if card.needsYou || lower == "needs_approval" || lower == "needs_you" || lower == "waiting" {
            runState = .needsApproval
        } else if card.running || lower == "running" {
            runState = .running
        } else if lower == "failed" || lower == "error" {
            runState = .failed
        } else {
            runState = .idle
        }
        return ThreadSummary(
            id: scopedID,
            title: card.title.isEmpty ? "Untitled thread" : card.title,
            projectName: card.projectName.isEmpty ? "workspace" : card.projectName,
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
        let bucket: InboxPriorityBucket
        switch item.bucket.lowercased() {
        case "needs_you": bucket = .needsYou
        case "running": bucket = .running
        case "snoozed": bucket = .snoozed
        default: bucket = .unreadDone
        }
        let kind: InboxDecisionKind
        let requiresBio: Bool
        switch (item.reason ?? "").lowercased() {
        case "approval", "pending_approval", "actionable_proposed_plan":
            kind = .approval
            requiresBio = true
        case "question", "pending_user_input", "pending_guest_message":
            kind = .question
            requiresBio = false
        case "run_failed", "runtime_error":
            kind = .runFailure
            requiresBio = false
        default:
            kind = bucket == .running ? .runningUpdate : .completedResult
            requiresBio = false
        }
        let snoozeLabel = item.snoozedUntilMs.map { relativeFutureLabel(epochMs: $0) }
        return InboxDecisionItem(
            id: item.id,
            threadID: scopedThreadID,
            kind: kind,
            title: item.title.isEmpty ? "Activity" : item.title,
            summary: item.summary,
            sourceLabel: machineNameLookup(item.environmentID),
            ageLabel: relativeTimestampLabel(epochMs: item.updatedAtMs),
            requiresBiometricApproval: requiresBio,
            bucket: bucket,
            isUnread: item.unread,
            snoozeUntilLabel: snoozeLabel,
            questionPrompt: kind == .question ? item.summary : nil,
            quickAnswerOptions: []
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
        var messages: [ThreadMessageItem] = []
        messages.reserveCapacity(rawEntries.count)

        for (index, entry) in rawEntries.enumerated() {
            if let seq = uint64Value(entry["seq"]), seq > maxSeq {
                maxSeq = seq
            }
            let typeTag = (entry["type"] as? String ?? entry["role"] as? String ?? "").lowercased()
            let id = (entry["id"] as? String)
                ?? (entry["itemId"] as? String)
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

            messages.append(ThreadMessageItem(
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
            ))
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

    // MARK: - Private Helpers

    private static func mapRole(typeTag: String) -> ThreadMessageRole {
        if typeTag.contains("user") || typeTag == "input" {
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
        if let message = entry["message"] as? String, !message.isEmpty { return message }
        if let payload = entry["payload"] as? [String: Any] {
            if let text = payload["text"] as? String, !text.isEmpty { return text }
            if let summary = payload["summary"] as? String, !summary.isEmpty { return summary }
            if let prompt = payload["prompt"] as? String, !prompt.isEmpty { return prompt }
        }
        return ""
    }

    private static func parseInlineApproval(_ entry: [String: Any], typeTag: String) -> ThreadInlineApprovalCard? {
        guard typeTag.contains("approval") || typeTag.contains("permission") || typeTag == "request_opened" else {
            return nil
        }
        let requestID = (entry["requestId"] as? String) ?? (entry["id"] as? String) ?? ""
        guard !requestID.isEmpty else { return nil }
        let title = (entry["title"] as? String) ?? "Approval required"
        let summary = extractLineBody(entry)
        return ThreadInlineApprovalCard(
            decisionID: requestID,
            title: title,
            summary: summary.isEmpty ? title : summary,
            requiresBiometricApproval: true,
            resolutionLabel: entry["resolution"] as? String
        )
    }

    private static func parseAskRequest(_ entry: [String: Any], typeTag: String) -> ThreadAskRequestCard? {
        guard typeTag.contains("question") || typeTag.contains("user_input") || typeTag.contains("decision") else {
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
