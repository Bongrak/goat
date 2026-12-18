import CoreGraphics
import Foundation

// Native port of the GOAT 2 remote browser live view (origin/goat2 apps/mobile/src/features/browser/**).
// Pure value types and helpers: coordinate mapping (liveViewCoords.ts), address parsing (liveViewAddress.ts +
// packages/shared/src/preview.ts), the goat2.liveViewInput wire events (crates/goat2-contracts preview_frames.rs),
// the touch interpreter (preview-stream.browser.ts), status copy (liveViewStatus.ts) and diagnostics redaction.

// MARK: - Geometry

public struct RemoteBrowserRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// A point inside the drawn frame, each axis in 0...1.
public struct RemoteBrowserNormalizedPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// A point in the remote page's CSS viewport pixels (what goat2.liveViewInput carries).
public struct RemoteBrowserViewportPoint: Equatable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

public enum RemoteBrowserCoordinateMapper {
    /// The rectangle an aspect-fit (resizeMode "contain") frame occupies inside the container
    /// (liveViewCoords.ts containImageRect). Nil for an unusable container; the whole container when the
    /// media size is unknown.
    public static func contentRect(
        containerWidth: Double,
        containerHeight: Double,
        mediaWidth: Double?,
        mediaHeight: Double?
    ) -> RemoteBrowserRect? {
        guard containerWidth.isFinite, containerHeight.isFinite, containerWidth > 0, containerHeight > 0 else {
            return nil
        }
        guard let mediaWidth, let mediaHeight, mediaWidth.isFinite, mediaHeight.isFinite,
              mediaWidth > 0, mediaHeight > 0
        else {
            return RemoteBrowserRect(x: 0, y: 0, width: containerWidth, height: containerHeight)
        }
        let containerAspect = containerWidth / containerHeight
        let mediaAspect = mediaWidth / mediaHeight
        if mediaAspect > containerAspect {
            let renderedHeight = containerWidth / mediaAspect
            return RemoteBrowserRect(
                x: 0,
                y: (containerHeight - renderedHeight) / 2,
                width: containerWidth,
                height: renderedHeight
            )
        }
        let renderedWidth = containerHeight * mediaAspect
        return RemoteBrowserRect(
            x: (containerWidth - renderedWidth) / 2,
            y: 0,
            width: renderedWidth,
            height: containerHeight
        )
    }

    /// Clamps a container location into the drawn frame. Letterbox and pillarbox taps clamp to the nearest
    /// edge, as on RN.
    public static func normalizedPoint(
        locationX: Double,
        locationY: Double,
        in rect: RemoteBrowserRect
    ) -> RemoteBrowserNormalizedPoint? {
        guard locationX.isFinite, locationY.isFinite, rect.width > 0, rect.height > 0 else { return nil }
        return RemoteBrowserNormalizedPoint(
            x: min(1, max(0, (locationX - rect.x) / rect.width)),
            y: min(1, max(0, (locationY - rect.y) / rect.height))
        )
    }

    /// Scales a normalized point to viewport pixels with JavaScript Math.round (halves round up).
    public static func viewportPoint(
        _ point: RemoteBrowserNormalizedPoint,
        viewportWidth: Double,
        viewportHeight: Double
    ) -> RemoteBrowserViewportPoint? {
        guard viewportWidth.isFinite, viewportHeight.isFinite, viewportWidth > 0, viewportHeight > 0 else {
            return nil
        }
        return RemoteBrowserViewportPoint(
            x: Int(javaScriptRound(point.x * viewportWidth)),
            y: Int(javaScriptRound(point.y * viewportHeight))
        )
    }

    /// Port of mapLiveViewTouchToPoint: the frame decides the fitted rectangle (falling back to the viewport's
    /// aspect), the viewport decides the scale.
    public static func mapTouch(
        locationX: Double,
        locationY: Double,
        containerWidth: Double,
        containerHeight: Double,
        viewportWidth: Double,
        viewportHeight: Double,
        frameWidth: Double?,
        frameHeight: Double?
    ) -> RemoteBrowserViewportPoint? {
        guard locationX.isFinite, locationY.isFinite, viewportWidth > 0, viewportHeight > 0 else { return nil }
        let mediaWidth = (frameWidth ?? 0) > 0 ? frameWidth : viewportWidth
        let mediaHeight = (frameHeight ?? 0) > 0 ? frameHeight : viewportHeight
        guard let rect = contentRect(
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            mediaWidth: mediaWidth,
            mediaHeight: mediaHeight
        ),
            let normalized = normalizedPoint(locationX: locationX, locationY: locationY, in: rect)
        else {
            return nil
        }
        return viewportPoint(normalized, viewportWidth: viewportWidth, viewportHeight: viewportHeight)
    }

