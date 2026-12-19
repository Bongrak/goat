import Foundation

/// The row's spoken label and title weight, kept apart from the view so tests can read them.
enum ThreadRowVoiceOver {
    /// The status the row shows and speaks.
    static func status(_ row: ThreadListRowModel) -> ThreadListStatus {
        row.thread.status
    }

    /// Whether the title is drawn bold as unread.
    static func isUnread(_ row: ThreadListRowModel) -> Bool {
        row.thread.unreadCount > 0
    }

    /// The row's VoiceOver label. `timeLabel` is the relative time, or the wake label of a snoozed row.
    static func label(_ row: ThreadListRowModel, timeLabel: String) -> String {
        let thread = row.thread
        var parts = [thread.title, thread.rowProjectLabel ?? "", thread.machineName]
        if let status = ThreadRowStatusPresentation.presentation(for: status(row)) { parts.append(status.label) }
        if row.pinned { parts.append("Pinned") }
        if isUnread(row) { parts.append("Unread") }
        parts.append(timeLabel)
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
