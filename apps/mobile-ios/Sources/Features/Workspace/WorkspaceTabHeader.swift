import SwiftUI

/// Shared `52pt` top header across Bots, Threads, Inbox, and Library tabs so tab switches never shift chrome.
/// Mirrors `apps/mobile/src/features/workspace/WorkspaceTabHeader.tsx:21-91` 1:1 (zero full-width bottom divider).
public struct WorkspaceTabHeader<CenterContent: View, BottomContent: View>: View {
    @Environment(\.goatPalette) private var palette

    public let accountInitials: String
    public let trailingSymbol: String
    public let trailingAccessibilityLabel: String
    public let onAccountTap: () -> Void
    public let onTrailingTap: () -> Void
    @ViewBuilder public let center: () -> CenterContent
    @ViewBuilder public let bottomContent: () -> BottomContent

    public init(
        accountInitials: String,
        trailingSymbol: String,
        trailingAccessibilityLabel: String,
        onAccountTap: @escaping () -> Void,
        onTrailingTap: @escaping () -> Void,
        @ViewBuilder center: @escaping () -> CenterContent,
        @ViewBuilder bottomContent: @escaping () -> BottomContent
    ) {
        self.accountInitials = accountInitials
        self.trailingSymbol = trailingSymbol
        self.trailingAccessibilityLabel = trailingAccessibilityLabel
        self.onAccountTap = onAccountTap
        self.onTrailingTap = onTrailingTap
        self.center = center
        self.bottomContent = bottomContent
    }

    public init(
        accountInitials: String,
        trailingSymbol: String,
        trailingAccessibilityLabel: String,
        onAccountTap: @escaping () -> Void,
        onTrailingTap: @escaping () -> Void,
        @ViewBuilder center: @escaping () -> CenterContent
    ) where BottomContent == EmptyView {
        self.init(
            accountInitials: accountInitials,
            trailingSymbol: trailingSymbol,
            trailingAccessibilityLabel: trailingAccessibilityLabel,
            onAccountTap: onAccountTap,
            onTrailingTap: onTrailingTap,
            center: center,
            bottomContent: { EmptyView() }
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onAccountTap) {
                    ZStack(alignment: .leading) {
                        Text(accountInitials)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(palette.primaryForeground.color)
                            .frame(width: 38, height: 38)
                            .background(palette.primary.color)
                            .clipShape(Circle())
                    }
                    .frame(
                        width: GoatTokens.Layout.minTouchTarget,
                        height: GoatTokens.Layout.minTouchTarget,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Account and connections")

                center()
                    .frame(maxWidth: .infinity, alignment: .center)

                Button(action: onTrailingTap) {
                    ZStack(alignment: .trailing) {
                        Image(systemName: trailingSymbol)
                            .font(.system(size: GoatTokens.Layout.headerIconSize, weight: .medium))
                            .foregroundStyle(palette.icon.color)
                            .frame(
                                width: GoatTokens.Layout.headerActionButtonSize,
                                height: GoatTokens.Layout.headerActionButtonSize
                            )
                            .background(palette.card.color)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
                            )
                    }
                    .frame(
                        width: GoatTokens.Layout.minTouchTarget,
                        height: GoatTokens.Layout.minTouchTarget,
                        alignment: .trailing
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(trailingAccessibilityLabel)
            }
            .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
            .frame(height: GoatTokens.Layout.workspaceHeaderHeight)

            bottomContent()
        }
        .background(palette.screen.color)
    }
}

/// Exact RN `CompactBrandTitle` for the Threads tab header (`GoatBotGlyph` 15pt + `"GOAT"` 18pt bold `+0.72` tracking).
public struct WorkspaceCompactBrandTitle: View {
    @Environment(\.goatPalette) private var palette
    public let connectionSubtitle: String?

    public init(connectionSubtitle: String? = nil) {
        self.connectionSubtitle = connectionSubtitle
    }

