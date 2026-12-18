import SwiftUI

/// Overview metrics card rendered BEFORE the machine list (PHIL-07: data before lists).
/// Uses monochrome tabular numerals; chromatic warning tint appears only when attentionCount > 0 (PHIL-02, PHIL-03).
/// Adapts from a 4-column bar to a 2-column grid at accessibility Dynamic Type sizes without shrinking text.
public struct MachinesSummaryMetricsCard: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    public let snapshot: MachinesSnapshot

    public init(snapshot: MachinesSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 12
                ) {
                    metricColumn(label: "Hosts", count: snapshot.hosts.count, tint: palette.foreground.color)
                    metricColumn(label: "Online", count: snapshot.onlineCount, tint: palette.foreground.color)
                    metricColumn(label: "Direct", count: snapshot.directRouteCount, tint: palette.foreground.color)
                    metricColumn(
                        label: "Attention",
                        count: snapshot.attentionCount,
                        tint: snapshot.attentionCount > 0 ? palette.warning.color : palette.foregroundMuted.color
                    )
                }
            } else {
                HStack(spacing: 12) {
                    metricColumn(label: "Hosts", count: snapshot.hosts.count, tint: palette.foreground.color)
                    Divider().frame(height: 30).overlay(palette.border.color)
                    metricColumn(label: "Online", count: snapshot.onlineCount, tint: palette.foreground.color)
                    Divider().frame(height: 30).overlay(palette.border.color)
                    metricColumn(label: "Direct", count: snapshot.directRouteCount, tint: palette.foreground.color)
                    Divider().frame(height: 30).overlay(palette.border.color)
                    metricColumn(
                        label: "Attention",
                        count: snapshot.attentionCount,
                        tint: snapshot.attentionCount > 0 ? palette.warning.color : palette.foregroundMuted.color
                    )
                }
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity)
        .goatCardStyle(palette)
    }

    private func metricColumn(label: String, count: Int, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(.headline)
                .foregroundStyle(tint)
                .goatTabularDigits()
            Text(label)
                .font(.caption)
                .foregroundStyle(palette.foregroundMuted.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(count) \(label)")
    }
}

