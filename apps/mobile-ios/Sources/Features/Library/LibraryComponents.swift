import SwiftUI

/// Connected machines management card inside Library / Settings.
public struct ConnectedMachinesSettingsCard: View {
    @Environment(\.goatPalette) private var palette
    public let machines: [MachineSummary]
    public let activeMachineID: String?
    public let onManageHosts: () -> Void
    public let onPairNew: () -> Void

    public init(
        machines: [MachineSummary],
        activeMachineID: String?,
        onManageHosts: @escaping () -> Void,
        onPairNew: @escaping () -> Void
    ) {
        self.machines = machines
        self.activeMachineID = activeMachineID
        self.onManageHosts = onManageHosts
        self.onPairNew = onPairNew
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Connected machines")
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
                Spacer()
                Text("\(machines.count)")
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
            }

            if machines.isEmpty {
                Text("No paired machines yet. Pair a computer to sync bots and threads.")
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
            } else {
                ForEach(machines) { machine in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(statusColor(machine.status))
                            .frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(machine.name)
                                .font(GoatTokens.Typography.pill)
                                .foregroundStyle(palette.foreground.color)
                                .lineLimit(1)
                            Text(machine.hostAddress.isEmpty ? machine.transportLabel : machine.hostAddress)
                                .font(GoatTokens.Typography.mono)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        GoatCardRouteBadge(routeKind: machine.routeKind, latencyMillis: machine.latencyMillis)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(machine.name), \(machine.status.rawValue), \(machine.routeKind.rawValue)")
                }
            }

            HStack(spacing: 8) {
                GoatPrimaryButton("Pair machine", systemImage: "plus", action: onPairNew)
                GoatCardActionButton("Switch / Manage", systemImage: "desktopcomputer", action: onManageHosts)
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette)
    }

    private func statusColor(_ status: MachineConnectionStatus) -> Color {
        switch status {
        case .online:
            return palette.statusOnline.color
        case .connecting, .degraded:
            return palette.attention.color
        case .offline, .authExpired:
            return palette.danger.color
        }
    }
}

/// Notification privacy card enforcing `safe_generic` lock-screen default.
public struct NotificationPrivacySettingsCard: View {
    @Environment(\.goatPalette) private var palette
    public let selectedMode: NotificationPrivacyMode
    public let onSelectMode: (NotificationPrivacyMode) -> Void

    public init(
        selectedMode: NotificationPrivacyMode,
        onSelectMode: @escaping (NotificationPrivacyMode) -> Void
    ) {
        self.selectedMode = selectedMode
        self.onSelectMode = onSelectMode
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "bell.badge")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.icon.color)
                Text("Lock-screen notification privacy")
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
            }

            VStack(alignment: .leading, spacing: 2) {
                ForEach(NotificationPrivacyMode.allCases) { mode in
                    GoatFlatChoiceRow(
                        title: mode.displayTitle,
                        subtitle: mode.explanation,
                        isSelected: selectedMode == mode
                    ) {
                        onSelectMode(mode)
                    }
                }
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette)
    }
}

/// Appearance preference selector (`System` / `Light` / `Dark`).
public struct AppearanceSettingsCard: View {
    @Environment(\.goatPalette) private var palette
    public let selectedPreference: AppearancePreference
    public let onSelect: (AppearancePreference) -> Void

    public init(
        selectedPreference: AppearancePreference,
        onSelect: @escaping (AppearancePreference) -> Void
    ) {
        self.selectedPreference = selectedPreference
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Appearance")
                .font(GoatTokens.Typography.sectionTitle)
                .foregroundStyle(palette.foreground.color)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(AppearancePreference.allCases) { preference in
                    GoatFlatChoiceRow(
                        title: preference.rawValue,
                        isSelected: selectedPreference == preference
                    ) {
                        onSelect(preference)
                    }
                }
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette)
    }
}

/// Storage inspection and volatile cache clearing card (preserves durable credentials & metadata).
public struct StorageAndCacheCard: View {
    @Environment(\.goatPalette) private var palette
    public let storage: StorageCacheBreakdown
    public let clearState: VolatileCacheClearState
    public let onClearVolatileCache: () -> Void

    public init(
        storage: StorageCacheBreakdown,
        clearState: VolatileCacheClearState,
        onClearVolatileCache: @escaping () -> Void
    ) {
        self.storage = storage
        self.clearState = clearState
        self.onClearVolatileCache = onClearVolatileCache
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Storage & volatile cache")
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
                Spacer()
                Text(storage.formattedTotalVolatile)
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foreground.color)
                    .goatTabularDigits()
            }

            metricRow("Render cache", StorageCacheBreakdown.formatBytes(storage.volatileRenderCacheBytes))
            metricRow("Media thumbnails", StorageCacheBreakdown.formatBytes(storage.volatileMediaThumbnailBytes))
            metricRow("Offline thread cache", StorageCacheBreakdown.formatBytes(storage.volatileOfflineThreadsBytes))

            Divider().overlay(palette.border.color)

            Text("Durable metadata preserved: \(storage.durableMetadataCount) records, \(storage.pairedMachineCredentialsCount) paired host credential(s).")
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
                .goatTabularDigits()

            if case .cleared(let preserved) = clearState {
                Text("Volatile cache cleared. \(preserved) durable metadata record(s) stayed intact.")
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
            } else if let lastCleared = storage.lastClearedLabel {
                Text(lastCleared)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
            }

            GoatCardActionButton(
                clearState == .clearing ? "Clearing..." : "Clear volatile cache",
                systemImage: "trash",
                isDestructive: true,
                isDisabled: clearState == .clearing || storage.totalVolatileBytes == 0,
                action: onClearVolatileCache
            )
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette)
    }

    private func metricRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
            Spacer()
            Text(value)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foreground.color)
                .goatTabularDigits()
        }
    }
}

/// Diagnostics & build info card showing version, flavor, Pen channel, route, and cutover state.
public struct DiagnosticsAndBuildCard: View {
    @Environment(\.goatPalette) private var palette
    public let diagnostics: DiagnosticsSnapshot
    public let cutoverState: KeychainCutoverMigrationState
    public let onRetryCutover: () -> Void

    public init(
        diagnostics: DiagnosticsSnapshot,
        cutoverState: KeychainCutoverMigrationState,
        onRetryCutover: @escaping () -> Void
    ) {
        self.diagnostics = diagnostics
        self.cutoverState = cutoverState
        self.onRetryCutover = onRetryCutover
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Diagnostics & build")
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
                Spacer()
                Text(diagnostics.penChannelLabel)
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.groupedCard.color)
                    .clipShape(Capsule())
            }

            infoRow("Version", "\(diagnostics.appVersion) (\(diagnostics.buildNumber))")
            infoRow("Flavor", diagnostics.flavorLabel)
            infoRow("Bundle ID", diagnostics.bundleIdentifier, mono: true)
            infoRow("Active route", diagnostics.activeRouteSummary)
            infoRow("Keychain cutover", cutoverState.statusLabel)
            infoRow("SQLite quiesce", diagnostics.sqliteSuspensionSummary)

            if cutoverState.needsAttentionBanner {
                GoatCardActionButton("Retry Keychain cutover", systemImage: "arrow.clockwise", action: onRetryCutover)
                    .padding(.top, 4)
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette)
    }

    private func infoRow(_ label: String, _ value: String, mono: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
            Spacer(minLength: 8)
            Text(value)
                .font(mono ? GoatTokens.Typography.mono : GoatTokens.Typography.caption)
                .foregroundStyle(palette.foreground.color)
                .multilineTextAlignment(.trailing)
                .goatTabularDigits()
        }
    }
}
