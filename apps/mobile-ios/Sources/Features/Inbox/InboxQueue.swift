import Foundation

/// The order the Inbox lists requests in.
public func inboxOrderedQueue(_ items: [InboxDecisionItem]) -> [InboxDecisionItem] {
    items
}

/// The thread a request belongs to, as its row names it.
public func inboxThreadLabel(for item: InboxDecisionItem, threads: [ThreadSummary]) -> String {
    item.threadTitle ?? "GOAT"
}

/// Whether a question card's options, custom answer and Submit answers are off.
public func inboxQuestionControlsDisabled(item: InboxDecisionItem, inFlight: Bool) -> Bool {
    !item.canOperate || item.isPaused
}
