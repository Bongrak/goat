import SwiftUI

/// RN-exact Recessed Precision inset-grouped palette for Native iOS Settings & Diagnostics chrome.
/// Mirrors `apps/mobile/src/lib/mobileThemePaletteColors.ts` and `mobileTheme.ts` (`DESIGN.md §2.1–§2.2, §10.2`).
public struct RNInsetGroupedPalette: Sendable, Equatable {
    public let sheetFloor: GoatHexColor
    public let groupedSection: GoatHexColor
    public let foreground: GoatHexColor
    public let foregroundSecondary: GoatHexColor
    public let foregroundMuted: GoatHexColor
    public let primary: GoatHexColor
    public let primaryForeground: GoatHexColor
    public let border: GoatHexColor
    public let borderSubtleOpacity: Double
    public let headerActionFill: GoatHexColor
    public let headerActionBorderOpacity: Double
    public let icon: GoatHexColor
    public let iconMuted: GoatHexColor
    public let healthyInk: GoatHexColor
    public let warningInk: GoatHexColor
    public let dangerInk: GoatHexColor
    public let switchInactiveTrack: GoatHexColor
    public let switchInactiveThumb: GoatHexColor

    public var borderSubtleColor: Color {
        border.color.opacity(borderSubtleOpacity)
    }

    public var headerActionBorderColor: Color {
        border.color.opacity(headerActionBorderOpacity)
    }

    public static let light = RNInsetGroupedPalette(
        sheetFloor: GoatHexColor(hex: 0xF1F2F4),
        groupedSection: GoatHexColor(hex: 0xFDFDFE),
        foreground: GoatHexColor(hex: 0x15171B),
        foregroundSecondary: GoatHexColor(hex: 0x363E49),
        foregroundMuted: GoatHexColor(hex: 0x555E6B),
        primary: GoatHexColor(hex: 0x15171B),
        primaryForeground: GoatHexColor(hex: 0xFFFFFF),
        border: GoatHexColor(hex: 0xDCDFE5),
        borderSubtleOpacity: 0.70,
        headerActionFill: GoatHexColor(hex: 0xFDFDFE),
        headerActionBorderOpacity: 0.85,
        icon: GoatHexColor(hex: 0x15171B),
        iconMuted: GoatHexColor(hex: 0x555E6B),
        healthyInk: GoatHexColor(hex: 0x0F6D43),
        warningInk: GoatHexColor(hex: 0x9A4708),
        dangerInk: GoatHexColor(hex: 0xB51D2B),
        switchInactiveTrack: GoatHexColor(hex: 0xDCDFE5),
        switchInactiveThumb: GoatHexColor(hex: 0xFFFFFF)
    )

    public static let dark = RNInsetGroupedPalette(
        sheetFloor: GoatHexColor(hex: 0x0B0B0D),
        groupedSection: GoatHexColor(hex: 0x24262C),
        foreground: GoatHexColor(hex: 0xF1F2F5),
        foregroundSecondary: GoatHexColor(hex: 0xBCC2CF),
        foregroundMuted: GoatHexColor(hex: 0x9BA3B3),
        primary: GoatHexColor(hex: 0xF1F2F5),
        primaryForeground: GoatHexColor(hex: 0x15171B),
        border: GoatHexColor(hex: 0x2D3038),
        borderSubtleOpacity: 0.70,
        headerActionFill: GoatHexColor(hex: 0x24262C),
        headerActionBorderOpacity: 1.0,
        icon: GoatHexColor(hex: 0xF1F2F5),
        iconMuted: GoatHexColor(hex: 0x9BA3B3),
        healthyInk: GoatHexColor(hex: 0x6EE7B7),
        warningInk: GoatHexColor(hex: 0xFCD34D),
        dangerInk: GoatHexColor(hex: 0xFF7B86),
        switchInactiveTrack: GoatHexColor(hex: 0x3A3E47),
        switchInactiveThumb: GoatHexColor(hex: 0xD4D8E2)
    )

    public static func resolved(for palette: GoatColorPalette) -> RNInsetGroupedPalette {
        palette.screen.relativeLuminance < 0.18 ? .dark : .light
    }
}