/// Multi-host card obeying PHIL-01..05 and Dynamic Type accessibility:
/// - Selected host is marked ONCE by tonal surface fill only (no fill+border+checkmark or "Active" pill).
/// - Normal `.online` hosts stay silent (no green dot or "Online" badge); exceptions surface with icon + text.
/// - Invariant 4-slot action layout adapts cleanly to a 2x2 grid at accessibility Dynamic Type sizes with >= 44x44pt hit targets.
public struct MachineHostCardView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    public let host: MachineHostItem
    public let isBusy: Bool
    public let onSelect: () -> Void
    public let onSetHome: () -> Void
    public let onReconnect: () -> Void
    public let onForget: () -> Void

    public init(
        host: MachineHostItem,
        isBusy: Bool,
        onSelect: @escaping () -> Void,
        onSetHome: @escaping () -> Void,
        onReconnect: @escaping () -> Void,
        onForget: @escaping () -> Void
    ) {
        self.host = host
        self.isBusy = isBusy
        self.onSelect = onSelect
        self.onSetHome = onSetHome
        self.onReconnect = onReconnect
        self.onForget = onForget
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(host.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(palette.foreground.color)
                        if host.isHomeHost {
                            Text("· Home")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(palette.foregroundMuted.color)
                        }
                    }
                    Text("\(host.osLabel) · \(host.hostAddress)")
                        .font(.footnote)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                // PHIL-02: Default `.online` state is silent; surface non-online exception states with icon + text
                if host.showsExceptionStatusBadge {
                    HStack(spacing: 4) {
                        Image(systemName: exceptionSymbol)
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(host.statusDisplayLabel)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(exceptionColor)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    routeLabelView
                    Spacer(minLength: 6)
                    workloadCountView
                }
                VStack(alignment: .leading, spacing: 4) {
                    routeLabelView
                    workloadCountView
                }
            }

            Divider().overlay(palette.border.color)

            // PHIL-04 & PHIL-05: Invariant 4-slot monochrome action controls (adapts cleanly to 2x2 grid at a11y sizes)
            if dynamicTypeSize.isAccessibilitySize {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                    spacing: 8
                ) {
                    selectActionButton
                    homeActionButton
                    reconnectActionButton
                    forgetActionButton
                }
            } else {
                HStack(spacing: 4) {
                    selectActionButton
                    homeActionButton
                    reconnectActionButton
                    forgetActionButton
                }
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        // PHIL-01: Selected machine marked ONCE by tonal fill only (no extra border accent, no checkmark, no "Active" pill)
        .background(host.isSelected ? palette.groupedCard.color : palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: GoatTokens.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: GoatTokens.Radius.card, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(cardAccessibilitySummary)
    }

    private var routeLabelView: some View {
        HStack(spacing: 5) {
            Image(systemName: host.routeKind.sfSymbol)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.iconMuted.color)
                .accessibilityHidden(true)
            Text(routeSummaryText)
                .font(.footnote)
                .foregroundStyle(palette.foreground.color)
                .goatTabularDigits()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var workloadCountView: some View {
        Text("\(host.activeBotCount) bots · \(host.activeThreadCount) threads")
            .font(.footnote)
            .foregroundStyle(palette.foregroundMuted.color)
            .goatTabularDigits()
            .fixedSize(horizontal: false, vertical: true)
    }

    private var selectActionButton: some View {
        actionButton(
            title: "Select",
            systemImage: "arrow.right.circle",
            isDisabled: isBusy || host.isSelected,
            isDestructive: false,
            accessibilityLabel: "Select \(host.name)",
            accessibilityHint: host.isSelected ? "Already selected." : "Switch active machine to \(host.name).",
            action: onSelect
        )
    }

    private var homeActionButton: some View {
        actionButton(
            title: "Home",
            systemImage: "house",
            isDisabled: isBusy || host.isHomeHost,
            isDestructive: false,
            accessibilityLabel: "Set \(host.name) as Home host",
            accessibilityHint: host.isHomeHost ? "Already designated as Home host." : "Designate \(host.name) as Home host.",
            action: onSetHome
        )
    }

    private var reconnectActionButton: some View {
        actionButton(
            title: "Reconnect",
            systemImage: "arrow.triangle.2.circlepath",
            isDisabled: isBusy || host.status == .online,
            isDestructive: false,
            accessibilityLabel: "Reconnect \(host.name)",
            accessibilityHint: host.status == .online ? "Already connected." : "Attempt reconnection to \(host.name).",
            action: onReconnect
        )
    }

    private var forgetActionButton: some View {
        actionButton(
            title: "Forget",
            systemImage: "trash",
            isDisabled: isBusy,
            isDestructive: true,
            accessibilityLabel: "Forget \(host.name)",
            accessibilityHint: "Prompts for confirmation before detaching \(host.name).",
            action: onForget
        )
    }

    private func actionButton(
        title: String,
        systemImage: String,
        isDisabled: Bool,
        isDestructive: Bool,
        accessibilityLabel: String,
        accessibilityHint: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.footnote.weight(.medium))
                Text(title)
                    .font(.caption.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isDestructive ? palette.danger.color : palette.foreground.color)
            .opacity(isDisabled ? 0.35 : 1.0)
            .frame(
                minWidth: GoatTokens.Layout.minTouchTarget,
                maxWidth: .infinity,
                minHeight: GoatTokens.Layout.minTouchTarget
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }

    private var routeSummaryText: String {
        if let latencyMillis = host.latencyMillis {
            return "\(host.routeKind.rawValue) · \(latencyMillis) ms"
        }
        return host.routeKind.rawValue
    }

    private var cardAccessibilitySummary: String {
        var parts = [host.name]
        if host.isSelected { parts.append("Selected") }
        if host.isHomeHost { parts.append("Home host") }
        if host.showsExceptionStatusBadge { parts.append(host.statusDisplayLabel) }
        parts.append(routeSummaryText)
        return parts.joined(separator: ", ")
    }

    private var exceptionSymbol: String {
        switch host.status {
        case .online: return "checkmark"
        case .connecting: return "arrow.triangle.2.circlepath"
        case .degraded: return "exclamationmark.triangle"
        case .offline: return "wifi.slash"
        case .authExpired: return "key.slash"
        }
    }

    private var exceptionColor: Color {
        switch host.status {
        case .online:
            return palette.foregroundMuted.color
        case .connecting, .degraded:
            return palette.warning.color
        case .offline:
            return palette.foregroundMuted.color
        case .authExpired:
            return palette.danger.color
        }
    }
}

/// Reversible card listing forgotten machines that can be re-added with one tap.
public struct ForgottenMachineRowView: View {
    @Environment(\.goatPalette) private var palette
    public let host: MachineHostItem
    public let isBusy: Bool
    public let onReAdd: () -> Void

    public init(host: MachineHostItem, isBusy: Bool, onReAdd: @escaping () -> Void) {
        self.host = host
        self.isBusy = isBusy
        self.onReAdd = onReAdd
    }

    public var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(host.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.foreground.color)
                Text("\(host.routeKind.rawValue) · \(host.hostAddress)")
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(action: onReAdd) {
                Label("Re-add", systemImage: "plus.circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.foreground.color)
                    .opacity(isBusy ? 0.4 : 1.0)
                    .padding(.horizontal, 10)
                    .frame(
                        minWidth: GoatTokens.Layout.minTouchTarget,
                        minHeight: GoatTokens.Layout.minTouchTarget
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityLabel("Re-add \(host.name)")
            .accessibilityHint("Restores \(host.name) to your connected machines.")
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette)
    }
}
