import Foundation
import SwiftUI

/// Sanitizes engineering milestone identifiers (such as `M1-INT`, `M1-H1`, `M2-A`, `M3-INT`, `M4-C`)
/// before rendering diagnostics or error text in user-facing UI chrome.
public enum DiagnosticsDisplayCopy {
    private static let internalBridgeHintPattern = try! NSRegularExpression(
        pattern: #"(?i)(?<![A-Za-z0-9])Link\s+M\d+-[A-Z0-9]+\s+UniFFI\s*\+\s*M\d+-[A-Z0-9]+\s+GoatMobileKit\s+to\s+connect\.?"#,
        options: []
    )
    private static let parenthesizedMilestonePattern = try! NSRegularExpression(
        pattern: #"(?i)\(\s*M[1-9]-(?:INT|[A-Z][0-9]?)\s*\)"#,
        options: []
    )
    private static let internalMilestoneTokenPattern = try! NSRegularExpression(
        pattern: #"(?i)(?<![A-Za-z0-9])M[1-9]-(?:INT|[A-Z][0-9]?)(?![A-Za-z0-9])(?:\s*[:/\-–—]\s*)?"#,
        options: []
    )
    private static let multiSpacePattern = try! NSRegularExpression(
        pattern: #"[ \t]{2,}"#,
        options: []
    )

    public static func sanitizeUserFacingText(_ raw: String) -> String {
        var result = raw
        result = replacing(
            internalBridgeHintPattern,
            in: result,
            with: "Connect the native core bridge to continue."
        )
        result = replacing(parenthesizedMilestonePattern, in: result, with: "")
        result = replacing(internalMilestoneTokenPattern, in: result, with: "")
        result = replacing(multiSpacePattern, in: result, with: " ")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replacing(
        _ regex: NSRegularExpression,
        in input: String,
        with template: String
    ) -> String {
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: template)
    }
}

