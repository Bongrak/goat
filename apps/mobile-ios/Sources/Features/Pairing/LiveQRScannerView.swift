import CryptoKit
import Foundation
import SwiftUI
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(UIKit) && !os(macOS)
import UIKit
#endif

/// Validated QR pairing payload carrying raw value for connection handoff ONLY while
/// redacting all descriptions, debug output, and diagnostic summaries so pairing tokens never leak.
public struct ValidatedQRPairingPayload: Sendable, Equatable, Hashable, CustomStringConvertible, CustomDebugStringConvertible {
    public let rawPayload: String
    public let scheme: String
    public let routePreview: PairingRoutePreview
    /// SHA-256 hex digest of the canonical invite key (never contains raw token bytes).
    public let deduplicationKey: String
    /// Safe diagnostic summary with zero raw token, query value, or fragment bytes.
    public let redactedSummary: String

    public init(
        rawPayload: String,
        scheme: String,
        routePreview: PairingRoutePreview,
        deduplicationKey: String,
        redactedSummary: String
    ) {
        self.rawPayload = rawPayload
        self.scheme = scheme
        self.routePreview = routePreview
        self.deduplicationKey = deduplicationKey
        self.redactedSummary = redactedSummary
    }

    public var description: String { redactedSummary }
    public var debugDescription: String { redactedSummary }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(rawPayload)
        hasher.combine(scheme)
        hasher.combine(routePreview.routeKind.rawValue)
        hasher.combine(routePreview.detailText)
        hasher.combine(deduplicationKey)
        hasher.combine(redactedSummary)
    }
}

/// Result of validating a raw QR string against GOAT 2 pairing URL security rules.
public enum QRPairingValidationResult: Sendable, Equatable {
    case valid(ValidatedQRPairingPayload)
    case invalid(reason: String)
}

/// Fail-closed QR pairing payload validator and secret-free diagnostic summarizer.
///
/// Security invariants:
/// - Accepts only allowlisted `goat*://` pairing links and trusted `https://` pairing links.
/// - Rejects `http://`, `javascript:`, `file:`, `data:`, embedded userinfo credentials, control chars,
///   oversized payloads, arbitrary domains, and missing/malformed pairing parameters.
/// - NEVER echoes raw scanned payloads or tokens into error messages, summaries, or deduplication keys.
public enum QRPairingPayloadValidator {
    public static let maxPayloadUTF8Bytes: Int = 4_096

    public static let defaultAllowedSchemes: Set<String> = [
        "goat",
        "goat-dev",
        "goat-preview",
        "goat2",
        "goat2-dev",
        "goat2-preview",
        "goat2-native",
        "goat2-native-dev",
    ]

    public static let defaultAllowedHTTPSDomains: Set<String> = [
        "goat.si",
        "goat2.app",
    ]

    private static let pairingCredentialKeys: Set<String> = [
        "pen",
        "token",
        "code",
        "pairing_token",
    ]