/// RN-exact iOS inset-grouped layout and typographic metrics shared across Settings & Diagnostics.
/// Mirrors `MOBILE_SHAPE.group.ios` (`24pt`), `ListSection.tsx`, `ListRowLayout.tsx`, and `MOBILE_TYPOGRAPHY`.
public enum RNInsetGroupedMetrics {
    public static let sectionCornerRadius: CGFloat = 24
    public static let sectionHorizontalInset: CGFloat = 16
    public static let sectionHeaderHorizontalPadding: CGFloat = 20
    public static let sectionSpacing: CGFloat = 24
    public static let sectionHeaderToCardSpacing: CGFloat = 8
    public static let rowMinHeight: CGFloat = 48
    public static let rowHorizontalPadding: CGFloat = 16
    public static let rowVerticalPadding: CGFloat = 12
    public static let rowIconLeadingWidth: CGFloat = 22
    public static let rowIconSpacing: CGFloat = 12
    public static let hairlineHeight: CGFloat = 0.5
    public static let textHairlineLeadingInset: CGFloat = 16
    public static let iconHairlineLeadingInset: CGFloat = 50
    public static let keyValueMinGap: CGFloat = 20
    public static let headerActionDiameter: CGFloat = GoatTokens.Layout.headerActionButtonSize
    public static let sectionHeaderFontSize: CGFloat = 13
    public static let rowTitleFontSize: CGFloat = 16
    public static let rowSubtitleFontSize: CGFloat = 14
    public static let monoLogFontSize: CGFloat = 12
}

/// Shared `38x38` circular header action button hosted inside a `44x44` hit target, matching `WorkspaceTabHeader`.
internal struct RNCircularHeaderButton: View {
    let chrome: RNInsetGroupedPalette
    let systemImage: String
    let weight: Font.Weight
    let accessibilityLabel: String
    let action: () -> Void

    init(
        chrome: RNInsetGroupedPalette,
        systemImage: String,
        weight: Font.Weight = .medium,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) {
        self.chrome = chrome
        self.systemImage = systemImage
        self.weight = weight
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: GoatTokens.Layout.headerIconSize, weight: weight))
                .foregroundStyle(chrome.icon.color)
                .frame(
                    width: RNInsetGroupedMetrics.headerActionDiameter,
                    height: RNInsetGroupedMetrics.headerActionDiameter
                )
                .background(chrome.headerActionFill.color)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .strokeBorder(chrome.headerActionBorderColor, lineWidth: RNInsetGroupedMetrics.hairlineHeight)
                )
                .goatMinTouchTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Unified RN-exact fixed `52pt` header bar on the sheet floor with circular `38x38` navigation/refresh controls.
internal struct RNInsetGroupedHeaderBar: View {
    let chrome: RNInsetGroupedPalette
    let title: String
    let refreshAccessibilityLabel: String
    let onNavigateBack: (() -> Void)?
    let onRefresh: () -> Void

    @ScaledMetric(relativeTo: .headline) private var headerTitleSize: CGFloat = 18

    var body: some View {
        HStack(spacing: 10) {
            if let onNavigateBack {
                RNCircularHeaderButton(
                    chrome: chrome,
                    systemImage: "chevron.left",
                    weight: .semibold,
                    accessibilityLabel: "Back",
                    action: onNavigateBack
                )
            }
            Text(title)
                .font(.system(size: headerTitleSize, weight: .semibold))
                .foregroundStyle(chrome.foreground.color)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            RNCircularHeaderButton(
                chrome: chrome,
                systemImage: "arrow.clockwise",
                weight: .medium,
                accessibilityLabel: refreshAccessibilityLabel,
                action: onRefresh
            )
        }
        .padding(.horizontal, RNInsetGroupedMetrics.sectionHorizontalInset)
        .frame(minHeight: GoatTokens.Layout.workspaceHeaderHeight)
        .background(chrome.sheetFloor.color)
    }
}

/// Borderless `24pt` continuous-radius inset-grouped section matching RN `ListSection`.
internal struct RNInsetGroupedSection<HeaderTrailing: View, Content: View>: View {
    let chrome: RNInsetGroupedPalette
    let title: String
    let titleSymbol: String?
    let footer: String?
    @ViewBuilder let headerTrailing: () -> HeaderTrailing
    @ViewBuilder let content: () -> Content

