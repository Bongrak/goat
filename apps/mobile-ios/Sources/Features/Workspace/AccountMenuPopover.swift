import SwiftUI

/// RN `AccountMenuPopover` (`apps/mobile/src/features/workspace/AccountMenuPopover.tsx`) opened by the
/// top-left account avatar on every tab: dimmed backdrop, a `310pt` card anchored under the `52pt` header,
/// a workspace summary header, then Paired hosts · Pull requests | Settings · Pair a machine.
public struct AccountMenuPopover: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var workspace: WorkspaceViewModel

    public init(workspace: WorkspaceViewModel) {
        self.workspace = workspace
    }

    private var primaryItems: [AccountMenuItem] {
        workspace.accountMenuItems.filter { $0.group == .primary }
    }

    private var secondaryItems: [AccountMenuItem] {
        workspace.accountMenuItems.filter { $0.group == .secondary }
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            // RN `bg-backdrop`: rgba(0,0,0,0.22) light / rgba(0,0,0,0.48) dark.
            Color.black
                .opacity(RNWorkspaceSurfaces.isDark(palette) ? 0.48 : 0.22)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { workspace.dismissAccountMenu() }
                .accessibilityLabel("Close account menu")
                .accessibilityAddTraits(.isButton)

            card
                .frame(maxWidth: 310, alignment: .leading)
                .padding(.top, GoatTokens.Layout.workspaceHeaderHeight)
                .padding(.horizontal, 16)
        }
        .accessibilityAddTraits(.isModal)
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(spacing: 0) {
            header
            hairline
            VStack(spacing: 0) {
                ForEach(primaryItems) { item in row(item) }
            }
            .padding(.vertical, 4)
            hairline
            VStack(spacing: 0) {
                ForEach(secondaryItems) { item in row(item) }
            }
            .padding(.vertical, 4)
        }
        .workspaceFloatingGlass(palette, in: shape)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text(workspace.accountInitials)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.primaryForeground.color)
                .frame(width: 40, height: 40)
                .background(palette.primary.color)
                .clipShape(Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(workspace.accountMenuTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
                Text(workspace.accountMenuSubtitle)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private var hairline: some View {
        Rectangle()
            .fill(palette.border.color)
            .frame(height: GoatTokens.Layout.borderWidth)
    }

    private func row(_ item: AccountMenuItem) -> some View {
        let badge = workspace.accountMenuBadge(for: item)
        return Button {
            workspace.selectAccountMenuItem(item)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.sfSymbol)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(palette.icon.color)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let badge {
                    Text(badge)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.foregroundMuted.color)
                        .goatTabularDigits()
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(badge ?? "")
    }
}