    private static let base64URLCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"
    )

    public static func validate(
        _ rawInput: String,
        additionalAllowedSchemes: Set<String> = [],
        additionalAllowedHTTPSHosts: Set<String> = []
    ) -> QRPairingValidationResult {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .invalid(reason: "QR code is empty.")
        }
        guard trimmed.utf8.count <= maxPayloadUTF8Bytes else {
            return .invalid(reason: "QR payload exceeds the maximum allowed size.")
        }
        guard !containsControlCharacters(trimmed) else {
            return .invalid(reason: "QR payload contains unsupported control characters.")
        }
        guard let components = URLComponents(string: trimmed),
              let rawScheme = components.scheme?.lowercased(),
              !rawScheme.isEmpty else {
            return .invalid(reason: "QR code is not a valid GOAT 2 pairing link.")
        }
        guard components.user == nil, components.password == nil else {
            return .invalid(reason: "Pairing links with embedded credentials are not allowed.")
        }

        let allowedSchemes = defaultAllowedSchemes.union(
            additionalAllowedSchemes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let queryItems = components.queryItems ?? []

        if allowedSchemes.contains(rawScheme) {
            return validateGoatScheme(
                trimmed: trimmed,
                scheme: rawScheme,
                components: components,
                queryItems: queryItems
            )
        }

        if rawScheme == "https" {
            let extraHosts = Set(
                additionalAllowedHTTPSHosts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            )
            return validateHTTPSPairingLink(
                trimmed: trimmed,
                components: components,
                queryItems: queryItems,
                additionalAllowedHTTPSHosts: extraHosts
            )
        }

        return .invalid(
            reason: "Unsupported QR code scheme. Scan a GOAT 2 pairing QR from Settings -> Mobile Pairing."
        )
    }

    private static func validateGoatScheme(
        trimmed: String,
        scheme: String,
        components: URLComponents,
        queryItems: [URLQueryItem]
    ) -> QRPairingValidationResult {
        let host = (components.host ?? "").lowercased()
        let path = components.path
        let isPairAction = host == "pair" || (host.isEmpty && path.lowercased().hasPrefix("/pair"))
        guard isPairAction else {
            return .invalid(reason: "QR code is not a GOAT 2 pairing link.")
        }

        if let paramError = validateExplicitCredentialParams(queryItems) {
            return .invalid(reason: paramError)
        }

        let penValue = queryItemValue(named: "pen", in: queryItems)
        let hostParam = queryItemValue(named: "host", in: queryItems)
        let hasCredentialParam = queryItems.contains { item in
            let name = item.name.lowercased()
            guard pairingCredentialKeys.contains(name) else { return false }
            guard let value = item.value, !value.isEmpty else { return false }
            return true
        }
        let pathSegments = path.split(separator: "/").map(String.init)
        let hasHostPathTarget: Bool
        if host == "pair" {
            hasHostPathTarget = !pathSegments.isEmpty
        } else {
            hasHostPathTarget = pathSegments.count >= 2 && pathSegments[0].lowercased() == "pair"
        }

        guard hasCredentialParam || (hostParam?.isEmpty == false) || hasHostPathTarget else {
            return .invalid(reason: "Pairing QR link is missing pairing details.")
        }

        let routeHint = hostParam ?? pathSegments.last ?? ""
        let routePreview = PairingRoutePreview.infer(from: routeHint)
        let canonicalKey = penValue.map { "pen:\($0)" } ?? trimmed

        return .valid(
            buildValidatedPayload(
                rawPayload: trimmed,
                scheme: scheme,
                routePreview: routePreview,
                canonicalDeduplicationInput: canonicalKey,
                queryItems: queryItems
            )
        )
    }

    private static func validateHTTPSPairingLink(
        trimmed: String,
        components: URLComponents,
        queryItems: [URLQueryItem],
        additionalAllowedHTTPSHosts: Set<String>
    ) -> QRPairingValidationResult {
        guard let host = components.host?.lowercased(), !host.isEmpty else {
            return .invalid(reason: "HTTPS pairing link is missing a host.")
        }
        guard isTrustedPairingHost(host, additionalAllowedHTTPSHosts: additionalAllowedHTTPSHosts) else {
            return .invalid(reason: "QR link host is not a trusted GOAT 2 pairing domain.")
        }

        let normalizedPath = components.path.lowercased()
        let hasPairingPath = normalizedPath == "/pair"
            || normalizedPath == "/mobile/pair"
            || normalizedPath.hasPrefix("/pair/")
        guard hasPairingPath else {
            return .invalid(reason: "HTTPS QR link does not target a GOAT 2 pairing endpoint.")
        }

        if let paramError = validateExplicitCredentialParams(queryItems) {
            return .invalid(reason: paramError)
        }

        let hasCredentialParam = queryItems.contains { item in
            let name = item.name.lowercased()
            guard pairingCredentialKeys.contains(name) else { return false }
            guard let value = item.value, !value.isEmpty else { return false }
            return true
        }
        guard hasCredentialParam else {
            return .invalid(reason: "HTTPS pairing link is missing a pairing credential.")
        }

        let penValue = queryItemValue(named: "pen", in: queryItems)
        let routeHostHint = components.port.map { "\(host):\($0)" } ?? host
        let routePreview = PairingRoutePreview.infer(from: routeHostHint)
        let canonicalKey = penValue.map { "pen:\($0)" } ?? trimmed

        return .valid(
            buildValidatedPayload(
                rawPayload: trimmed,
                scheme: "https",
                routePreview: routePreview,
                canonicalDeduplicationInput: canonicalKey,
                queryItems: queryItems
            )
        )
    }

    private static func validateExplicitCredentialParams(_ queryItems: [URLQueryItem]) -> String? {
        for item in queryItems {
            let key = item.name.lowercased()
            guard pairingCredentialKeys.contains(key) else { continue }
            guard let value = item.value, !value.isEmpty else {
                return "Pairing QR link contains an empty credential parameter."
            }
            if key == "pen" {
                let isBase64URL = value.unicodeScalars.allSatisfy { base64URLCharacters.contains($0) }
                if !isBase64URL {
                    return "Pairing QR payload contains invalid Pen invite characters."
                }
            }
        }
        return nil
    }

    private static func buildValidatedPayload(
        rawPayload: String,
        scheme: String,
        routePreview: PairingRoutePreview,
        canonicalDeduplicationInput: String,
        queryItems: [URLQueryItem]
    ) -> ValidatedQRPairingPayload {
        let digest = SHA256.hash(data: Data(canonicalDeduplicationInput.utf8))
        let fingerprint = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        let paramNames = Array(Set(queryItems.map { $0.name.lowercased() })).sorted()
        let paramsDescriptor = paramNames.isEmpty ? "none" : paramNames.joined(separator: ",")
        let rawSummary = "scheme=\(scheme) route=\(routePreview.routeKind.rawValue) params=[\(paramsDescriptor)] payload=\(DiagnosticsRedactor.redactionMarker)"
        let safeSummary = DiagnosticsRedactor.redact(rawSummary)

        return ValidatedQRPairingPayload(
            rawPayload: rawPayload,
            scheme: scheme,
            routePreview: routePreview,
            deduplicationKey: fingerprint,
            redactedSummary: safeSummary
        )
    }

    private static func queryItemValue(named name: String, in items: [URLQueryItem]) -> String? {
        items.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    private static func containsControlCharacters(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            scalar.value < 0x20 || scalar.value == 0x7F
        }
    }

    private static func isTrustedPairingHost(_ host: String, additionalAllowedHTTPSHosts: Set<String>) -> Bool {
        if additionalAllowedHTTPSHosts.contains(host) {
            return true
        }
        for domain in defaultAllowedHTTPSDomains {
            if host == domain || host.hasSuffix(".\(domain)") {
                return true
            }
        }
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".ts.net") {
            return true
        }
        return isPrivateOrTailnetIPv4(host)
    }

    private static func isPrivateOrTailnetIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        guard parts.count == 4 else { return false }
        let octets = parts.compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else { return false }
        if octets[0] == 10 { return true }
        if octets[0] == 192 && octets[1] == 168 { return true }
        if octets[0] == 172 && (16...31).contains(octets[1]) { return true }
        if octets[0] == 100 && (64...127).contains(octets[1]) { return true }
        if octets[0] == 127 { return true }
        return false
    }
}