    @ScaledMetric(relativeTo: .footnote) private var headerFontSize: CGFloat = RNInsetGroupedMetrics.sectionHeaderFontSize

    init(
        chrome: RNInsetGroupedPalette,
        title: String,
        titleSymbol: String? = nil,
        footer: String? = nil,
        @ViewBuilder headerTrailing: @escaping () -> HeaderTrailing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.chrome = chrome
        self.title = title
        self.titleSymbol = titleSymbol
        self.footer = footer
        self.headerTrailing = headerTrailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: RNInsetGroupedMetrics.sectionHeaderToCardSpacing) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                HStack(spacing: 6) {
                    if let titleSymbol {
                        Image(systemName: titleSymbol)
                            .font(.system(size: headerFontSize, weight: .medium))
                            .foregroundStyle(chrome.iconMuted.color)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(.system(size: headerFontSize, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(0.4)
                        .foregroundStyle(chrome.foregroundMuted.color)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                headerTrailing()
            }
            .padding(.horizontal, RNInsetGroupedMetrics.sectionHeaderHorizontalPadding)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(chrome.groupedSection.color)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: RNInsetGroupedMetrics.sectionCornerRadius,
                    style: .continuous
                )
            )
            .padding(.horizontal, RNInsetGroupedMetrics.sectionHorizontalInset)

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.system(size: headerFontSize, weight: .regular))
                    .foregroundStyle(chrome.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, RNInsetGroupedMetrics.sectionHeaderHorizontalPadding)
            }
        }
    }
}

internal extension RNInsetGroupedSection where HeaderTrailing == EmptyView {
    init(
        chrome: RNInsetGroupedPalette,
        title: String,
        titleSymbol: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            chrome: chrome,
            title: title,
            titleSymbol: titleSymbol,
            footer: footer,
            headerTrailing: { EmptyView() },
            content: content
        )
    }
}

/// Thin `0.5pt` `borderSubtle` inset hairline between rows inside an inset-grouped container.
internal struct RNInsetHairline: View {
    let chrome: RNInsetGroupedPalette
    let leadingInset: CGFloat

    init(chrome: RNInsetGroupedPalette, leadingInset: CGFloat = RNInsetGroupedMetrics.textHairlineLeadingInset) {
        self.chrome = chrome
        self.leadingInset = leadingInset
    }

    var body: some View {
        Rectangle()
            .fill(chrome.borderSubtleColor)
            .frame(height: RNInsetGroupedMetrics.hairlineHeight)
            .padding(.leading, leadingInset)
            .accessibilityHidden(true)
    }
}

/// Flat `48pt+` single-select row with a single monochrome trailing checkmark (`PHIL-01`, `PHIL-05`).
internal struct RNGroupedSelectionRow: View {
    let chrome: RNInsetGroupedPalette
    let systemImage: String?
    let title: String
    let subtitle: String?
    let isSelected: Bool
    let accessibilityLabelText: String
    let onSelect: () -> Void

    @ScaledMetric(relativeTo: .body) private var titleFontSize: CGFloat = RNInsetGroupedMetrics.rowTitleFontSize
    @ScaledMetric(relativeTo: .subheadline) private var subtitleFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .center, spacing: RNInsetGroupedMetrics.rowIconSpacing) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(chrome.iconMuted.color)
                        .frame(width: RNInsetGroupedMetrics.rowIconLeadingWidth)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: titleFontSize, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(chrome.foreground.color)
                        .multilineTextAlignment(.leading)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: subtitleFontSize, weight: .regular))
                            .foregroundStyle(chrome.foregroundMuted.color)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 12)

                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(chrome.icon.color)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
            .padding(.vertical, RNInsetGroupedMetrics.rowVerticalPadding)
            .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint(subtitle ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Pure-SwiftUI monochrome iOS switch matching RN `ThemedSwitch` (`--color-switch-active-track` /
/// `--color-switch-active-thumb`) with crisp Light/Dark thumb contrast, native switch accessibility
/// representation, and headless `ImageRenderer` support.
internal struct RNMonochromeSwitchToggleStyle: ToggleStyle {
    let chrome: RNInsetGroupedPalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                toggle(configuration)
            } label: {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule(style: .continuous)
                        .fill(
                            configuration.isOn
                                ? chrome.primary.color
                                : chrome.switchInactiveTrack.color
                        )
                        .frame(width: 51, height: 31)

                    Circle()
                        .fill(
                            configuration.isOn
                                ? chrome.primaryForeground.color
                                : chrome.switchInactiveThumb.color
                        )
                        .frame(width: 27, height: 27)
                        .padding(2)
                }
                .frame(minWidth: 51, minHeight: GoatTokens.Layout.minTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) {
                configuration.label
            }
        }
    }

    private func toggle(_ configuration: Configuration) {
        if reduceMotion {
            configuration.isOn.toggle()
        } else {
            withAnimation(.easeInOut(duration: 0.16)) {
                configuration.isOn.toggle()
            }
        }
    }
}

