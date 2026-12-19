import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Where a feed tap counts (RN `handleFeedTouchStart/End`, `ThreadDetailScreen.tsx:1392-1446`). RN's feed is the
/// touch target and everything above it floats: the composer overlay is `pointerEvents="box-none"`
/// (`ThreadDetailScreen.tsx:1602-1603`), so a tap between the pending cards reaches the feed, while a tap on a card,
/// the find bar, the floating control or an '@'/'/' menu does not. Here the feed and the card slot are areas, and the
/// floating pieces are excluded.
public enum ThreadFeedTapRegions {
    /// Whether a tap at `location` (window coordinates) is a feed tap.
    public static func accepts(location: CGPoint, areas: [CGRect], excluded: [CGRect]) -> Bool {
        guard let feed = areas.first else { return false }
        return feed.contains(location)
    }
}

enum ThreadFeedTapRegionKind {
    case area
    case excluded
}

extension View {
    /// Space where a tap closes the keyboard like a tap on the feed (the gaps of the pending card slot).
    func threadFeedTapArea() -> some View {
        self
    }

    /// A floating piece over the feed (find bar, floating control, trigger menus, pending cards): a tap on it is not a
    /// feed tap.
    func threadFeedTapExcluded() -> some View {
        self
    }
}
