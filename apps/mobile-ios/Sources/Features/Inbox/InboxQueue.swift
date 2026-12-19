import Foundation

/// The order the Inbox lists requests in.
public func inboxOrderedQueue(_ items: [InboxDecisionItem]) -> [InboxDecisionItem] {
    items
}

/// The thread a request belongs to, as its row names it.
public func inboxThreadLabel(for item: InboxDecisionItem, threads: [ThreadSummary]) -> String {
    item.threadTitle ?? "GOAT"
}

/// Whether a question card's options, custom answer and Submit answers are off: paused, this connection cannot
/// answer, or the answer is being sent (RN `disabled={!canOperateThread || paused}` with `respondingUserInputId`,
/// InboxTabScreen.tsx:1161-1168,1185-1191,1510-1539; PendingUserInputBody.tsx:110-114).
public func inboxQuestionControlsDisabled(item: InboxDecisionItem, inFlight: Bool) -> Bool {
    !item.canOperate || item.isPaused || inFlight
}
