import SwiftUI

/// Runtime, connection, and cutover health overview card obeying PHIL-01..03:
/// - Default `.healthy` state is silent (no green "Healthy" badge); `.degraded`/`.critical` surface with icon + label.
/// - Clean inline route metadata without nested bordered pill badges inside the card.
public struct DiagnosticsRuntimeCardView: View {
    @Environment(\.goatPalette) private var palette
    public let snapshot: DiagnosticsBundleSnapshot

    public init(snapshot: DiagnosticsBundleSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Runtime & Connection Health")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 6)
                // PHIL-02: Healthy stays silent; only Degraded and Critical surface exception indicators
                if snapshot.connectionHealth.showsExceptionBadge {
                    HStack(spacing: 4) {
                        Image(systemName: snapshot.connectionHealth == .critical ? "xmark.octagon" : "exclamationmark.triangle")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(snapshot.connectionHealth.rawValue)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(exceptionColor)
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: snapshot.activeRouteKind.sfSymbol)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.iconMuted.color)
                        .accessibilityHidden(true)
                    Text(routeSummaryText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(palette.foreground.color)
                        .goatTabularDigits()
                }
                Spacer(minLength: 6)
                Text("v\(snapshot.runtime.appVersion) (\(snapshot.runtime.buildNumber))")
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
            }

            Divider().overlay(palette.border.color)

            detailRow("Channel", value: "\(snapshot.runtime.flavorLabel) · \(snapshot.runtime.penChannelLabel)")
            detailRow("Bundle ID", value: snapshot.runtime.bundleIdentifier)
            detailRow("Cutover Gate", value: snapshot.cutoverPhaseLabel)
            detailRow("SQLite Quiesce", value: snapshot.runtime.sqliteSuspensionSummary)
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(palette.foregroundMuted.color)
            Spacer(minLength: 8)
            Text(value)
                .font(.footnote)
                .foregroundStyle(palette.foreground.color)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private var routeSummaryText: String {
        if let latency = snapshot.activeLatencyMillis {
            return "\(snapshot.activeRouteKind.rawValue) · \(latency) ms"
        }
        return snapshot.activeRouteKind.rawValue
    }

    private var exceptionColor: Color {
        switch snapshot.connectionHealth {
        case .healthy:
            return palette.foregroundMuted.color
        case .degraded:
            return palette.warning.color
        case .critical:
            return palette.danger.color
        }
    }
}

/// Cache breakdown card showing volatile vs durable counts and confirmed clear action.
public struct DiagnosticsCacheHealthCardView: View {
    @Environment(\.goatPalette) private var palette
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Volatile Cache & Storage")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(storage.formattedTotalVolatile)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                    .goatTabularDigits()
            }

            metricRow("Render cache", StorageCacheBreakdown.formatBytes(storage.volatileRenderCacheBytes))
            metricRow("Media thumbnails", StorageCacheBreakdown.formatBytes(storage.volatileMediaThumbnailBytes))
            metricRow("Offline threads", StorageCacheBreakdown.formatBytes(storage.volatileOfflineThreadsBytes))

            Divider().overlay(palette.border.color)

            metricRow("Preserved durable metadata", "\(storage.durableMetadataCount) records")
            metricRow("Preserved paired credentials", "\(storage.pairedMachineCredentialsCount) hosts")
            if let lastCleared = storage.lastClearedLabel {
                metricRow("Last cleared", lastCleared)
            }

            GoatSecondaryButton(
                "Clear Volatile Cache",
                systemImage: "trash",
                isDestructive: true,
                isFullWidth: true,
                isDisabled: isBusy || storage.totalVolatileBytes == 0,
                action: onRequestClearCache
            )
            .accessibilityHint(
                storage.totalVolatileBytes == 0
                    ? "Volatile cache is already empty."
                    : "Prompts for confirmation before deleting volatile cache while preserving paired credentials."
            )
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
    }

    private func metricRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.footnote)
                .foregroundStyle(palette.foregroundMuted.color)
            Spacer(minLength: 8)
            Text(value)
                .font(.footnote)
                .foregroundStyle(palette.foreground.color)
                .goatTabularDigits()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Redacted log preview + copy/export bundle actions obeying PHIL-01 (no nested log box inside card)
/// and PHIL-03 (monochrome lock shield).
public struct DiagnosticsExportCardView: View {
    @Environment(\.goatPalette) private var palette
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
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Redacted Diagnostics Bundle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Image(systemName: "lock.shield")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
            Text("All Authorization headers, pair codes, signatures, cookies, API keys, URL credentials, and private keys are scrubbed fail-closed before copy or export.")
                .font(.footnote)
                .foregroundStyle(palette.foregroundMuted.color)
                .fixedSize(horizontal: false, vertical: true)

            Divider().overlay(palette.border.color)

            VStack(alignment: .leading, spacing: 6) {
                if logs.isEmpty {
                    Text("No recent diagnostic log entries.")
                        .font(.footnote)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(logs) { entry in
                        Text("[\(entry.timestampLabel)] [\(entry.subsystem)] \(entry.message)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(palette.foreground.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let lastExport {
                Text("Ready: \(lastExport.filename) (\(lastExport.lineCount) lines)")
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
            }

            HStack(spacing: 8) {
                GoatPrimaryButton(
                    "Copy Redacted",
                    systemImage: "doc.on.doc",
                    isFullWidth: true,
                    isDisabled: isBusy,
                    action: onCopyBundle
                )
                .accessibilityHint("Copies the verified redacted diagnostics bundle to the clipboard.")
                GoatSecondaryButton(
                    "Export Bundle",
                    systemImage: "square.and.arrow.up",
                    isFullWidth: true,
                    isDisabled: isBusy,
                    action: onExportBundle
                )
                .accessibilityHint("Prepares a sanitized redacted diagnostics file for sharing.")
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
    }
}
