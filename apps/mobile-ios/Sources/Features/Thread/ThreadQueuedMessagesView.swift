import SwiftUI

/// One queued message as the feed shows it (RN renderMessageEntry.tsx:550-551, 584-585): the text as a user bubble,
/// then "Pending" or its time, the wait reason and Retry.
public struct ThreadQueuedMessageRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let entry: OutboxMessageEntry
    public let bubbleText: String
}

public enum ThreadQueuedMessages {
    public static func rows(for entries: [OutboxMessageEntry]) -> [ThreadQueuedMessageRow] {
        []
    }
}