/// Camera permission and hardware availability state for `LiveQRScannerView`.
public enum QRCameraPermissionState: String, Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case unavailable

    public var requiresSettingsDeepLink: Bool {
        self == .denied || self == .restricted
    }

    public var prefersManualFallback: Bool {
        self == .unavailable || self == .denied || self == .restricted
    }
}

/// Outcome of feeding a decoded QR string into `LiveQRScannerState`.
public enum QRScanDecision: Sendable, Equatable {
    case accepted(ValidatedQRPairingPayload)
    case ignoredAlreadyLatched
    case ignoredDuplicate
    case rejected(String)
}

/// Pure single-fire scan latch and duplicate frame deduplicator for live QR camera scanning.
public struct LiveQRScannerState: Sendable, Equatable {
    public let cooldownInterval: TimeInterval
    public let allowedSchemes: Set<String>
    public let allowedHTTPSHosts: Set<String>

    public private(set) var isLatched: Bool = false
    public private(set) var lastAcceptedFingerprint: String?
    public private(set) var lastAcceptedAt: Date?
    public private(set) var lastAcceptedSummary: String?
    public private(set) var lastRejectionReason: String?
    public private(set) var acceptedCount: Int = 0
    public private(set) var ignoredDuplicateCount: Int = 0

    public init(
        cooldownInterval: TimeInterval = 2.5,
        allowedSchemes: Set<String> = [],
        allowedHTTPSHosts: Set<String> = []
    ) {
        self.cooldownInterval = max(0, cooldownInterval)
        self.allowedSchemes = allowedSchemes
        self.allowedHTTPSHosts = allowedHTTPSHosts
    }

