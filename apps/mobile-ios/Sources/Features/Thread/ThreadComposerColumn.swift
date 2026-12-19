import SwiftUI

/// The thread screen's column: the feed, the pending approval and question cards, and the composer, top to bottom.
struct ThreadComposerColumn<Feed: View, Pending: View, Composer: View>: View {
    @ViewBuilder let feed: () -> Feed
    @ViewBuilder let pending: () -> Pending
    @ViewBuilder let composer: () -> Composer

    var body: some View {
        VStack(spacing: 0) {
            feed()
            pending()
            composer()
        }
    }
}