/// Flat `48pt+` full-width action row matching RN `ListActionRow` (zero nested bordered button pills inside cards).
internal struct RNGroupedActionRow: View {
    let chrome: RNInsetGroupedPalette
    let title: String
    let systemImage: String
    let isDestructive: Bool
    let isDisabled: Bool
    let accessibilityHintText: String?
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var titleFontSize: CGFloat = RNInsetGroupedMetrics.rowTitleFontSize

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: RNInsetGroupedMetrics.rowIconSpacing) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(isDestructive ? chrome.dangerInk.color : chrome.icon.color)
                    .frame(width: RNInsetGroupedMetrics.rowIconLeadingWidth)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: titleFontSize, weight: .medium))
                    .foregroundStyle(isDestructive ? chrome.dangerInk.color : chrome.foreground.color)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 8)
            }
            .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
            .padding(.vertical, RNInsetGroupedMetrics.rowVerticalPadding)
            .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(isDisabled ? 0.45 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHintText ?? "")
    }
}

/// RN-exact inset-grouped Appearance selector (System / Light / Dark) using flat single-select rows.
/// Eliminates nested segmented pill tracks (`PHIL-01`) and mixed segmented/switch grammars (`PHIL-05`).
public struct SettingsAppearanceCard: View {
    @Environment(\.goatPalette) private var palette
    public let selected: AppearancePreference
    public let onSelect: (AppearancePreference) -> Void

    public init(selected: AppearancePreference, onSelect: @escaping (AppearancePreference) -> Void) {
        self.selected = selected
        self.onSelect = onSelect
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        RNInsetGroupedSection(
            chrome: chrome,
            title: "Appearance",
            footer: "Match your device appearance or lock Light or Dark mode."
        ) {
            ForEach(Array(AppearancePreference.allCases.enumerated()), id: \.element.id) { index, option in
                if index > 0 {
                    RNInsetHairline(
                        chrome: chrome,
                        leadingInset: RNInsetGroupedMetrics.iconHairlineLeadingInset
                    )
                }
                RNGroupedSelectionRow(
                    chrome: chrome,
                    systemImage: symbolName(for: option),
                    title: option.rawValue,
                    subtitle: nil,
                    isSelected: selected == option,
                    accessibilityLabelText: "Appearance \(option.rawValue)",
                    onSelect: { onSelect(option) }
                )
            }
        }
    }

    private func symbolName(for option: AppearancePreference) -> String {
        switch option {
        case .system:
            return "circle.lefthalf.filled"
        case .light:
            return "sun.max"
        case .dark:
            return "moon"
        }
    }
}

/// Notification preferences rendered as two borderless `24pt` inset-grouped sections:
/// 1) Notifications (flat switch rows only) and 2) Lock-Screen Privacy (flat checkmark rows only).
public struct SettingsNotificationPrefsCard: View {
    @Environment(\.goatPalette) private var palette
    public let snapshot: SettingsSnapshot
    public let onTogglePush: (Bool) -> Void
    public let onToggleQuietHours: (Bool) -> Void
    public let onSelectPrivacy: (NotificationPrivacyMode) -> Void