    public mutating func processScannedString(_ rawValue: String, now: Date = Date()) -> QRScanDecision {
        if isLatched {
            ignoredDuplicateCount += 1
            return .ignoredAlreadyLatched
        }

        switch QRPairingPayloadValidator.validate(
            rawValue,
            additionalAllowedSchemes: allowedSchemes,
            additionalAllowedHTTPSHosts: allowedHTTPSHosts
        ) {
        case .invalid(let reason):
            lastRejectionReason = reason
            return .rejected(reason)

        case .valid(let payload):
            if let previousKey = lastAcceptedFingerprint,
               previousKey == payload.deduplicationKey,
               let previousDate = lastAcceptedAt,
               now.timeIntervalSince(previousDate) < cooldownInterval {
                ignoredDuplicateCount += 1
                return .ignoredDuplicate
            }

            isLatched = true
            lastAcceptedFingerprint = payload.deduplicationKey
            lastAcceptedAt = now
            lastAcceptedSummary = payload.redactedSummary
            lastRejectionReason = nil
            acceptedCount += 1
            return .accepted(payload)
        }
    }

    /// Re-arms the scanner after a completed or dismissed pairing attempt.
    public mutating func armForRescan(clearHistory: Bool = false) {
        isLatched = false
        lastRejectionReason = nil
        if clearHistory {
            lastAcceptedFingerprint = nil
            lastAcceptedAt = nil
            lastAcceptedSummary = nil
        }
    }
}

/// Native iOS `AVCaptureSession` + `AVCaptureMetadataOutput` QR pairing scanner with:
/// - Fail-closed pairing URL validation & zero token logging
/// - Single-fire scan deduplication
/// - Camera permission denied state with Settings deep-link
/// - Graceful Simulator / macOS fallback to paste/manual entry
/// - Crisp Recessed Precision monochrome corner brackets (`PHIL-01..07`)
public struct LiveQRScannerView: View {
    @Environment(\.goatPalette) private var palette
    private let obsidian = GoatColorPalette.dark

    public let identity: GoatAppIdentity
    public let onScannedPayload: (ValidatedQRPairingPayload) -> Void
    public let onRequestManualEntry: (() -> Void)?

    @State private var scannerState: LiveQRScannerState
    @State private var permissionState: QRCameraPermissionState
    @State private var manualFallbackInput: String = ""
    @State private var manualFallbackError: String?
    @State private var showManualFallbackEditor: Bool = false