    public var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 6) {
                GoatBotGlyphView(size: 15, inkColor: palette.icon.color, eyeColor: palette.screen.color)
                Text("GOAT")
                    .font(.system(size: 18, weight: .bold))
                    .tracking(0.72)
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
            }
            if let connectionSubtitle, !connectionSubtitle.isEmpty {
                Text(connectionSubtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.foregroundMuted.color)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(connectionSubtitle.map { "GOAT, \($0)" } ?? "GOAT")
    }
}

/// Exact RN `WorkspaceSearchField` (`height: 48`, `cornerRadius: 24`, pill surface directly below the `52pt` header).
public struct WorkspaceSearchField: View {
    @Environment(\.goatPalette) private var palette
    public let placeholder: String
    @Binding public var text: String

    public init(_ placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(palette.iconMuted.color)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(palette.foreground.color)
                .textFieldStyle(.plain)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(palette.iconMuted.color)
                        .frame(
                            width: GoatTokens.Layout.minTouchTarget,
                            height: GoatTokens.Layout.minTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, text.isEmpty ? 16 : 4)
        .frame(height: 48)
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .padding(.bottom, 8)
    }
}

/// Exact RN `MachinePill` (`<Name> · <online>/<total>` with 8pt dot, 14pt laptop/server icon, 11pt chevron).
public struct WorkspaceMachinePill: View {
    @Environment(\.goatPalette) private var palette

    public let machine: MachineSummary?
    public let machines: [MachineSummary]
    public let selectedMachineName: String?
    public let needsYouCount: Int
    public let isActive: Bool
    public let onTap: () -> Void

    public init(
        machine: MachineSummary?,
        machines: [MachineSummary] = [],
        selectedMachineName: String? = nil,
        needsYouCount: Int = 0,
        isActive: Bool = false,
        onTap: @escaping () -> Void
    ) {
        self.machine = machine
        self.machines = machines
        self.selectedMachineName = selectedMachineName
        self.needsYouCount = needsYouCount
        self.isActive = isActive
        self.onTap = onTap
    }

    private var totalCount: Int {
        if !machines.isEmpty {
            return machines.count
        }
        return machine == nil ? 0 : 1
    }

    private var onlineCount: Int {
        if !machines.isEmpty {
            return machines.filter { $0.status == .online }.count
        }
        return machine?.status == .online ? 1 : 0
    }

    private var displayLabel: String {
        guard totalCount > 0 else { return "Pair machine" }
        let baseName = selectedMachineName ?? machine?.name ?? "All machines"
        return "\(baseName) · \(onlineCount)/\(totalCount)"
    }

    private var deviceSymbol: String {
        if totalCount > 1 && selectedMachineName == nil && machine == nil {
            return "server.rack"
        }
        return "laptopcomputer"
    }

    public var body: some View {
        Button(action: onTap) {
            RNCompactChip(
                label: displayLabel,
                isSelected: isActive,
                trailingSymbol: "chevron.down"
            ) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Image(systemName: deviceSymbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isActive ? palette.primaryForeground.color : palette.iconMuted.color)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Opens host switcher")
    }

    private var accessibilityLabel: String {
        guard totalCount > 0 else { return "Pair machine" }
        let baseName = selectedMachineName ?? machine?.name ?? "All machines"
        return "\(baseName), \(onlineCount) of \(totalCount) online"
    }

    private var statusColor: Color {
        guard totalCount > 0 else { return palette.iconMuted.color }
        if let machine, selectedMachineName != nil || machines.isEmpty {
            switch machine.status {
            case .online:
                return needsYouCount > 0 ? palette.attention.color : palette.statusOnline.color
            case .connecting, .degraded:
                return palette.attention.color
            case .offline, .authExpired:
                return palette.danger.color
            }
        }
        if needsYouCount > 0 {
            return palette.attention.color
        }
        return onlineCount > 0 ? palette.statusOnline.color : palette.iconMuted.color
    }
}