    public init(
        snapshot: SettingsSnapshot,
        onTogglePush: @escaping (Bool) -> Void,
        onToggleQuietHours: @escaping (Bool) -> Void,
        onSelectPrivacy: @escaping (NotificationPrivacyMode) -> Void
    ) {
        self.snapshot = snapshot
        self.onTogglePush = onTogglePush
        self.onToggleQuietHours = onToggleQuietHours
        self.onSelectPrivacy = onSelectPrivacy
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        VStack(alignment: .leading, spacing: RNInsetGroupedMetrics.sectionSpacing) {
            RNInsetGroupedSection(chrome: chrome, title: "Notifications") {
                SettingsToggleRow(
                    title: "Push notifications",
                    subtitle: "Deliver approval requests and @mentions to this device.",
                    isOn: snapshot.pushNotificationsEnabled,
                    systemImage: "bell.badge",
                    onToggle: onTogglePush
                )

                RNInsetHairline(
                    chrome: chrome,
                    leadingInset: RNInsetGroupedMetrics.iconHairlineLeadingInset
                )

                SettingsToggleRow(
                    title: "Quiet hours",
                    subtitle: "Silence non-critical alerts during \(snapshot.quietHoursSummary).",
                    isOn: snapshot.quietHoursEnabled,
                    systemImage: "moon.zzz",
                    onToggle: onToggleQuietHours
                )
            }

            RNInsetGroupedSection(chrome: chrome, title: "Lock-Screen Privacy") {
                ForEach(Array(NotificationPrivacyMode.allCases.enumerated()), id: \.element.id) { index, mode in
                    if index > 0 {
                        RNInsetHairline(
                            chrome: chrome,
                            leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset
                        )
                    }
                    RNGroupedSelectionRow(
                        chrome: chrome,
                        systemImage: nil,
                        title: mode.displayTitle,
                        subtitle: mode.explanation,
                        isSelected: snapshot.notificationPrivacy == mode,
                        accessibilityLabelText: mode.displayTitle,
                        onSelect: { onSelectPrivacy(mode) }
                    )
                }
            }
        }
    }
}

/// Privacy & Security rendered as two borderless `24pt` inset-grouped sections:
/// 1) Privacy & Security (device-level switches) and 2) Protected Apps (flat hairline-separated switch rows).
/// Preserves `PHIL-02` silent default for shielded apps and biometric-gated unshield confirmation.
public struct SettingsPrivacySecurityCard: View {
    @Environment(\.goatPalette) private var palette
    public let snapshot: SettingsSnapshot
    public let isBusy: Bool
    public let onToggleAgentCursor: (Bool) -> Void
    public let onToggleBiometricLock: (Bool) -> Void
    public let onToggleProtectedApp: (String) -> Void

    @ScaledMetric(relativeTo: .footnote) private var counterFontSize: CGFloat = RNInsetGroupedMetrics.sectionHeaderFontSize
    @ScaledMetric(relativeTo: .body) private var rowTitleFontSize: CGFloat = RNInsetGroupedMetrics.rowTitleFontSize
    @ScaledMetric(relativeTo: .subheadline) private var rowSubtitleFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize
    @ScaledMetric(relativeTo: .caption) private var statusFontSize: CGFloat = 12

