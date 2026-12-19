import Foundation
import Observation
#if os(iOS)
import UIKit
#endif

/// Inbox presentation for RN `InboxTabScreen.tsx`: kind filters, one open row, staged approval undo.
@Observable
@MainActor
public final class InboxViewModel {
    public var viewMode: InboxViewMode = .grouped
    public var kindFilter: InboxKindFilter = .all
    public var selectedMachineID: String?
    public var focusIndex: Int = 0
    /// The one open row. A secret form that closes drops what was typed into it: RN unmounts the card with the
    /// row (InboxTabScreen.tsx:1359-1586), and SecretRequestCard keeps its fields in component state.
    public var expandedItemID: String? {
        didSet {
            if let previous = oldValue, previous != expandedItemID {
                clearSecretDrafts(itemID: previous)
            }
        }
    }
    public var decisionOptionIDs: [String: String] = [:]
    public var questionSelections: [String: Set<String>] = [:]
    public var customAnswers: [String: String] = [:]
    public var secretValues: [String: String] = [:]
    public var secretUsernames: [String: String] = [:]
    public var secretPasswords: [String: String] = [:]
    public var secretAuthenticators: [String: String] = [:]
    /// Card field drafts keyed by item id, then RN CARD_FIELDS id.
    public var secretCardFields: [String: [String: String]] = [:]
    /// The one record of "this card is busy": the item id and the token of the send that holds it. Every continuation a
    /// send starts (its success, refusal or failure, each beat, each reload a beat starts) carries that token and does
    /// nothing unless the record still holds it, so nothing an earlier send left running can touch a later one (RN
    /// runResponse checks the same submission, useDecisionInbox.ts:295-305).
    private var holds: [String: UUID] = [:]
    public var inFlightItemIDs: Set<String> { Set(holds.keys) }
    public private(set) var actionErrorMessage: String?
    public private(set) var itemErrors: [String: String] = [:]

    public let staged: InboxStagedApprovals
    /// Times the queue reloads again while an accepted request is still listed (see `holdUntilConfirmed`).
    public static let confirmReloads = 3
    private let scheduler: any InboxUndoScheduling

    public init(scheduler: any InboxUndoScheduling = TaskInboxUndoScheduler()) {
        self.scheduler = scheduler
        staged = InboxStagedApprovals(scheduler: scheduler)
    }

    public enum InboxThreadOpenResolution: Sendable, Equatable {
        case resolved(threadID: String, machineID: String?)
    }

    /// The thread a request opens, on the request's own machine (RN opens `item.ref`).
    public func resolveThreadOpen(
        for item: InboxDecisionItem,
        in snapshot: WorkspaceSnapshot?
    ) -> InboxThreadOpenResolution {
        .resolved(threadID: item.threadID, machineID: item.machineID)
    }

    public func reportActionError(_ message: String) {
        actionErrorMessage = message
    }

    /// The machine a request belongs to: always its own machine id (L8-10). The snapshot is not consulted, so a thread
    /// id shared by two hosts or two machines with one name never move a request.
    public func resolvedMachineID(
        for item: InboxDecisionItem,
        in snapshot: WorkspaceSnapshot?
    ) -> String? {
        item.machineID
    }