    /// Where a normalized agent cursor sits inside the container (liveViewCursorPosition), rounded to 0.01 pt.
    public static func overlayPosition(
        _ point: RemoteBrowserNormalizedPoint,
        containerWidth: Double,
        containerHeight: Double,
        frameWidth: Double?,
        frameHeight: Double?
    ) -> CGPoint? {
        guard let rect = contentRect(
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            mediaWidth: frameWidth,
            mediaHeight: frameHeight
        ) else {
            return nil
        }
        let fx = min(1, max(0, point.x))
        let fy = min(1, max(0, point.y))
        return CGPoint(
            x: javaScriptRound((rect.x + fx * rect.width) * 100) / 100,
            y: javaScriptRound((rect.y + fy * rect.height) * 100) / 100
        )
    }

    static func javaScriptRound(_ value: Double) -> Double {
        (value + 0.5).rounded(.down)
    }
}

// MARK: - Address

public enum RemoteBrowserAddressFailure: Error, Equatable, Sendable {
    case empty
    case unsupported
    case tooLong

    /// LiveViewAddressBar.tsx copy; an empty field shows nothing.
    public var message: String? {
        switch self {
        case .empty: nil
        case .unsupported: "Enter an http or https URL."
        case .tooLong: "This address is too long."
        }
    }
}

/// What the live view's address field sends (parseLiveViewAddress + normalizePreviewUrl): a bare host gets
/// https:// (http:// for loopback), every scheme other than http and https is refused, userinfo is dropped.
public enum RemoteBrowserAddress {
    /// The host refuses longer addresses (ScreenRelayUrl); counted in Unicode scalars like Array.from.
    public static let maxCharacters = 8192

    private static let knownNonWebSchemes: Set<String> = [
        "about:", "blob:", "chrome:", "data:", "file:", "ftp:", "javascript:", "mailto:",
        "sms:", "ssh:", "tel:", "view-source:", "ws:", "wss:",
    ]