    public init(
        snapshot: SettingsSnapshot,
        isBusy: Bool,
        onToggleAgentCursor: @escaping (Bool) -> Void,
        onToggleBiometricLock: @escaping (Bool) -> Void,
        onToggleProtectedApp: @escaping (String) -> Void
    ) {
        self.snapshot = snapshot
        self.isBusy = isBusy
        self.onToggleAgentCursor = onToggleAgentCursor
        self.onToggleBiometricLock = onToggleBiometricLock
        self.onToggleProtectedApp = onToggleProtectedApp
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        VStack(alignment: .leading, spacing: RNInsetGroupedMetrics.sectionSpacing) {
            RNInsetGroupedSection(chrome: chrome, title: "Privacy & Security") {
                SettingsToggleRow(
                    title: "Show agent cursor",
                    subtitle: "Display live cursor indicator when an agent controls screen UI.",
                    isOn: snapshot.showAgentCursor,
                    systemImage: "cursorarrow.motionlines",
                    onToggle: onToggleAgentCursor
                )

                RNInsetHairline(
                    chrome: chrome,
                    leadingInset: RNInsetGroupedMetrics.iconHairlineLeadingInset
                )

                SettingsToggleRow(
                    title: "Biometric lock & approvals",
                    subtitle: "Require Face ID or Touch ID before unlocking protected sessions or approving actions.",
                    isOn: snapshot.requireBiometricLock,
                    isDisabled: isBusy,
                    systemImage: "faceid",
                    onToggle: onToggleBiometricLock
                )
            }

            RNInsetGroupedSection(
                chrome: chrome,
                title: "Protected Apps",
                footer: "Shielded apps block agent observation and synthetic input. Unshielding requires confirmation and biometrics."
            ) {
                Text("\(snapshot.protectedAppCount)/\(snapshot.protectedApps.count) shielded")
                    .font(.system(size: counterFontSize, weight: .medium))
                    .foregroundStyle(chrome.foregroundMuted.color)
                    .goatTabularDigits()
            } content: {
                if snapshot.protectedApps.isEmpty {
                    Text("No protected apps configured yet.")
                        .font(.system(size: rowSubtitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foregroundMuted.color)
                        .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
                } else {
                    ForEach(Array(snapshot.protectedApps.enumerated()), id: \.element.id) { index, app in
                        if index > 0 {
                            RNInsetHairline(
                                chrome: chrome,
                                leadingInset: RNInsetGroupedMetrics.iconHairlineLeadingInset
                            )
                        }
                        protectedAppRow(app, chrome: chrome)
                    }
                }
            }
        }
    }

    private func protectedAppRow(_ app: ProtectedAppItem, chrome: RNInsetGroupedPalette) -> some View {
        Toggle(
            isOn: Binding(
                get: { app.isProtected },
                set: { _ in onToggleProtectedApp(app.id) }
            )
        ) {
            HStack(alignment: .center, spacing: RNInsetGroupedMetrics.rowIconSpacing) {
                Image(systemName: app.isProtected ? "lock.shield" : "shield.slash")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(
                        app.isProtected ? chrome.iconMuted.color : chrome.warningInk.color
                    )
                    .frame(width: RNInsetGroupedMetrics.rowIconLeadingWidth)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(app.name)
                            .font(.system(size: rowTitleFontSize, weight: .regular))
                            .foregroundStyle(chrome.foreground.color)
                        // PHIL-02: Shielded default is silent; surface unshielded security exception
                        if !app.isProtected {
                            Text("Unshielded")
                                .font(.system(size: statusFontSize, weight: .semibold))
                                .foregroundStyle(chrome.warningInk.color)
                        }
                    }
                    Text("\(app.categoryLabel) · \(app.bundleIdentifier)")
                        .font(.system(size: rowSubtitleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foregroundMuted.color)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .toggleStyle(RNMonochromeSwitchToggleStyle(chrome: chrome))
        .disabled(isBusy)
        .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
        .padding(.vertical, RNInsetGroupedMetrics.rowVerticalPadding)
        .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
        .opacity(isBusy ? 0.55 : 1.0)
        .accessibilityLabel("\(app.name), \(app.categoryLabel)")
        .accessibilityValue(app.isProtected ? "Shielded" : "Unshielded")
        .accessibilityHint(
            app.isProtected
                ? "Requires confirmation and biometric verification to unshield."
                : "Toggle on to shield from agent access."
        )
    }
}

/// Account inset-grouped section with profile row and flat RN action row for Sign Out / Sign Back In.
public struct SettingsAccountCard: View {
    @Environment(\.goatPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var avatarDiameter: CGFloat = 40
    @ScaledMetric(relativeTo: .body) private var rowTitleFontSize: CGFloat = RNInsetGroupedMetrics.rowTitleFontSize
    @ScaledMetric(relativeTo: .subheadline) private var rowSubtitleFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize

    public let account: AccountSessionState
    public let isBusy: Bool
    public let onRequestSignOut: () -> Void
    public let onSignBackIn: () -> Void

    public init(
        account: AccountSessionState,
        isBusy: Bool,
        onRequestSignOut: @escaping () -> Void,
        onSignBackIn: @escaping () -> Void
    ) {
        self.account = account
        self.isBusy = isBusy
        self.onRequestSignOut = onRequestSignOut
        self.onSignBackIn = onSignBackIn
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        RNInsetGroupedSection(chrome: chrome, title: "Account") {
            switch account {
            case .signedIn(let displayName, let email, let initials, let workspaceLabel):
                HStack(spacing: 12) {
                    Text(initials)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(chrome.primaryForeground.color)
                        .frame(width: avatarDiameter, height: avatarDiameter)
                        .background(chrome.primary.color)
                        .clipShape(Circle())
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName)
                            .font(.system(size: rowTitleFontSize, weight: .medium))
                            .foregroundStyle(chrome.foreground.color)
                        Text("\(email) · \(workspaceLabel)")
                            .font(.system(size: rowSubtitleFontSize, weight: .regular))
                            .foregroundStyle(chrome.foregroundMuted.color)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Signed in as \(displayName), \(email), \(workspaceLabel)")

                RNInsetHairline(
                    chrome: chrome,
                    leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset
                )

                RNGroupedActionRow(
                    chrome: chrome,
                    title: "Sign Out",
                    systemImage: "rectangle.portrait.and.arrow.right",
                    isDestructive: true,
                    isDisabled: isBusy,
                    accessibilityHintText: "Prompts for confirmation before revoking local session credentials.",
                    action: onRequestSignOut
                )
            case .signedOut(let lastEmail):
                Text("Signed out (\(lastEmail)). Re-authenticate to resume cloud sync and notifications.")
                    .font(.system(size: rowSubtitleFontSize, weight: .regular))
                    .foregroundStyle(chrome.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)

                RNInsetHairline(
                    chrome: chrome,
                    leadingInset: RNInsetGroupedMetrics.textHairlineLeadingInset
                )

                RNGroupedActionRow(
                    chrome: chrome,
                    title: "Sign Back In",
                    systemImage: "person.badge.key",
                    isDestructive: false,
                    isDisabled: isBusy,
                    accessibilityHintText: "Re-authenticate to restore cloud sync and notifications.",
                    action: onSignBackIn
                )
            }
        }
    }
}

/// Reusable RN-exact flat `48pt+` switch row (`16pt` label, `14pt` muted subtitle, Dynamic Type scaling).
public struct SettingsToggleRow: View {
    @Environment(\.goatPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var titleFontSize: CGFloat = RNInsetGroupedMetrics.rowTitleFontSize
    @ScaledMetric(relativeTo: .subheadline) private var subtitleFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize

    public let title: String
    public let subtitle: String
    public let isOn: Bool
    public let isDisabled: Bool
    public let systemImage: String?
    public let onToggle: (Bool) -> Void

    /// Preserves the exact 5-parameter public initializer signature for Swift 6 source compatibility.
    public init(
        title: String,
        subtitle: String,
        isOn: Bool,
        isDisabled: Bool = false,
        onToggle: @escaping (Bool) -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isOn: isOn,
            isDisabled: isDisabled,
            systemImage: nil,
            onToggle: onToggle
        )
    }

    public init(
        title: String,
        subtitle: String,
        isOn: Bool,
        isDisabled: Bool = false,
        systemImage: String?,
        onToggle: @escaping (Bool) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isOn = isOn
        self.isDisabled = isDisabled
        self.systemImage = systemImage
        self.onToggle = onToggle
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        Toggle(
            isOn: Binding(
                get: { isOn },
                set: { onToggle($0) }
            )
        ) {
            HStack(alignment: .center, spacing: RNInsetGroupedMetrics.rowIconSpacing) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(chrome.iconMuted.color)
                        .frame(width: RNInsetGroupedMetrics.rowIconLeadingWidth)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: titleFontSize, weight: .regular))
                        .foregroundStyle(chrome.foreground.color)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: subtitleFontSize, weight: .regular))
                            .foregroundStyle(chrome.foregroundMuted.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .toggleStyle(RNMonochromeSwitchToggleStyle(chrome: chrome))
        .disabled(isDisabled)
        .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
        .padding(.vertical, RNInsetGroupedMetrics.rowVerticalPadding)
        .frame(maxWidth: .infinity, minHeight: RNInsetGroupedMetrics.rowMinHeight, alignment: .leading)
        .opacity(isDisabled ? 0.45 : 1.0)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }
}
