import SwiftUI

/// Compact notifications overview summary rendered BEFORE the inbox list (PHIL-07).
/// Adapts vertically at accessibility Dynamic Type sizes without shrinking labels below floor.
public struct NotificationsSummaryMetricsCard: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    public let snapshot: NotificationsSnapshot

    public init(snapshot: NotificationsSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    metricRow(
                        label: "Unread",
                        count: snapshot.unreadCount,
                        tint: snapshot.unreadCount > 0 ? palette.focus.color : palette.foregroundMuted.color
                    )
                    Divider().overlay(palette.border.color)
                    metricRow(label: "Approvals", count: snapshot.approvalsCount, tint: palette.foreground.color)
                    Divider().overlay(palette.border.color)
                    metricRow(label: "Muted", count: snapshot.mutedCount, tint: palette.foregroundMuted.color)
                }
            } else {
                HStack(spacing: 12) {
                    metricColumn(
                        label: "Unread",
                        count: snapshot.unreadCount,
                        tint: snapshot.unreadCount > 0 ? palette.focus.color : palette.foregroundMuted.color
                    )
                    Divider().frame(height: 30).overlay(palette.border.color)
                    metricColumn(
                        label: "Approvals",
                        count: snapshot.approvalsCount,
                        tint: palette.foreground.color
                    )
                    Divider().frame(height: 30).overlay(palette.border.color)
                    metricColumn(
                        label: "Muted",
                        count: snapshot.mutedCount,
                        tint: palette.foregroundMuted.color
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

    private func metricRow(label: String, count: Int, tint: Color) -> some View {
        HStack {
            Text(label)
                .font(.footnote)
                .foregroundStyle(palette.foregroundMuted.color)
            Spacer(minLength: 8)
            Text("\(count)")
                .font(.headline)
                .foregroundStyle(tint)
                .goatTabularDigits()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(count) \(label)")
    }
}

/// Interactive notification row obeying PHIL-01..05 and Dynamic Type accessibility:
/// - Zero nested icon boxes or bordered capsule buttons inside the card.
/// - Unread uses `--signal-needs` (`palette.focus`); read items stay silent.
/// - Invariant 3-slot monochrome action bar stacks cleanly at accessibility sizes with >= 44x44pt hit targets.
public struct NotificationInboxCardView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    public let item: NotificationInboxItem
    public let isBusy: Bool
    public let onOpen: () -> Void
    public let onToggleRead: () -> Void
    public let onToggleMute: () -> Void

    public init(
        item: NotificationInboxItem,
        isBusy: Bool,
        onOpen: @escaping () -> Void,
        onToggleRead: @escaping () -> Void,
        onToggleMute: @escaping () -> Void
    ) {
        self.item = item
        self.isBusy = isBusy
        self.onOpen = onOpen
        self.onToggleRead = onToggleRead
        self.onToggleMute = onToggleMute
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.category.sfSymbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(categoryColor)
                    .frame(width: 22, alignment: .center)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if !item.isRead {
                            Circle()
                                .fill(palette.focus.color)
                                .frame(width: 7, height: 7)
                                .accessibilityHidden(true)
                        }
                        Text(item.title)
                            .font(.body.weight(item.isRead ? .medium : .semibold))
                            .foregroundStyle(palette.foreground.color)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(item.body)
                        .font(.footnote)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 5 : 3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Text(item.ageLabel)
                    .font(.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
            }

            HStack(spacing: 6) {
                Text("\(item.category.rawValue) · \(item.sourceLabel) · \(item.machineName)")
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                if item.requiresBiometricApproval {
                    Image(systemName: "faceid")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.focus.color)
                        .accessibilityLabel("Requires biometric approval")
                }
                Spacer()
            }

            Divider().overlay(palette.border.color)

            // PHIL-04 & PHIL-05: Invariant 3-slot flat monochrome action bar (adapts cleanly at a11y sizes)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    openButton
                    Divider().overlay(palette.border.color)
                    readButton
                    Divider().overlay(palette.border.color)
                    muteButton
                }
            } else {
                HStack(spacing: 4) {
                    openButton
                    Divider().frame(height: 20).overlay(palette.border.color)
                    readButton
                    Divider().frame(height: 20).overlay(palette.border.color)
                    muteButton
                }
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            "\(item.isRead ? "" : "Unread, ")\(item.category.rawValue): \(item.title), from \(item.sourceLabel), \(item.ageLabel)"
        )
    }

    private var openButton: some View {
        actionButton(
            title: "Open",
            systemImage: "arrow.up.right",
            isEmphasized: true,
            accessibilityLabel: "Open \(item.title)",
            action: onOpen
        )
    }

    private var readButton: some View {
        actionButton(
            title: item.isRead ? "Unread" : "Mark Read",
            systemImage: item.isRead ? "envelope.badge" : "envelope.open",
            isEmphasized: false,
            accessibilityLabel: item.isRead ? "Mark \(item.title) unread" : "Mark \(item.title) read",
            action: onToggleRead
        )
    }

    private var muteButton: some View {
        actionButton(
            title: item.isMuted ? "Unmute" : "Mute",
            systemImage: item.isMuted ? "bell" : "bell.slash",
            isEmphasized: false,
            accessibilityLabel: item.isMuted ? "Unmute \(item.sourceLabel)" : "Mute \(item.sourceLabel)",
            action: onToggleMute
        )
    }

    private func actionButton(
        title: String,
        systemImage: String,
        isEmphasized: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(isEmphasized ? .semibold : .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(palette.foreground.color)
            .opacity(isBusy ? 0.4 : 1.0)
            .frame(
                minWidth: GoatTokens.Layout.minTouchTarget,
                maxWidth: .infinity,
                minHeight: GoatTokens.Layout.minTouchTarget
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityLabel(accessibilityLabel)
    }

    private var categoryColor: Color {
        switch item.category {
        case .approval:
            return palette.focus.color
        case .runAlert:
            return palette.warning.color
        case .mention:
            return palette.icon.color
        case .system:
            return palette.iconMuted.color
        }
    }
}