    public static func parse(_ raw: String) -> Result<String, RemoteBrowserAddressFailure> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }
        if let scheme = leadingProtocol(trimmed), knownNonWebSchemes.contains(scheme) {
            return .failure(.unsupported)
        }
        let useHttp = matches(trimmed, #"^(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1?\])(?::|/|$)"#)
        let hasExplicitScheme = matches(trimmed, #"^[a-z][a-z\d+.-]*://"#)
        let candidate = hasExplicitScheme ? trimmed : "\(useHttp ? "http" : "https")://\(trimmed)"
        guard var components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.percentEncodedHost, !host.isEmpty
        else {
            return .failure(.unsupported)
        }
        let lowerHost = host.lowercased()
        let loopback = isLoopbackHost(lowerHost) || lowerHost.hasSuffix(".localhost")
        if !hasExplicitScheme, !useHttp, loopback {
            // Re-parse rather than swap the scheme so an explicit :443 survives as a non-default http port.
            guard let reparsed = URLComponents(string: "http://\(trimmed)") else { return .failure(.unsupported) }
            components = reparsed
        }
        guard let serialized = serialize(components) else { return .failure(.unsupported) }
        if serialized.unicodeScalars.count > maxCharacters { return .failure(.tooLong) }
        return .success(serialized)
    }

    private static func serialize(_ components: URLComponents) -> String? {
        guard let scheme = components.scheme?.lowercased(), let host = components.percentEncodedHost?.lowercased(),
              !host.isEmpty
        else {
            return nil
        }
        var result = "\(scheme)://\(host)"
        if let port = components.port, !(scheme == "http" && port == 80), !(scheme == "https" && port == 443) {
            result += ":\(port)"
        }
        let path = components.percentEncodedPath
        result += path.isEmpty ? "/" : path
        if let query = components.percentEncodedQuery { result += "?\(query)" }
        if let fragment = components.percentEncodedFragment { result += "#\(fragment)" }
        return result
    }

    private static func leadingProtocol(_ value: String) -> String? {
        guard let range = value.range(of: #"^[A-Za-z][A-Za-z\d+.-]*:"#, options: .regularExpression) else {
            return nil
        }
        return value[range].lowercased()
    }

    private static func matches(_ value: String, _ pattern: String) -> Bool {
        value.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func isLoopbackHost(_ host: String) -> Bool {
        if host == "localhost" || host == "[::1]" || host == "::1" { return true }
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        return octets.count == 4 && octets[0] == "127" && octets.allSatisfy { UInt8($0) != nil }
    }
}

// MARK: - Wire events (goat2.liveViewInput)

public enum RemoteBrowserMouseAction: String, Equatable, Sendable {
    case move, down, up
}

public enum RemoteBrowserMouseButton: String, Equatable, Sendable {
    case none, left, middle, right
}

public enum RemoteBrowserHistoryDirection: String, Equatable, Sendable {
    case back, forward
}

/// The goat2.liveViewInput events this screen sends (LiveViewInputEvent in preview_frames.rs).
public enum RemoteBrowserInputEvent: Equatable, Sendable {
    case mouse(
        action: RemoteBrowserMouseAction,
        x: Int,
        y: Int,
        button: RemoteBrowserMouseButton,
        buttons: Int,
        clickCount: Int,
        modifiers: Int
    )
    case wheel(x: Int, y: Int, deltaX: Int, deltaY: Int, modifiers: Int)
    case text(String)
    case history(RemoteBrowserHistoryDirection)
    case reload(ignoreCache: Bool?)

    /// Kind only: diagnostics never hold coordinates' targets or typed text.
    public var diagnosticLabel: String {
        switch self {
        case let .mouse(action, _, _, button, _, clickCount, _): "mouse \(action.rawValue) \(button.rawValue) x\(clickCount)"
        case .wheel: "wheel"
        case let .text(text): "text (\(text.unicodeScalars.count) chars)"
        case let .history(direction): "history \(direction.rawValue)"
        case .reload: "reload"
        }
    }
}

public enum RemoteBrowserTextFailure: Error, Equatable, Sendable {
    case empty
    case tooLong
}

/// Builds wire events clamped to the host contract (coords 0...16384, wheel deltas +-32768, clickCount <= 10,
/// text 1...10000 Unicode scalars).
public enum RemoteBrowserInputFactory {
    public static let maxCoordinate = 16_384
    public static let maxWheelDelta = 32_768
    public static let maxTextCharacters = 10_000

    /// Left (or other) button down then up at one point, like the RN Pressable tap.
    public static func click(
        at point: RemoteBrowserViewportPoint,
        clickCount: Int = 1,
        button: RemoteBrowserMouseButton = .left
    ) -> [RemoteBrowserInputEvent] {
        let x = clampCoordinate(point.x)
        let y = clampCoordinate(point.y)
        let count = min(10, max(1, clickCount))
        let pressed: Int = switch button {
        case .left: 1
        case .right: 2
        case .middle: 4
        case .none: 0
        }
        return [
            .mouse(action: .down, x: x, y: y, button: button, buttons: pressed, clickCount: count, modifiers: 0),
            .mouse(action: .up, x: x, y: y, button: button, buttons: 0, clickCount: count, modifiers: 0),
        ]
    }

    /// A wheel step in CSS pixels; nil when both rounded deltas are zero.
    public static func wheel(
        at point: RemoteBrowserViewportPoint,
        deltaX: Double,
        deltaY: Double
    ) -> RemoteBrowserInputEvent? {
        let dx = clampDelta(deltaX)
        let dy = clampDelta(deltaY)
        guard dx != 0 || dy != 0 else { return nil }
        return .wheel(x: clampCoordinate(point.x), y: clampCoordinate(point.y), deltaX: dx, deltaY: dy, modifiers: 0)
    }

    /// Typed text is refused when empty or longer than the host accepts; it is never split.
    public static func text(_ value: String) -> Result<RemoteBrowserInputEvent, RemoteBrowserTextFailure> {
        let count = value.unicodeScalars.count
        if count == 0 { return .failure(.empty) }
        if count > maxTextCharacters { return .failure(.tooLong) }
        return .success(.text(value))
    }

    static func clampCoordinate(_ value: Int) -> Int {
        min(maxCoordinate, max(0, value))
    }

    static func clampDelta(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        let rounded = Int(RemoteBrowserCoordinateMapper.javaScriptRound(value))
        return min(maxWheelDelta, max(-maxWheelDelta, rounded))
    }
}

// MARK: - Touch interpretation (preview-stream.browser.ts)

/// What a finger did on the viewport, in container points.
public enum RemoteBrowserGestureIntent: Equatable, Sendable {
    /// Finger lifted inside the tap slop; the second quick tap reports clickCount 2.
    case click(x: Double, y: Double, clickCount: Int)
    /// One pan step: delta is previous minus current location, so dragging up scrolls the page down.
    case scroll(x: Double, y: Double, deltaX: Double, deltaY: Double)
}

/// Turns touch phases into clicks and wheel steps with the RN WebView client's comparisons
/// (preview-stream.browser.ts): a lift that stayed under 8 pt is a click, a second click under 500 ms later and
/// within 8 pt of the first counts as a double click, and a finger that reaches 8 pt pans (wheel only, never a
/// click). A pan keeps the previous click's double-click window, as RN does; cancel() clears it because the
/// view calls it when the tab, the lease or the stop state changes.
public struct RemoteBrowserGestureInterpreter: Sendable {
    public let tapSlop: Double
    public let doubleTapInterval: Double

    private var start: CGPoint?
    private var previous: CGPoint?
    private var isPanning = false
    private var lastTap: (point: CGPoint, time: Double, count: Int)?

    public init(tapSlop: Double = 8, doubleTapInterval: Double = 0.5) {
        self.tapSlop = tapSlop
        self.doubleTapInterval = doubleTapInterval
    }

    public mutating func began(at point: CGPoint, time: Double) -> [RemoteBrowserGestureIntent] {
        start = point
        previous = point
        isPanning = false
        return []
    }

    public mutating func changed(to point: CGPoint, time: Double) -> [RemoteBrowserGestureIntent] {
        guard let start, let last = previous else { return began(at: point, time: time) }
        if !isPanning, Self.distance(start, point) >= tapSlop {
            isPanning = true
        }
        guard isPanning else { return [] }
        previous = point
        let deltaX = Double(last.x - point.x)
        let deltaY = Double(last.y - point.y)
        guard deltaX != 0 || deltaY != 0 else { return [] }
        return [.scroll(x: Double(point.x), y: Double(point.y), deltaX: deltaX, deltaY: deltaY)]
    }

    public mutating func ended(at point: CGPoint, time: Double) -> [RemoteBrowserGestureIntent] {
        guard let start else { return [] }
        var intents: [RemoteBrowserGestureIntent] = []
        if isPanning || Self.distance(start, point) >= tapSlop {
            intents = changed(to: point, time: time)
        }
        defer {
            self.start = nil
            self.previous = nil
            self.isPanning = false
        }
        guard !isPanning else { return intents }
        var count = 1
        if let lastTap, lastTap.count == 1, time - lastTap.time < doubleTapInterval,
           Self.distance(lastTap.point, point) <= tapSlop {
            count = 2
        }
        lastTap = (point, time, count)
        return [.click(x: Double(point.x), y: Double(point.y), clickCount: count)]
    }

    /// Forgets the touch in progress and the double-click window (tab switch, stop, view gone).
    public mutating func cancel() {
        start = nil
        previous = nil
        isPanning = false
        lastTap = nil
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        Double(hypot(a.x - b.x, a.y - b.y))
    }
}

// MARK: - Frames, control and tabs

public struct RemoteBrowserFrame: Equatable, Sendable {
    public var tabId: String?
    public var seq: Int
    public var width: Int
    public var height: Int
    public var viewportWidth: Int?
    public var viewportHeight: Int?
    public var mime: String
    public var data: Data
    public var capturedAtMs: Int64?
    /// The agent's cursor, normalized to the frame.
    public var cursor: RemoteBrowserNormalizedPoint?
    /// "hidden" and "yielded" hide the agent cursor.
    public var cursorPhase: String?

    public init(
        tabId: String?,
        seq: Int,
        width: Int,
        height: Int,
        viewportWidth: Int? = nil,
        viewportHeight: Int? = nil,
        mime: String = "image/jpeg",
        data: Data,
        capturedAtMs: Int64? = nil,
        cursor: RemoteBrowserNormalizedPoint? = nil,
        cursorPhase: String? = nil
    ) {
        self.tabId = tabId
        self.seq = seq
        self.width = width
        self.height = height
        self.viewportWidth = viewportWidth
        self.viewportHeight = viewportHeight
        self.mime = mime
        self.data = data
        self.capturedAtMs = capturedAtMs
        self.cursor = cursor
        self.cursorPhase = cursorPhase
    }
}

public enum RemoteBrowserFrameEvent: Equatable, Sendable {
    case frame(RemoteBrowserFrame)
    case unavailable(reason: String)
}

public enum RemoteBrowserController: String, Equatable, Sendable {
    case you
    case agent
    case anotherViewer
    case none

    /// normalizeLiveViewController.
    public init(wire: String?) {
        switch wire {
        case "you": self = .you
        case "agent": self = .agent
        case "anotherViewer", "another-viewer": self = .anotherViewer
        default: self = .none
        }
    }
}

public struct RemoteBrowserControlState: Equatable, Sendable {
    public var tabId: String?
    public var controller: RemoteBrowserController
    public var canOperate: Bool
    public var generation: Int
    public var viewportWidth: Int?
    public var viewportHeight: Int?

    public init(
        tabId: String?,
        controller: RemoteBrowserController,
        canOperate: Bool,
        generation: Int = 0,
        viewportWidth: Int? = nil,
        viewportHeight: Int? = nil
    ) {
        self.tabId = tabId
        self.controller = controller
        self.canOperate = canOperate
        self.generation = generation
        self.viewportWidth = viewportWidth
        self.viewportHeight = viewportHeight
    }
}

public enum RemoteBrowserTabOwner: String, Equatable, Sendable {
    case agent
    case person
}

/// A selectable browser tab. It never carries the page title or URL (liveViewStatus.ts Rule 6).
public struct RemoteBrowserTab: Equatable, Identifiable, Sendable {
    public var id: String
    public var owner: RemoteBrowserTabOwner

    public init(id: String, owner: RemoteBrowserTabOwner) {
        self.id = id
        self.owner = owner
    }
}

public enum RemoteBrowserTabs {
    /// Agent tabs first, then by id (selectGoat2BrowserTabs).
    public static func sorted(_ tabs: [RemoteBrowserTab]) -> [RemoteBrowserTab] {
        tabs.sorted { lhs, rhs in
            let lhsRank = lhs.owner == .agent ? 0 : 1
            let rhsRank = rhs.owner == .agent ? 0 : 1
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            return lhs.id.compare(rhs.id, locale: Locale(identifier: "en_US_POSIX")) == .orderedAscending
        }
    }

    /// Keeps a still-open selection, otherwise falls back to the first tab.
    public static func resolveActive(_ tabs: [RemoteBrowserTab], selected: String?) -> String? {
        if let selected, tabs.contains(where: { $0.id == selected }) { return selected }
        return tabs.first?.id
    }
}

// MARK: - Status

/// Why no live picture is shown (describeLiveViewUnavailable, browser surface).
public enum RemoteBrowserUnavailableReason: Equatable, Sendable {
    case privacyCurtain
    case personInControl
    case stopped
    case tabClosed
    case waitingForTab
    case screenRecordingNotGranted
    case appNotApproved
    case hostUnsupported
    case remoteUnsupported
    case permissionDenied
    case liveAccessOff
    case liveAccessViewOnly
    case liveAccessRevoked
    case disconnected
    case loadFailed

    public init(wireReason: String) {
        switch wireReason {
        case "private": self = .privacyCurtain
        case "paused", "person_in_control": self = .personInControl
        case "stopped": self = .stopped
        case "windowGone": self = .tabClosed
        case "windowUnknown": self = .waitingForTab
        case "screenRecordingNotGranted": self = .screenRecordingNotGranted
        case "appNotApproved": self = .appNotApproved
        case "host_unsupported", "unsupported", "not_available": self = .hostUnsupported
        case "remote_unsupported", "remote_preview_unsupported": self = .remoteUnsupported
        case "permission_denied", "not_authorized": self = .permissionDenied
        case "live_access_off": self = .liveAccessOff
        case "live_access_view_only": self = .liveAccessViewOnly
        case "live_access_revoked": self = .liveAccessRevoked
        case "disconnected": self = .disconnected
        default: self = .loadFailed
        }
    }

    public var symbolName: String {
        switch self {
        case .privacyCurtain, .screenRecordingNotGranted, .appNotApproved, .permissionDenied,
             .liveAccessOff, .liveAccessViewOnly, .liveAccessRevoked:
            "lock"
        case .personInControl: "person.crop.circle"
        case .stopped, .hostUnsupported, .remoteUnsupported: "slash.circle"
        case .tabClosed, .waitingForTab: "globe"
        case .disconnected: "wifi.slash"
        case .loadFailed: "exclamationmark.triangle"
        }
    }

    public var message: String {
        switch self {
        case .privacyCurtain: "Hidden for privacy while sensitive content is on screen."
        case .personInControl: "A person is in control"
        case .stopped: "Live view stopped."
        case .tabClosed: "This tab was closed."
        case .waitingForTab: "Waiting for browser tab..."
        case .screenRecordingNotGranted: "Allow Screen Recording on the host to view live frames."
        case .appNotApproved: "This app is not approved for the agent."
        case .hostUnsupported: "Live browser view is not enabled on this host."
        case .remoteUnsupported: "Update the paired host to view live frames from remote machines."
        case .permissionDenied: "This device does not have permission to view live frames."
        case .liveAccessOff: "This machine does not share its browser tabs with other devices."
        case .liveAccessViewOnly:
            "View only. This machine lets other devices watch its browser tabs but not control them."
        case .liveAccessRevoked: "Live access on this machine changed. Open the live view again."
        case .disconnected: "Browser viewer stopped. Reconnect to try again."
        case .loadFailed: "Browser viewer could not load. Reconnect to try again."
        }
    }

    /// Both RN messages say "Reconnect to try again."; the native screen offers that as a button.
    public var offersReconnect: Bool {
        self == .disconnected || self == .loadFailed
    }

    /// Reasons that disable Take control (BrowserPreviewRouteScreen controlBlockedByReason).
    public var blocksControl: Bool {
        switch self {
        case .disconnected, .hostUnsupported, .remoteUnsupported, .permissionDenied, .stopped,
             .liveAccessOff, .liveAccessViewOnly, .liveAccessRevoked, .tabClosed:
            true
        default:
            false
        }
    }
}

// MARK: - Diagnostics redaction

/// Keeps page addresses, typed text and secrets out of diagnostics: URLs keep only scheme and host, and
/// bearer tokens, key=value secrets and long opaque runs become [redacted].
public enum RemoteBrowserRedactor {
    public static func redactURL(_ raw: String) -> String {
        guard let components = URLComponents(string: raw), let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(), !host.isEmpty
        else {
            return "[redacted-url]"
        }
        let hasDetail = !(components.percentEncodedPath.isEmpty || components.percentEncodedPath == "/")
            || components.query != nil || components.fragment != nil
        return "\(scheme)://\(host)/" + (hasDetail ? "[redacted]" : "")
    }

    public static func redact(_ message: String) -> String {
        var result = message
        result = replace(result, #"(?i)\b[a-z][a-z\d+.-]*://[^\s"'<>]+"#) { redactURL($0) }
        result = replace(result, #"(?i)\bbearer\s+[A-Za-z0-9._~+/=-]+"#) { _ in "Bearer [redacted]" }
        result = replace(
            result,
            #"(?i)\b(token|access_token|refresh_token|key|api_key|secret|password|passwd|auth|session|sig|signature|code)=([^\s&#]+)"#
        ) { match in
            let name = match.split(separator: "=", maxSplits: 1).first.map(String.init) ?? "value"
            return "\(name)=[redacted]"
        }
        result = replace(result, #"\b[A-Za-z0-9_-]{24,}(\.[A-Za-z0-9_-]+)*\b"#) { _ in "[redacted]" }
        return result
    }

    private static func replace(_ text: String, _ pattern: String, _ transform: (String) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let source = text as NSString
        var output = ""
        var cursor = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            output += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += transform(source.substring(with: match.range))
            cursor = match.range.location + match.range.length
        }
        output += source.substring(from: cursor)
        return output
    }
}
