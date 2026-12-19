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
        entries.map { entry in
            let names = entry.attachments.map(\.fileName)
            let text = names.isEmpty ? entry.text : entry.text + "\n\nAttachments: " + names.joined(separator: ", ")
            return ThreadQueuedMessageRow(id: entry.id, entry: entry, bubbleText: text)
        }
    }
}

/// The messages waiting in the outbox, at the end of the thread above the pending cards, as user bubbles with
/// RN's queued footer (status, wait reason, Retry).
struct ThreadQueuedMessagesView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable var viewModel: ThreadDetailViewModel

    var body: some View {
        let rows = ThreadQueuedMessages.rows(for: viewModel.outboxEntries)
        if !rows.isEmpty {
            VStack(alignment: .trailing, spacing: 12) {
                ForEach(rows) { row in
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(row.bubbleText)
                            .font(ThreadRNFeedStyle.bodyFont)
                            .foregroundStyle(palette.foreground.color)
                            .padding(.horizontal, ThreadRNFeedStyle.userBubbleHorizontalPadding)
                            .padding(.vertical, ThreadRNFeedStyle.userBubbleVerticalPadding)
                            .background(
                                ThreadRNFeedStyle.userBubble(for: palette).color,
                                in: RoundedRectangle(cornerRadius: ThreadRNFeedStyle.userBubbleCornerRadius, style: .continuous)
                            )
                            .frame(maxWidth: ThreadRNFeedStyle.userBubbleFallbackMaxWidth, alignment: .trailing)
                        QueuedMessageStatusView(entry: row.entry) {
                            Task { await viewModel.retryOutboxEntry(id: row.id) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
            .padding(.vertical, 8)
        }
    }
}
