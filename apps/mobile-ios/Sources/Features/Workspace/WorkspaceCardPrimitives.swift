import SwiftUI

/// Borderless recessed capsule action button for secondary actions inside `.goatCardStyle` cards (`PHIL-01`, `INV-03`).
/// Eliminates nested pill borders inside bordered cards while preserving the `44pt` touch floor.
struct GoatCardActionButton: View {
    @Environment(\.goatPalette) private var palette
    let title: String
    let systemImage: String?
    let isDestructive: Bool
    let isFullWidth: Bool
    let isDisabled: Bool
    let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = nil,
        isDestructive: Bool = false,
        isFullWidth: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.isFullWidth = isFullWidth
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .medium))
                }
                Text(title)
                    .font(GoatTokens.Typography.pill)
            }
            .foregroundStyle(isDestructive ? palette.danger.color : palette.foreground.color)
            .padding(.horizontal, 14)
            .frame(maxWidth: isFullWidth ? .infinity : nil)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            .background(palette.groupedCard.color)
            .clipShape(Capsule())
            .opacity(isDisabled ? 0.45 : 1.0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

/// Borderless recessed circular icon button for compact icon actions inside `.goatCardStyle` cards (`PHIL-01`, `INV-03`).
struct GoatCardIconButton: View {
    @Environment(\.goatPalette) private var palette
    let systemImage: String
    let accessibilityLabel: String
    let isDisabled: Bool
    let action: () -> Void

    init(
        systemImage: String,
        accessibilityLabel: String,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(palette.icon.color)
                .frame(width: GoatTokens.Layout.minTouchTarget, height: GoatTokens.Layout.minTouchTarget)
                .background(palette.groupedCard.color)
                .clipShape(Circle())
                .opacity(isDisabled ? 0.45 : 1.0)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Unified flat choice row for Settings cards (`PHIL-01`, `PHIL-05`):
/// zero nested fills/borders and a single right-aligned monochrome checkmark when selected.
struct GoatFlatChoiceRow: View {
    @Environment(\.goatPalette) private var palette
    let title: String
    let subtitle: String?
    let isSelected: Bool
    let action: () -> Void

    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(palette.foreground.color)
                    if let subtitle {
                        Text(subtitle)
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.primary.color)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 6)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Borderless recessed route indicator for use inside `.goatCardStyle` cards (`PHIL-01`, `INV-03`).
/// Mirrors `GoatRouteBadge` telemetry without nesting an inner capsule border inside a bordered card.
struct GoatCardRouteBadge: View {
    @Environment(\.goatPalette) private var palette
    let routeKind: ConnectionRouteKind
    let latencyMillis: Int?

    init(routeKind: ConnectionRouteKind, latencyMillis: Int? = nil) {
        self.routeKind = routeKind
        self.latencyMillis = latencyMillis
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: routeKind.sfSymbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(routeColor)
                .accessibilityHidden(true)
            Text(routeKind.rawValue)
                .font(GoatTokens.Typography.badge)
                .foregroundStyle(palette.foreground.color)
                .lineLimit(1)
            if let latencyMillis {
                Text("\(latencyMillis)ms")
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
                    .lineLimit(1)
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(palette.groupedCard.color)
        .clipShape(Capsule())
        .layoutPriority(1)
    }

    private var routeColor: Color {
        switch routeKind {
        case .directLAN, .tailscaleDirect:
            return palette.statusOnline.color
        case .penRelay:
            return palette.focus.color
        }
    }
}
