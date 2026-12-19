import SwiftUI

/// RN `derivePendingUserInputMaxHeight` (`pendingUserInputLayout.ts:1-28`): the pending approval and question cards
/// get at most 560 pt and at least 160 pt of the height left after keyboard, header and composer, less a 12 pt gap,
/// and scroll inside that (`ThreadDetailScreen.tsx:1030-1046, 1689, 1834`).
enum ThreadPendingRequestsLayout {
    static let maxHeight: CGFloat = 560
    static let minHeight: CGFloat = 160
    static let verticalGap: CGFloat = 12

    /// `available` is the column's height, which the safe area has already cut by the keyboard and the header.
    static func rnMaxHeight(available: CGFloat, composerHeight: CGFloat) -> CGFloat {
        min(maxHeight, max(minHeight, available - max(0, composerHeight) - verticalGap))
    }

    /// RN's cap, never taller than the room above the composer. RN floats its composer over the cards; here they
    /// share one column, so the 160 pt floor must not push the composer under the keyboard on a short screen.
    static func cap(available: CGFloat, composerHeight: CGFloat, topReserve: CGFloat = 0) -> CGFloat {
        min(rnMaxHeight(available: available, composerHeight: composerHeight), max(0, available - max(0, composerHeight)))
    }
}

/// RN `composerSlotHidden` (`ThreadDetailScreen.tsx:944-947`): whether the thread screen draws its composer.
enum ThreadComposerSlot {
    static func isHidden(messages: [ThreadMessageItem]) -> Bool {
        false
    }
}

/// The thread screen's column: the feed, the pending approval and question cards, and the composer, top to bottom.
/// The composer keeps its own height, the cards scroll inside `ThreadPendingRequestsLayout.cap`, the feed takes the rest.
/// The cap is taken from the height the column is offered, never from the column's own size: when the composer grows
/// after the cards were sized (an '@' or '/' menu opening), the stack briefly overflows, and measuring that overflow
/// would keep the cards' slot as tall as before and push the composer under the keyboard.
struct ThreadComposerColumn<Feed: View, Pending: View, Composer: View>: View {
    @ViewBuilder let feed: () -> Feed
    @ViewBuilder let pending: () -> Pending
    @ViewBuilder let composer: () -> Composer

    @State private var composerHeight: CGFloat = 0
    @State private var pendingContentHeight: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                feed()
                    .frame(maxHeight: .infinity)
                ScrollView(.vertical) {
                    VStack(spacing: 0) { pending() }
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pendingContentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                // RN's cards float over the feed, so a tap between them is a feed tap (pointerEvents box-none).
                .threadFeedTapArea()
                .frame(height: min(
                    pendingContentHeight,
                    ThreadPendingRequestsLayout.cap(available: proxy.size.height, composerHeight: composerHeight)
                ))
                VStack(spacing: 0) { composer() }
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { composerHeight = $0 }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
    }
}