    public func filteredItems(
        from items: [InboxDecisionItem],
        in snapshot: WorkspaceSnapshot? = nil
    ) -> [InboxDecisionItem] {
        items.filter { matchesMachineAndKind($0, in: snapshot) }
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

    /// The Focus item walks the whole queue, and its position and total count the whole queue, not the filtered
    /// rows (RN `current`, `position` and `queue.length`, InboxTabScreen.tsx:1086-1088,1209-1215). The view shows it
    /// only when it matches the filters (`currentMatchesFilters`, :773-778).
    /// The first request at or after the focus position that the filters show, so Focus never goes blank while
    /// filtered requests remain. Position and total count the whole queue.
    public func focusedItem(
        in queue: [InboxDecisionItem],
        matching shows: (InboxDecisionItem) -> Bool = { _ in true }
    ) -> (item: InboxDecisionItem, position: Int, total: Int)? {
        guard !queue.isEmpty else { return nil }
        for offset in 0..<queue.count {
            let index = (focusIndex + offset) % queue.count
            if shows(queue[index]) {
                return (queue[index], index + 1, queue.count)
            }
        }
        return nil
    }

    /// RN `skip`: Next moves past the request on screen to the following one the filters show.
    public func advanceFocus(
        in queue: [InboxDecisionItem],
        matching shows: (InboxDecisionItem) -> Bool = { _ in true }
    ) {
        guard !queue.isEmpty else { return }
        let current = focusedItem(in: queue, matching: shows)?.position ?? focusIndex + 1
        let previousID = focusedItem(in: queue, matching: shows)?.item.id
        focusIndex = current % queue.count
        if let previousID { clearSecretDrafts(itemID: previousID) }
    }

    /// RN unmounts the inbox body when it is hidden (InboxTabScreen.tsx:392-404): staged decisions commit and
    /// anything typed into a secret form is dropped.
    public func inboxHidden() async {
        for itemID in Set(secretValues.keys).union(secretUsernames.keys).union(secretPasswords.keys)
            .union(secretAuthenticators.keys).union(secretCardFields.keys) {
            clearSecretDrafts(itemID: itemID)
        }
        await flushStaged()
    }

    /// Question drafts belong to one request (RN keeps drafts for the current request, PendingUserInputBody.tsx:123-125),
    /// so two requests that reuse a question id never share an answer.
    public static func draftKey(itemID: String, questionID: String) -> String {
        itemID + "\u{1F}" + questionID
    }

    /// RN `secretRequestAnswerInput` validity for Save securely (SecretRequestCard.tsx:288-304).
    public func canSaveSecret(_ item: InboxDecisionItem) -> Bool {
        func filled(_ value: String?) -> Bool {
            !(value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        switch item.secret?.requestKind {
        case .login:
            return filled(secretUsernames[item.id]) && filled(secretPasswords[item.id])
        case .card:
            return Self.cardIsValid(secretCardFields[item.id] ?? [:])
        default:
            return filled(secretValues[item.id])
        }
    }

    /// RN `normalizeCardDetails` (packages/contracts/src/secretRequest.ts:16-27): 12-19 digits once spaces and
    /// dashes are removed, month 1-12, a 2- or 4-digit year, a 3- or 4-digit CVC and a name.
    public static func cardIsValid(_ card: [String: String]) -> Bool {
        func matches(_ value: String?, _ pattern: String) -> Bool {
            guard let value else { return false }
            return value.range(of: pattern, options: .regularExpression) != nil
        }
        let number = (card["number"] ?? "").replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
        return matches(number, "^[0-9]{12,19}$")
            && matches(card["expiryMonth"], "^(0?[1-9]|1[0-2])$")
            && matches(card["expiryYear"], "^([0-9]{2}|[0-9]{4})$")
            && matches(card["cvc"], "^[0-9]{3,4}$")
            && matches(card["name"], "\\S")
    }

    public func clearFilters() {
        kindFilter = .all
        selectedMachineID = nil
        focusIndex = 0
    }

    public func toggleRow(_ id: String) {
        expandedItemID = expandedItemID == id ? nil : id
    }

    public var stagedUndoLabels: [String: String] { staged.undoLabels }

    public func stageApproval(
        item: InboxDecisionItem,
        action: InboxDecisionAction,
        queue: [InboxDecisionItem],
        client: any GoatCoreClientProtocol,
        onCommitted: @escaping @MainActor () async -> Void = {}
    ) {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        staged.stage(item: item, action: action, queue: queue) { [weak self, client] itemID, stagedAction in
            do {
                try await client.resolveDecision(decisionID: itemID, action: stagedAction)
                await onCommitted()
            } catch {
                self?.itemErrors[itemID] = error.localizedDescription
                self?.actionErrorMessage = error.localizedDescription
            }
        }
        expandedItemID = staged.expandedID
    }

    public func undoStaged(itemID: String) {
        staged.undo(itemID: itemID)
        expandedItemID = staged.expandedID
    }

    /// Focus view approvals answer at once (RN `PendingApprovalCard` respond, `InboxTabScreen.tsx:1143-1149`);
    /// only the grouped accordion stages with undo.
    public func respondApprovalNow(
        item: InboxDecisionItem,
        action: InboxDecisionAction,
        client: any GoatCoreClientProtocol,
        onAccepted: @escaping @MainActor () async -> Void = {}
    ) async -> Bool {
        await perform(itemID: item.id, holdingWith: onAccepted) {
            try await client.resolveDecision(decisionID: item.id, action: action)
        }
    }

    public func flushStaged() async {
        await staged.flush()
    }

    public func submitDecision(
        item: InboxDecisionItem,
        using client: any GoatCoreClientProtocol,
        onAccepted: @escaping @MainActor () async -> Void = {}
    ) async -> Bool {
        let optionID = decisionOptionIDs[item.id] ?? item.decision?.recommendedOptionID
        guard let optionID, !optionID.isEmpty else {
            itemErrors[item.id] = "Choose an option before submitting."
            return false
        }
        return await perform(itemID: item.id, holdingWith: onAccepted) {
            try await client.answerDecision(decisionID: item.id, answer: optionID)
        }
    }

    public func submitAnswers(
        item: InboxDecisionItem,
        routes: InboxRoutes,
        onAnswered: @escaping @MainActor () async -> Void = {}
    ) async -> Bool {
        guard let answers = inboxAnswerPayload(for: item, selections: questionSelections, customAnswers: customAnswers) else {
            itemErrors[item.id] = "Choose or type an answer before submitting."
            return false
        }
        guard let answerUserInput = routes.answerUserInput else { return false }
        // RN keeps the card on "Waiting for thread update…" until the projection drops the answered request
        // (useDecisionInbox.ts:385-420), so the queue reloads before the request leaves flight.
        // The drafts clear only while this send still owns the card, so a late answer never clears a later draft.
        return await perform(itemID: item.id, holdingWith: onAnswered, whenAccepted: { [weak self] in
            guard let self else { return }
            for question in item.questions {
                let key = Self.draftKey(itemID: item.id, questionID: question.id)
                self.questionSelections[key] = nil
                self.customAnswers[key] = nil
            }
        }) {
            try await answerUserInput(item.id, answers)
        }
    }

    public func submitSecret(
        item: InboxDecisionItem,
        routes: InboxRoutes,
        declined: Bool
    ) async -> Bool {
        let submission = InboxSecretSubmission(
            value: secretValues[item.id],
            username: secretUsernames[item.id],
            password: secretPasswords[item.id],
            authenticatorKey: secretAuthenticators[item.id],
            card: secretCardFields[item.id] ?? [:],
            declined: declined
        )
        guard let answerSecretRequest = routes.answerSecretRequest else { return false }
        let sent = await perform(itemID: item.id) {
            try await answerSecretRequest(item.id, submission)
        }
        if sent {
            // RN clears every field once the reply is sent (SecretRequestCard.tsx:142-147).
            clearSecretDrafts(itemID: item.id)
        }
        return sent
    }

    /// Drops every secret draft for one request.
    public func clearSecretDrafts(itemID: String) {
        secretValues[itemID] = nil
        secretUsernames[itemID] = nil
        secretPasswords[itemID] = nil
        secretAuthenticators[itemID] = nil
        secretCardFields[itemID] = nil
    }

    public func respondHandoff(
        item: InboxDecisionItem,
        response: InboxHandoffResponse,
        routes: InboxRoutes
    ) async -> Bool {
        guard let respondHandoff = routes.respondHandoff else { return false }
        return await perform(itemID: item.id) {
            try await respondHandoff(item.id, response)
        }
    }

    /// RN `runResponse` (useDecisionInbox.ts:284-321): an accepted approval, answer or decision keeps its card busy
    /// until the request leaves the queue (`releaseRemoved`, :229-235), so it cannot be sent twice. A failure frees it
    /// and, for those requests, reloads the queue: RN frees a request settled elsewhere and its projection drops it.
    private func perform(
        itemID: String,
        holdingWith reload: (@MainActor () async -> Void)? = nil,
        whenAccepted: (@MainActor () -> Void)? = nil,
        operation: () async throws -> Void
    ) async -> Bool {
        guard holds[itemID] == nil else { return false }
        let token = UUID()
        holds[itemID] = token
        itemErrors[itemID] = nil
        do {
            try await operation()
            // The request may have left the queue meanwhile; a later send of it then owns the card.
            guard holds[itemID] == token else { return true }
            whenAccepted?()
            if let reload {
                holdUntilConfirmed(itemID: itemID, token: token, reload: reload)
            } else {
                holds[itemID] = nil
            }
            return true
        } catch {
            guard holds[itemID] == token else { return false }
            holds[itemID] = nil
            itemErrors[itemID] = error.localizedDescription
            actionErrorMessage = error.localizedDescription
            if let reload { startReload(reload) }
            return false
        }
    }

    /// Frees every request that has left the queue (RN `isDecisionItemRemoved`, useDecisionInbox.ts:229-235). Removing
    /// the record turns every continuation of its send into a no-op; a later listing of the same id starts clean.
    public func releaseRemoved(keeping queueIDs: Set<String>) {
        holds = holds.filter { queueIDs.contains($0.key) }
    }

    /// The reload started last for an accepted or refused request; reloads run on their own so a slow one never
    /// holds up the countdown below.
    public private(set) var pendingReload: Task<Void, Never>?

    private func startReload(_ reload: @escaping @MainActor () async -> Void) {
        pendingReload = Task { await reload() }
    }

    /// RN's queue follows a live projection, so an accepted request leaves it on its own. This client has no workspace
    /// event stream, so the queue reloads now and `confirmReloads` more times on the scheduler's beat while the
    /// request is still listed; one beat after the last reload the hold ends whether or not any reload returned, and a
    /// second answer meets the host's own check that the request is still open.
    private func holdUntilConfirmed(itemID: String, token: UUID, reload: @escaping @MainActor () async -> Void) {
        startReload(reload)
        scheduleConfirmBeat(itemID: itemID, token: token, remaining: Self.confirmReloads, reload: reload)
    }

    private func scheduleConfirmBeat(
        itemID: String,
        token: UUID,
        remaining: Int,
        reload: @escaping @MainActor () async -> Void
    ) {
        scheduler.schedule(token: UUID()) { [weak self] in
            guard let self, self.holds[itemID] == token else { return }
            guard remaining > 0 else {
                self.holds[itemID] = nil
                return
            }
            self.scheduleConfirmBeat(itemID: itemID, token: token, remaining: remaining - 1, reload: reload)
            self.startReload(reload)
        }
    }
}

