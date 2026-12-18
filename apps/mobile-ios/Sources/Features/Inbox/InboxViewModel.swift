import Foundation
import Observation

/// Presentation ViewModel for GOAT 1-style Priority Inbox (`Needs You`, `Running`, `Unread Done`, `Snoozed`)
/// enforcing verified biometric authorization for protected approvals.
@Observable
@MainActor
public final class InboxViewModel {
    public var filterSelection: InboxFilterSelection = .allBuckets
    public var viewMode: InboxViewMode = .grouped
    public var kindFilter: InboxKindFilter = .all
    public var selectedMachineID: String?
    public var focusIndex: Int = 0
    public var inlineAnswerDrafts: [String: String] = [:]
    public private(set) var inFlightItemIDs: Set<String> = []
    public private(set) var actionErrorMessage: String?

    public init() {}

    /// Resolves an inbox item's exact canonical machine ID without substring conflation:
    /// 1) Exact linked thread's `machineID` in `snapshot.threads` (canonicalized against `snapshot.machines`).
    /// 2) Exact segment match (`sourceLabel` split by `" · "`) against `machine.id` or `machine.name`.
    public func resolvedMachineID(
        for item: InboxDecisionItem,
        in snapshot: WorkspaceSnapshot?
    ) -> String? {
        let machines = snapshot?.machines ?? []
        let threads = snapshot?.threads ?? []

        func canonicalID(for raw: String) -> String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let byID = machines.first(where: { $0.id == trimmed }) {
                return byID.id
            }
            if let byName = machines.first(where: { $0.name == trimmed }) {
                return byName.id
            }
            return trimmed
        }

        if let linked = threads.first(where: { $0.id == item.threadID }), !linked.machineID.isEmpty {
            return canonicalID(for: linked.machineID)
        }