    public init(
        identity: GoatAppIdentity = .current(),
        allowedHTTPSHosts: Set<String> = [],
        initialPermissionState: QRCameraPermissionState? = nil,
        onScannedPayload: @escaping (ValidatedQRPairingPayload) -> Void,
        onRequestManualEntry: (() -> Void)? = nil
    ) {
        self.identity = identity
        self.onScannedPayload = onScannedPayload
        self.onRequestManualEntry = onRequestManualEntry
        self._scannerState = State(
            initialValue: LiveQRScannerState(
                allowedSchemes: [identity.urlScheme],
                allowedHTTPSHosts: allowedHTTPSHosts
            )
        )
        self._permissionState = State(
            initialValue: initialPermissionState ?? Self.resolveHardwarePermissionState()
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: GoatTokens.Layout.sectionSpacing) {
            if showManualFallbackEditor || permissionState == .unavailable {
                manualFallbackCard
            } else {
                switch permissionState {
                case .authorized:
                    liveScannerCard
                case .notDetermined:
                    permissionRequestCard
                case .denied, .restricted:
                    permissionDeniedCard
                case .unavailable:
                    manualFallbackCard
                }
            }
        }
        .task {
            if permissionState == .notDetermined {
                await requestCameraAccessIfSupported()
            }
        }
        #if canImport(UIKit) && !os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            let refreshed = Self.resolveHardwarePermissionState()
            if refreshed != permissionState {
                permissionState = refreshed
            }
        }
        #endif
    }

    // MARK: - Live Viewfinder Card

    private var liveScannerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                #if canImport(UIKit) && canImport(AVFoundation) && !os(macOS)
                QRCapturePreviewRepresentable(isRunning: !scannerState.isLatched) { raw in
                    handleCameraScan(raw)
                }
                #else
                obsidian.screen.color
                #endif

                QRViewfinderBracketOverlay(isCaptured: scannerState.isLatched)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: GoatTokens.Radius.expandedCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: GoatTokens.Radius.expandedCard, style: .continuous)
                    .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(scannerState.isLatched ? "Pairing QR code captured" : "QR code camera viewfinder")

            if scannerState.isLatched {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.statusOnline.color)
                    Text("Pairing QR captured")
                        .font(GoatTokens.Typography.pill)
                        .foregroundStyle(palette.foreground.color)
                    Spacer()
                    GoatSecondaryButton("Scan again", systemImage: "qrcode.viewfinder") {
                        scannerState.armForRescan()
                    }
                }
            } else if let rejection = scannerState.lastRejectionReason {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.danger.color)
                    Text(rejection)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.danger.color)
                }
            } else {
                Text("Align the desktop pairing QR from Settings -> Mobile Pairing inside the frame.")
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
            }

            HStack {
                GoatSecondaryButton(
                    "Paste pairing link instead",
                    systemImage: "keyboard",
                    isFullWidth: true
                ) {
                    if let onRequestManualEntry {
                        onRequestManualEntry()
                    } else {
                        showManualFallbackEditor = true
                    }
                }
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette, radius: GoatTokens.Radius.pairingCard)
    }

    // MARK: - Permission States

    private var permissionRequestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.icon.color)
                Text("Camera access needed for QR pairing")
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
            }
            Text("GOAT 2 uses the camera solely to read one-time pairing links. Scanned tokens are never logged.")
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
            HStack(spacing: 10) {
                GoatPrimaryButton("Allow camera", systemImage: "camera", isFullWidth: true) {
                    Task { await requestCameraAccessIfSupported() }
                }
                GoatSecondaryButton("Manual entry") {
                    if let onRequestManualEntry {
                        onRequestManualEntry()
                    } else {
                        showManualFallbackEditor = true
                    }
                }
            }
        }
        .padding(18)
        .goatCardStyle(palette, radius: GoatTokens.Radius.pairingCard)
    }

    private var permissionDeniedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.warning.color)
                Text("Camera access is turned off")
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
            }
            Text("Enable Camera permission in iOS Settings to scan pairing QR codes, or paste your pairing link below.")
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)

            HStack(spacing: 10) {
                GoatPrimaryButton("Open Settings", systemImage: "gear", isFullWidth: true) {
                    openSystemSettings()
                }
                GoatSecondaryButton("Paste link") {
                    if let onRequestManualEntry {
                        onRequestManualEntry()
                    } else {
                        showManualFallbackEditor = true
                    }
                }
            }
        }
        .padding(18)
        .goatCardStyle(palette, radius: GoatTokens.Radius.pairingCard)
    }

    // MARK: - Simulator / macOS Graceful Fallback

    private var manualFallbackCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "qrcode")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.icon.color)
                Text(permissionState == .unavailable ? "Camera unavailable — paste pairing link" : "Enter pairing link")
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
            }

            Text("Copy the pairing URL from Settings -> Mobile Pairing on your computer. Tokens stay redacted in logs.")
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)

            TextField("\(identity.urlScheme)://pair?pen=...", text: $manualFallbackInput)
                .font(GoatTokens.Typography.mono)
                .foregroundStyle(palette.foreground.color)
                .textFieldStyle(.plain)
                .padding(12)
                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                .background(palette.groupedCard.color)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
                )
                .accessibilityLabel("Pairing link input")

            if let manualFallbackError {
                Text(manualFallbackError)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.danger.color)
            }

            HStack(spacing: 10) {
                GoatPrimaryButton(
                    "Verify pairing link",
                    systemImage: "checkmark",
                    isFullWidth: true,
                    isDisabled: manualFallbackInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    submitManualFallback()
                }
                if permissionState == .authorized {
                    GoatSecondaryButton("Camera") {
                        showManualFallbackEditor = false
                        manualFallbackError = nil
                    }
                }
            }
        }
        .padding(18)
        .goatCardStyle(palette, radius: GoatTokens.Radius.pairingCard)
    }

    // MARK: - Actions

    private func handleCameraScan(_ raw: String) {
        switch scannerState.processScannedString(raw) {
        case .accepted(let payload):
            onScannedPayload(payload)
        case .ignoredAlreadyLatched, .ignoredDuplicate, .rejected:
            break
        }
    }

    private func submitManualFallback() {
        scannerState.armForRescan(clearHistory: true)
        switch scannerState.processScannedString(manualFallbackInput) {
        case .accepted(let payload):
            manualFallbackError = nil
            onScannedPayload(payload)
        case .rejected(let reason):
            manualFallbackError = reason
        case .ignoredAlreadyLatched, .ignoredDuplicate:
            break
        }
    }

    private func requestCameraAccessIfSupported() async {
        #if canImport(UIKit) && canImport(AVFoundation) && !os(macOS)
        #if targetEnvironment(simulator)
        permissionState = .unavailable
        #else
        guard AVCaptureDevice.default(for: .video) != nil else {
            permissionState = .unavailable
            return
        }
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        permissionState = granted ? .authorized : .denied
        #endif
        #else
        permissionState = .unavailable
        #endif
    }

    private func openSystemSettings() {
        #if canImport(UIKit) && !os(macOS)
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
        #endif
    }

    public static func resolveHardwarePermissionState() -> QRCameraPermissionState {
        #if canImport(UIKit) && canImport(AVFoundation) && !os(macOS)
        #if targetEnvironment(simulator)
        return .unavailable
        #else
        guard AVCaptureDevice.default(for: .video) != nil else {
            return .unavailable
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .denied
        }
        #endif
        #else
        return .unavailable
        #endif
    }
}

