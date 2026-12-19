import Foundation

/// Projects `HostFrame::Page` (`lines: Vec<LogLine>`) into a typed `ThreadFeedSource`
/// with real `Date` timestamps (`L8-01`), run IDs, `latestRun`, and work-log `.activity`
/// entries so the `"Worked for …"` fold works cleanly on live hosts (`L8-05`).
enum LiveGoatCoreClientFeedProjection {
    static func projectFeedSource(
        json: String?,
        messages: [ThreadMessageItem],
        isStreamingActive: Bool
    ) -> ThreadFeedSource? {
        guard let root = LiveGoatCoreClientProjections.parseJSONObject(json) else { return nil }
        let pageObj = (root["page"] as? [String: Any]) ?? root
        let rawEntries: [[String: Any]] = (pageObj["lines"] as? [[String: Any]])
            ?? (pageObj["items"] as? [[String: Any]])
            ?? (pageObj["messages"] as? [[String: Any]])
            ?? []
        guard !rawEntries.isEmpty else { return nil }

        let messageByID = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var entries: [ThreadFeedSourceEntry] = []
        var seenEntryIDs: Set<String> = []
        var activeRunID: String?
        var runStartedAt: [String: Date] = [:]
        var latestRun: ThreadFeedRun?

        for (index, entry) in rawEntries.enumerated() {
            let typeTag = ((entry["type"] as? String) ?? (entry["role"] as? String) ?? "").lowercased()
            let timestamp = parseEntryDate(entry) ?? Date()
            let explicitRunID = (entry["runId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let runID = (explicitRunID?.isEmpty == false) ? explicitRunID : activeRunID

            switch typeTag {
            case "run.started", "run.accepted":
                if let rid = explicitRunID, !rid.isEmpty {
                    activeRunID = rid
                    runStartedAt[rid] = runStartedAt[rid] ?? timestamp
                    latestRun = ThreadFeedRun(
                        runID: rid,
                        status: .running,
                        startedAt: runStartedAt[rid],
                        completedAt: nil,
                        turnEnded: false
                    )
                }
            case "run.finished", "run.completed":
                if let rid = runID, !rid.isEmpty {
                    let outcome = ((entry["status"] as? String) ?? (entry["outcome"] as? String) ?? "completed").lowercased()
                    let status: ThreadFeedRunStatus = switch outcome {
                    case "failed", "error": .failed
                    case "interrupted", "stopped": .interrupted
                    case "cancelled", "canceled": .cancelled
                    default: .completed
                    }
                    latestRun = ThreadFeedRun(
                        runID: rid,
                        status: status,
                        startedAt: runStartedAt[rid] ?? timestamp,
                        completedAt: timestamp,
                        turnEnded: true
                    )
                    if activeRunID == rid { activeRunID = nil }
                }
            case "input.accepted", "user_message":
                let id = (entry["inputId"] as? String) ?? (entry["id"] as? String) ?? "user-\(index)"
                let text = (entry["text"] as? String) ?? ""
                guard !text.isEmpty, seenEntryIDs.insert(id).inserted else { continue }
                let item = messageByID[id] ?? ThreadMessageItem(
                    id: id, role: .user, authorLabel: "You", body: text,
                    timestampLabel: LiveGoatCoreClientProjections.relativeTimestampLabel(
                        epochMs: Int64(timestamp.timeIntervalSince1970 * 1000.0)
                    ),
                    isStreaming: false
                )
                entries.append(.message(ThreadFeedMessage(
                    item: item, runID: runID, createdAt: timestamp, updatedAt: timestamp
                )))
            case "item.completed":
                guard let nested = entry["item"] as? [String: Any] else { continue }
                appendCompletedItem(
                    nested,
                    runID: runID,
                    timestamp: timestamp,
                    index: index,
                    messageByID: messageByID,
                    seenEntryIDs: &seenEntryIDs,
                    entries: &entries
                )
            default:
                break
            }
        }

        guard !entries.isEmpty else { return nil }
        return ThreadFeedSource(
            entries: entries,
            latestRun: latestRun,
            activeWorkStartedAt: isStreamingActive ? latestRun?.startedAt : nil,
            runlessWorkActive: false
        )
    }

    private static func appendCompletedItem(
        _ item: [String: Any],
        runID: String?,
        timestamp: Date,
        index: Int,
        messageByID: [String: ThreadMessageItem],
        seenEntryIDs: inout Set<String>,
        entries: inout [ThreadFeedSourceEntry]
    ) {
        let id = (item["id"] as? String) ?? (item["requestId"] as? String) ?? "item-\(index)"
        let bodyType = ((item["type"] as? String) ?? "").lowercased()
        switch bodyType {
        case "user_message":
            let text = (item["text"] as? String) ?? ""
            guard !text.isEmpty, seenEntryIDs.insert(id).inserted else { return }
            let msg = messageByID[id] ?? ThreadMessageItem(
                id: id, role: .user, authorLabel: "You", body: text, timestampLabel: "Now", isStreaming: false
            )
            entries.append(.message(ThreadFeedMessage(item: msg, runID: runID, createdAt: timestamp, updatedAt: timestamp)))

        case "assistant_message", "proposed_plan":
            let text = (item["text"] as? String) ?? (item["markdown"] as? String) ?? ""
            guard !text.isEmpty, seenEntryIDs.insert(id).inserted else { return }
            let msg = messageByID[id] ?? ThreadMessageItem(
                id: id, role: .assistant, authorLabel: bodyType == "proposed_plan" ? "Plan" : "GOAT",
                body: text, timestampLabel: "Now", isStreaming: (item["streaming"] as? Bool) ?? false
            )
            entries.append(.message(ThreadFeedMessage(
                item: msg,
                runID: runID,
                phase: bodyType == "proposed_plan" ? .finalAnswer : nil,
                createdAt: timestamp,
                updatedAt: timestamp
            )))

        case "reasoning":
            let text = (item["text"] as? String) ?? (item["summary"] as? String) ?? ""
            guard seenEntryIDs.insert(id).inserted else { return }
            entries.append(.activity(ThreadFeedActivity(
                id: id, createdAt: timestamp, runID: runID,
                kind: .reasoning, lifecycle: .completed, action: .other,
                label: "Thought", detail: text.isEmpty ? nil : text
            )))

        case "command_execution":
            let cmd = (item["input"] as? String) ?? (item["command"] as? String) ?? ""
            let out = (item["output"] as? String) ?? ""
            let exitCode = item["exitCode"] as? Int
            let failed = (exitCode ?? 0) != 0 || ((item["status"] as? String)?.lowercased() == "failed")
            guard seenEntryIDs.insert(id).inserted else { return }
            let shortCmd = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
            let label = shortCmd.isEmpty ? "Ran a command" : "Ran \(String(shortCmd.prefix(48)))"
            entries.append(.activity(ThreadFeedActivity(
                id: id, createdAt: timestamp, runID: runID,
                kind: .commandExecution, lifecycle: failed ? .failed : .completed, action: .command,
                label: label, liveLabel: shortCmd.isEmpty ? "Running command" : "Running \(String(shortCmd.prefix(48)))",
                callText: shortCmd.isEmpty ? nil : shortCmd,
                detail: out.isEmpty ? nil : out,
                exitCode: exitCode,
                indicatesFailure: failed
            )))

        case "file_change":
            let files = (item["files"] as? [String])
                ?? ((item["changes"] as? [[String: Any]])?.compactMap { $0["path"] as? String } ?? [])
            guard seenEntryIDs.insert(id).inserted else { return }
            let label = files.isEmpty ? "Edited files" : "Changed \(files.count) file\(files.count == 1 ? "" : "s")"
            entries.append(.activity(ThreadFeedActivity(
                id: id, createdAt: timestamp, runID: runID,
                kind: .fileChange, lifecycle: .completed, action: .edit,
                label: label, changedFiles: files
            )))

        case "file_search", "web_search":
            let query = (item["query"] as? String) ?? (item["pattern"] as? String) ?? ""
            guard seenEntryIDs.insert(id).inserted else { return }
            let isWeb = bodyType == "web_search"
            entries.append(.activity(ThreadFeedActivity(
                id: id, createdAt: timestamp, runID: runID,
                kind: isWeb ? .webSearch : .fileSearch, lifecycle: .completed,
                action: isWeb ? .search : .codeSearch,
                label: query.isEmpty ? "Searched" : "Searched \(String(query.prefix(40)))",
                callText: query.isEmpty ? nil : query
            )))

        case "approval_request":
            let reqID = (item["requestId"] as? String) ?? id
            let actID = "activity-approval-\(reqID)"
            guard seenEntryIDs.insert(actID).inserted else { return }
            let prompt = (item["prompt"] as? String) ?? (item["reason"] as? String)
            entries.append(.activity(ThreadFeedActivity(
                id: actID, createdAt: timestamp, runID: runID,
                kind: .approvalRequest, lifecycle: .completed, action: .other,
                label: "Approval requested", detail: prompt
            )))

        case "dynamic_tool", "tool_call":
            let name = (item["toolName"] as? String) ?? (item["name"] as? String) ?? "tool"
            let out = (item["output"] as? String) ?? (item["result"] as? String)
            guard seenEntryIDs.insert(id).inserted else { return }
            entries.append(.activity(ThreadFeedActivity(
                id: id, createdAt: timestamp, runID: runID,
                kind: .dynamicTool, lifecycle: .completed, action: .other,
                label: "Used \(name)", detail: out
            )))

        default:
            break
        }
    }

    static func parseEntryDate(_ entry: [String: Any]) -> Date? {
        for key in ["at", "createdAt", "updatedAt", "timestamp"] {
            if let str = entry[key] as? String, let ms = LiveGoatCoreClientFrames.parseRFC3339Ms(str) {
                return Date(timeIntervalSince1970: Double(ms) / 1000.0)
            }
            if let ms = LiveGoatCoreClientProjections.uint64Value(entry[key]), ms > 0 {
                return Date(timeIntervalSince1970: Double(ms) / 1000.0)
            }
        }
        if let ms = LiveGoatCoreClientProjections.uint64Value(entry["createdAtMs"]), ms > 0 {
            return Date(timeIntervalSince1970: Double(ms) / 1000.0)
        }
        return nil
    }
}