/// Runtime, connection, and cutover health inset-grouped section (`24pt` continuous, borderless):
/// - Obeys `PHIL-02` (default `.healthy` state is silent; `.degraded`/`.critical` surface with icon + label).
/// - Uses WCAG AA `>= 4.5:1` verified ink (`#0F6D43` Light / `#6EE7B7` Dark for healthy route icon; monochrome metrics).
/// - Applies generous `>= 20pt` key-value gap on Cutover Gate and SQLite Quiesce rows with zero nested pills.
public struct DiagnosticsRuntimeCardView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var headerStatusFontSize: CGFloat = RNInsetGroupedMetrics.sectionHeaderFontSize
    @ScaledMetric(relativeTo: .body) private var rowTitleFontSize: CGFloat = RNInsetGroupedMetrics.rowTitleFontSize
    @ScaledMetric(relativeTo: .subheadline) private var rowValueFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize

    public let snapshot: DiagnosticsBundleSnapshot

    public init(snapshot: DiagnosticsBundleSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        let versionValue = DiagnosticsDisplayCopy.sanitizeUserFacingText(
            "v\(snapshot.runtime.appVersion) (\(snapshot.runtime.buildNumber))"
        )
        let cutoverValue = DiagnosticsDisplayCopy.sanitizeUserFacingText(snapshot.cutoverPhaseLabel)
        let sqliteValue = DiagnosticsDisplayCopy.sanitizeUserFacingText(snapshot.runtime.sqliteSuspensionSummary)
        let channelValue = DiagnosticsDisplayCopy.sanitizeUserFacingText(
            "\(snapshot.runtime.flavorLabel) · \(snapshot.runtime.penChannelLabel)"
        )
        let bundleIDValue = DiagnosticsDisplayCopy.sanitizeUserFacingText(snapshot.runtime.bundleIdentifier)

        RNInsetGroupedSection(
            chrome: chrome,
            title: "Runtime & Connection"
        ) {
            // PHIL-02: Healthy stays silent; only Degraded and Critical surface exception indicators
            if snapshot.connectionHealth.showsExceptionBadge {
                HStack(spacing: 4) {
                    Image(
                        systemName: snapshot.connectionHealth == .critical
                            ? "xmark.octagon"
                            : "exclamationmark.triangle"
                    )
                    .font(.system(size: headerStatusFontSize, weight: .semibold))
                    .accessibilityHidden(true)
                    Text(snapshot.connectionHealth.rawValue)
                        .font(.system(size: headerStatusFontSize, weight: .semibold))
                }
                .foregroundStyle(exceptionColor(chrome: chrome))
            }
        } content: {
            routeRow(chrome: chrome)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            detailRow("Version", value: versionValue, chrome: chrome, tabular: true)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            detailRow("Channel", value: channelValue, chrome: chrome)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            detailRow("Bundle ID", value: bundleIDValue, chrome: chrome, lineLimit: dynamicTypeSize.isAccessibilitySize ? nil : 1)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            detailRow("Cutover Gate", value: cutoverValue, chrome: chrome)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            detailRow("SQLite Quiesce", value: sqliteValue, chrome: chrome)
        }
    }

    @ViewBuilder
    private func routeRow(chrome: RNInsetGroupedPalette) -> some View {
        let routeBadge = HStack(spacing: 6) {
            Image(systemName: snapshot.activeRouteKind.sfSymbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(routeIconColor(chrome: chrome))
                .accessibilityHidden(true)
            Text(routeSummaryText)
                .font(.system(size: rowValueFontSize, weight: .medium))
                .foregroundStyle(chrome.foregroundSecondary.color)
                .goatTabularDigits()
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }

        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Route")
                        .font(.system(size: rowTitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foreground.color)
                        .fixedSize(horizontal: false, vertical: true)
                    routeBadge
                }
            } else {
                HStack(alignment: .center, spacing: RNInsetGroupedMetrics.keyValueMinGap) {
                    Text("Route")
                        .font(.system(size: rowTitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foreground.color)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                    Spacer(minLength: RNInsetGroupedMetrics.keyValueMinGap)
                    routeBadge
                }
            }
        }
        .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
        .padding(.vertical, RNInsetGroupedMetrics.rowVerticalPadding)
        .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func detailRow(
        _ label: String,
        value: String,
        chrome: RNInsetGroupedPalette,
        tabular: Bool = false,
        lineLimit: Int? = nil
    ) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label)
                        .font(.system(size: rowTitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foreground.color)
                        .fixedSize(horizontal: false, vertical: true)
                    detailValueText(value, chrome: chrome, tabular: tabular, lineLimit: nil, alignment: .leading)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: RNInsetGroupedMetrics.keyValueMinGap) {
                    Text(label)
                        .font(.system(size: rowTitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foreground.color)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)

                    Spacer(minLength: RNInsetGroupedMetrics.keyValueMinGap)

                    detailValueText(value, chrome: chrome, tabular: tabular, lineLimit: lineLimit, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
        .padding(.vertical, RNInsetGroupedMetrics.rowVerticalPadding)
        .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func detailValueText(
        _ value: String,
        chrome: RNInsetGroupedPalette,
        tabular: Bool,
        lineLimit: Int?,
        alignment: TextAlignment
    ) -> some View {
        if tabular {
            Text(value)
                .font(.system(size: rowValueFontSize, weight: .regular))
                .foregroundStyle(chrome.foregroundMuted.color)
                .goatTabularDigits()
                .multilineTextAlignment(alignment)
                .lineLimit(lineLimit)
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(value)
                .font(.system(size: rowValueFontSize, weight: .regular))
                .foregroundStyle(chrome.foregroundMuted.color)
                .multilineTextAlignment(alignment)
                .lineLimit(lineLimit)
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var routeSummaryText: String {
        if let latency = snapshot.activeLatencyMillis {
            return "\(snapshot.activeRouteKind.rawValue) · \(latency) ms"
        }
        return snapshot.activeRouteKind.rawValue
    }

    private func routeIconColor(chrome: RNInsetGroupedPalette) -> Color {
        switch snapshot.connectionHealth {
        case .healthy:
            return chrome.healthyInk.color
        case .degraded:
            return chrome.warningInk.color
        case .critical:
            return chrome.dangerInk.color
        }
    }

    private func exceptionColor(chrome: RNInsetGroupedPalette) -> Color {
        switch snapshot.connectionHealth {
        case .healthy:
            return chrome.foregroundMuted.color
        case .degraded:
            return chrome.warningInk.color
        case .critical:
            return chrome.dangerInk.color
        }
    }
}

/// Cache breakdown inset-grouped section showing volatile vs preserved counts and flat confirmed clear row.
public struct DiagnosticsCacheHealthCardView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var headerTotalFontSize: CGFloat = RNInsetGroupedMetrics.sectionHeaderFontSize
    @ScaledMetric(relativeTo: .body) private var rowTitleFontSize: CGFloat = RNInsetGroupedMetrics.rowTitleFontSize
    @ScaledMetric(relativeTo: .subheadline) private var rowValueFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize

    public let storage: StorageCacheBreakdown
    public let isBusy: Bool
    public let onRequestClearCache: () -> Void

    public init(
        storage: StorageCacheBreakdown,
        isBusy: Bool,
        onRequestClearCache: @escaping () -> Void
    ) {
        self.storage = storage
        self.isBusy = isBusy
        self.onRequestClearCache = onRequestClearCache
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        RNInsetGroupedSection(
            chrome: chrome,
            title: "Volatile Cache & Storage",
            footer: "Clearing volatile cache preserves paired host credentials and durable workspace metadata."
        ) {
            Text(storage.formattedTotalVolatile)
                .font(.system(size: headerTotalFontSize, weight: .semibold))
                .foregroundStyle(chrome.foregroundSecondary.color)
                .goatTabularDigits()
        } content: {
            metricRow("Render cache", StorageCacheBreakdown.formatBytes(storage.volatileRenderCacheBytes), chrome: chrome)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            metricRow("Media thumbnails", StorageCacheBreakdown.formatBytes(storage.volatileMediaThumbnailBytes), chrome: chrome)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            metricRow("Offline threads", StorageCacheBreakdown.formatBytes(storage.volatileOfflineThreadsBytes), chrome: chrome)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            metricRow("Preserved durable metadata", "\(storage.durableMetadataCount) records", chrome: chrome)
            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
            metricRow("Preserved paired credentials", "\(storage.pairedMachineCredentialsCount) hosts", chrome: chrome)

            if let lastCleared = storage.lastClearedLabel {
                RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)
                metricRow("Last cleared", DiagnosticsDisplayCopy.sanitizeUserFacingText(lastCleared), chrome: chrome)
            }

            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)

            RNGroupedActionRow(
                chrome: chrome,
                title: "Clear Volatile Cache",
                systemImage: "trash",
                isDestructive: true,
                isDisabled: isBusy || storage.totalVolatileBytes == 0,
                accessibilityHintText: storage.totalVolatileBytes == 0
                    ? "Volatile cache is already empty."
                    : "Prompts for confirmation before deleting volatile cache while preserving paired credentials.",
                action: onRequestClearCache
            )
        }
    }

    @ViewBuilder
    private func metricRow(
        _ title: String,
        _ value: String,
        chrome: RNInsetGroupedPalette
    ) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: rowTitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foreground.color)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(value)
                        .font(.system(size: rowValueFontSize, weight: .regular))
                        .foregroundStyle(chrome.foregroundMuted.color)
                        .goatTabularDigits()
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: RNInsetGroupedMetrics.keyValueMinGap) {
                    Text(title)
                        .font(.system(size: rowTitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foreground.color)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: RNInsetGroupedMetrics.keyValueMinGap)
                    Text(value)
                        .font(.system(size: rowValueFontSize, weight: .regular))
                        .foregroundStyle(chrome.foregroundMuted.color)
                        .goatTabularDigits()
                        .fixedSize(horizontal: true, vertical: false)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
        .padding(.vertical, RNInsetGroupedMetrics.rowVerticalPadding)
        .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Redacted log preview + flat RN copy/export action rows obeying `PHIL-01` (zero nested boxes or pill buttons)
/// and `PHIL-03` (monochrome lock shield).
public struct DiagnosticsExportCardView: View {
    @Environment(\.goatPalette) private var palette
    @ScaledMetric(relativeTo: .subheadline) private var rowSubtitleFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize
    @ScaledMetric(relativeTo: .caption) private var monoLogFontSize: CGFloat = RNInsetGroupedMetrics.monoLogFontSize

    public let logs: [DiagnosticsLogEntry]
    public let lastExport: RedactedDiagnosticsExport?
    public let isBusy: Bool
    public let onCopyBundle: () -> Void
    public let onExportBundle: () -> Void

    public init(
        logs: [DiagnosticsLogEntry],
        lastExport: RedactedDiagnosticsExport?,
        isBusy: Bool,
        onCopyBundle: @escaping () -> Void,
        onExportBundle: @escaping () -> Void
    ) {
        self.logs = logs
        self.lastExport = lastExport
        self.isBusy = isBusy
        self.onCopyBundle = onCopyBundle
        self.onExportBundle = onExportBundle
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        RNInsetGroupedSection(
            chrome: chrome,
            title: "Redacted Diagnostics Bundle",
            titleSymbol: "lock.shield",
            footer: "All Authorization headers, pair codes, signatures, cookies, API keys, URL credentials, and private keys are scrubbed fail-closed before copy or export."
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if logs.isEmpty {
                    Text("No recent diagnostic log entries.")
                        .font(.system(size: rowSubtitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foregroundMuted.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(logs) { entry in
                        let cleanTimestamp = DiagnosticsDisplayCopy.sanitizeUserFacingText(entry.timestampLabel)
                        let cleanSubsystem = DiagnosticsDisplayCopy.sanitizeUserFacingText(entry.subsystem)
                        let cleanMessage = DiagnosticsDisplayCopy.sanitizeUserFacingText(entry.message)
                        Text("[\(cleanTimestamp)] [\(cleanSubsystem)] \(cleanMessage)")
                            .font(.system(size: monoLogFontSize, weight: .regular, design: .monospaced))
                            .foregroundStyle(chrome.foregroundSecondary.color)
                            .goatTabularDigits()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let lastExport {
                    let cleanFilename = DiagnosticsDisplayCopy.sanitizeUserFacingText(lastExport.filename)
                    Text("Ready: \(cleanFilename) (\(lastExport.lineCount) lines)")
                        .font(.system(size: rowSubtitleFontSize, weight: .medium))
                        .foregroundStyle(chrome.healthyInk.color)
                        .goatTabularDigits()
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
            .padding(.vertical, 14)

            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset)

            RNGroupedActionRow(
                chrome: chrome,
                title: "Copy Redacted",
                systemImage: "doc.on.doc",
                isDestructive: false,
                isDisabled: isBusy,
                accessibilityHintText: "Copies the verified redacted diagnostics bundle to the clipboard.",
                action: onCopyBundle
            )

            RNInsetHairline(chrome: chrome, leadingInset: RNInsetGroupedMetrics.iconHairlineLeadingInset)

            RNGroupedActionRow(
                chrome: chrome,
                title: "Export Bundle",
                systemImage: "square.and.arrow.up",
                isDestructive: false,
                isDisabled: isBusy,
                accessibilityHintText: "Prepares a sanitized redacted diagnostics file for sharing.",
                action: onExportBundle
            )
        }
    }
}