public typealias LiveQRScanner = LiveQRScannerView

/// Crisp monochrome corner-bracket viewfinder overlay (`PHIL-03` Tactile Monochrome, zero glow/gradients).
private struct QRViewfinderBracketOverlay: View {
    private let obsidian = GoatColorPalette.dark
    let isCaptured: Bool

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height) * 0.68
            let bracketColor = isCaptured ? obsidian.statusOnline.color : obsidian.foreground.color

            ZStack {
                obsidian.screen.color.opacity(0.45)
                    .mask(
                        Rectangle()
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .frame(width: side, height: side)
                                    .blendMode(.destinationOut)
                            )
                            .compositingGroup()
                    )

                QRCornerBracketsShape(cornerLength: 24, cornerRadius: 16)
                    .stroke(
                        bracketColor,
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: side, height: side)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }
}

private struct QRCornerBracketsShape: Shape {
    let cornerLength: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = min(cornerRadius, rect.width / 4, rect.height / 4)
        let l = min(cornerLength, rect.width / 3, rect.height / 3)

        // Top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + r, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))

        // Top-right
        path.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + r),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))

        // Bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - r, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))

        // Bottom-left
        path.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - r),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))

        return path
    }
}

#if canImport(UIKit) && canImport(AVFoundation) && !os(macOS)
private struct QRCapturePreviewRepresentable: UIViewRepresentable {
    let isRunning: Bool
    let onDetectedQRCode: @MainActor (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onDetectedQRCode: onDetectedQRCode)
    }

    func makeUIView(context: Context) -> QRCaptureContainerView {
        let view = QRCaptureContainerView()
        context.coordinator.configureSession(in: view)
        context.coordinator.setRunning(isRunning)
        return view
    }

    func updateUIView(_ uiView: QRCaptureContainerView, context: Context) {
        context.coordinator.onDetectedQRCode = onDetectedQRCode
        context.coordinator.setRunning(isRunning)
    }

    static func dismantleUIView(_ uiView: QRCaptureContainerView, coordinator: Coordinator) {
        coordinator.stopAndTearDown()
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
        private let session = AVCaptureSession()
        private let sessionQueue = DispatchQueue(label: "si.goat.goat2.qr-capture-session", qos: .userInitiated)
        private let lock = NSLock()
        private var isConfigured = false
        private var isActive = true
        private var metadataOutput: AVCaptureMetadataOutput?
        private var _onDetectedQRCode: @MainActor (String) -> Void

        var onDetectedQRCode: @MainActor (String) -> Void {
            get { lock.withLock { _onDetectedQRCode } }
            set { lock.withLock { _onDetectedQRCode = newValue } }
        }

        init(onDetectedQRCode: @escaping @MainActor (String) -> Void) {
            self._onDetectedQRCode = onDetectedQRCode
            super.init()
        }

        @MainActor
        func configureSession(in container: QRCaptureContainerView) {
            container.attachSession(session)
            let captureSession = session
            sessionQueue.async { [weak self] in
                guard let self else { return }
                let alreadyConfigured = self.lock.withLock { () -> Bool in
                    if self.isConfigured || !self.isActive { return true }
                    self.isConfigured = true
                    return false
                }
                guard !alreadyConfigured else { return }

                captureSession.beginConfiguration()
                defer { captureSession.commitConfiguration() }

                guard let device = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      captureSession.canAddInput(input) else {
                    return
                }
                captureSession.addInput(input)

                let output = AVCaptureMetadataOutput()
                guard captureSession.canAddOutput(output) else { return }
                captureSession.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: self.sessionQueue)
                if output.availableMetadataObjectTypes.contains(.qr) {
                    output.metadataObjectTypes = [.qr]
                }
                self.lock.withLock {
                    self.metadataOutput = output
                }
            }
        }

        func setRunning(_ shouldRun: Bool) {
            let captureSession = session
            sessionQueue.async { [weak self] in
                guard let self else { return }
                let active = self.lock.withLock { self.isActive }
                if shouldRun && active {
                    if !captureSession.isRunning {
                        captureSession.startRunning()
                    }
                } else if captureSession.isRunning {
                    captureSession.stopRunning()
                }
            }
        }

        func stopAndTearDown() {
            let captureSession = session
            let output = lock.withLock { () -> AVCaptureMetadataOutput? in
                isActive = false
                let current = metadataOutput
                metadataOutput = nil
                return current
            }
            sessionQueue.async {
                output?.setMetadataObjectsDelegate(nil, queue: nil)
                if captureSession.isRunning {
                    captureSession.stopRunning()
                }
            }
        }

        func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            guard lock.withLock({ isActive }) else { return }
            guard let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  readable.type == .qr,
                  let stringValue = readable.stringValue,
                  !stringValue.isEmpty else {
                return
            }
            let callback = onDetectedQRCode
            Task { @MainActor in
                callback(stringValue)
            }
        }
    }
}

private final class QRCaptureContainerView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    private var previewLayer: AVCaptureVideoPreviewLayer? {
        layer as? AVCaptureVideoPreviewLayer
    }

    func attachSession(_ session: AVCaptureSession) {
        backgroundColor = UIColor(red: 0x0B / 255.0, green: 0x0B / 255.0, blue: 0x0D / 255.0, alpha: 1.0)
        previewLayer?.session = session
        previewLayer?.videoGravity = .resizeAspectFill
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer?.frame = bounds
    }
}
#endif