        let segments = item.sourceLabel
            .components(separatedBy: "·")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        for segment in segments {
            if let byID = machines.first(where: { $0.id == segment }) {
                return byID.id
            }
            if let byName = machines.first(where: { $0.name == segment }) {
                return byName.id
            }
        }
        return segments.last
    }

    public func matchesMachineAndKind(
        _ item: InboxDecisionItem,
        in snapshot: WorkspaceSnapshot? = nil
    ) -> Bool {
        if let selectedMachineID, !selectedMachineID.isEmpty {
            guard resolvedMachineID(for: item, in: snapshot) == selectedMachineID else {
                return false
            }
        }
        return kindFilter.matches(item.kind)
    }

    public func filteredItems(
        from items: [InboxDecisionItem],
        in snapshot: WorkspaceSnapshot? = nil
    ) -> [InboxDecisionItem] {
        items.filter { item in
            guard matchesMachineAndKind(item, in: snapshot) else { return false }
            switch filterSelection {
            case .allBuckets:
                return true
            case .bucket(let bucket):
                return item.bucket == bucket
            }
        }
    }

    public func sections(
        from items: [InboxDecisionItem],
        in snapshot: WorkspaceSnapshot? = nil
    ) -> [InboxBucketSection] {
        let base = items.filter { matchesMachineAndKind($0, in: snapshot) }
        let orderedBuckets: [InboxPriorityBucket]
        switch filterSelection {
        case .allBuckets:
            orderedBuckets = [.needsYou, .running, .unreadDone, .snoozed]
        case .bucket(let bucket):
            orderedBuckets = [bucket]
        }
        return orderedBuckets.compactMap { bucket in
            let matching = base.filter { $0.bucket == bucket }
            guard !matching.isEmpty else { return nil }
            return InboxBucketSection(bucket: bucket, items: matching)
        }
    }

    public func count(
        for bucket: InboxPriorityBucket,
        in items: [InboxDecisionItem],
        snapshot: WorkspaceSnapshot? = nil
    ) -> Int {
        items.filter { matchesMachineAndKind($0, in: snapshot) && $0.bucket == bucket }.count
    }

    public func count(
        for kind: InboxKindFilter,
        in items: [InboxDecisionItem],
        snapshot: WorkspaceSnapshot? = nil
    ) -> Int {
        items.filter { item in
            if let selectedMachineID, !selectedMachineID.isEmpty,
               resolvedMachineID(for: item, in: snapshot) != selectedMachineID {
                return false
            }
            return kind.matches(item.kind)
        }.count
    }

    public func focusedItem(
        in items: [InboxDecisionItem],
        snapshot: WorkspaceSnapshot? = nil
    ) -> (item: InboxDecisionItem, position: Int, total: Int)? {
        let ordered = sections(from: items, in: snapshot).flatMap(\.items)
        guard !ordered.isEmpty else { return nil }
        let safeIndex = focusIndex % ordered.count
        return (ordered[safeIndex], safeIndex + 1, ordered.count)
    }

    public func advanceFocus(
        in items: [InboxDecisionItem],
        snapshot: WorkspaceSnapshot? = nil
    ) {
        let total = sections(from: items, in: snapshot).flatMap(\.items).count
        guard total > 1 else { return }
        focusIndex = (focusIndex + 1) % total
    }

    public func clearFilters() {
        filterSelection = .allBuckets
        kindFilter = .all
        selectedMachineID = nil
        focusIndex = 0
    }

    public func unreadCount(in items: [InboxDecisionItem]) -> Int {
        items.filter(\.isUnread).count
    }

    public func draftAnswer(for itemID: String) -> String {
        inlineAnswerDrafts[itemID] ?? ""
    }

    public func setDraftAnswer(_ text: String, for itemID: String) {
        inlineAnswerDrafts[itemID] = text
    }

    /// Resolves an approval decision. Requires full `InboxDecisionItem` metadata (never accepts bare IDs)
    /// so biometric-protected decisions always enforce verified biometric authorization AND re-verify
    /// live decision identity before dispatching (preventing stale approvals after concurrent denial/changes).
    public func resolve(
        item: InboxDecisionItem,
        action: InboxDecisionAction,
        using client: any GoatCoreClientProtocol,
        authorizer: any BiometricApprovalAuthorizer = FailClosedBiometricAuthorizer()
    ) async -> Bool {
        await performItemAction(itemID: item.id) {
            if action == .approve && item.requiresBiometricApproval {
                let authOutcome = await authorizer.authorizeApproval(
                    reason: "Authenticate to approve: \(item.title)"
                )
                switch authOutcome {
                case .authorized:
                    break
                case .cancelled:
                    throw GoatCoreError.rpcFailure(message: "Biometric approval cancelled.")
                case .denied(let reason), .unavailable(let reason):
                    throw GoatCoreError.rpcFailure(message: reason)
                }

                // Revalidate against live snapshot after biometric prompt so a concurrent denial or
                // state change cannot be overwritten with Approved.
                let latestSnapshot = try await client.loadWorkspaceSnapshot()
                guard let latest = latestSnapshot.inboxItems.first(where: { $0.id == item.id }),
                      latest == item else {
                    throw GoatCoreError.rpcFailure(
                        message: "Decision \(item.id) changed or was already resolved before approval completed."
                    )
                }
            }
            try await client.resolveDecision(decisionID: item.id, action: action)
        }
    }

    public func submitAnswer(
        itemID: String,
        answer: String? = nil,
        using client: any GoatCoreClientProtocol
    ) async -> Bool {
        let resolved = (answer ?? inlineAnswerDrafts[itemID] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolved.isEmpty else {
            actionErrorMessage = "Enter or choose an answer before submitting."
            return false
        }
        let ok = await performItemAction(itemID: itemID) {
            try await client.answerDecision(decisionID: itemID, answer: resolved)
        }
        if ok {
            inlineAnswerDrafts.removeValue(forKey: itemID)
        }
        return ok
    }

    public func snooze(
        itemID: String,
        durationLabel: String = "1h",
        using client: any GoatCoreClientProtocol
    ) async -> Bool {
        await performItemAction(itemID: itemID) {
            try await client.snoozeInboxItem(itemID: itemID, durationLabel: durationLabel)
        }
    }

    public func unsnooze(
        itemID: String,
        using client: any GoatCoreClientProtocol
    ) async -> Bool {
        await performItemAction(itemID: itemID) {
            try await client.unsnoozeInboxItem(itemID: itemID)
        }
    }

    public func markRead(
        itemID: String,
        using client: any GoatCoreClientProtocol
    ) async -> Bool {
        await performItemAction(itemID: itemID) {
            try await client.markInboxItemRead(itemID: itemID)
        }
    }

    public func markAllRead(using client: any GoatCoreClientProtocol) async -> Bool {
        actionErrorMessage = nil
        do {
            try await client.markAllInboxRead()
            return true
        } catch {
            actionErrorMessage = error.localizedDescription
            return false
        }
    }

    private func performItemAction(itemID: String, operation: () async throws -> Void) async -> Bool {
        guard !inFlightItemIDs.contains(itemID) else { return false }
        inFlightItemIDs.insert(itemID)
        actionErrorMessage = nil
        defer { inFlightItemIDs.remove(itemID) }

        do {
            try await operation()
            return true
        } catch {
            actionErrorMessage = error.localizedDescription
            return false
        }
    }
}
