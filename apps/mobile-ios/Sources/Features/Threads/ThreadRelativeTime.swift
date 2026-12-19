import Foundation

/// RN `relativeTime` (`apps/mobile/src/lib/time.ts:13-30`): "<1m", then whole minutes, hours and days. An unknown or
/// future time reads "<1m".
public enum ThreadRelativeTime {
    public static func label(since date: Date?, now: Date) -> String {
        guard let date else { return "<1m" }
        let seconds = max(0, Int(now.timeIntervalSince(date).rounded(.down)))
        if seconds < 60 { return "<1m" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h" }
        return "\(hours / 24)d"
    }
}
