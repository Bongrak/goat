import SwiftUI

/// Appearance selector card (System / Light / Dark) in neutral monochrome segmented track.
/// Obeys PHIL-01 (single card, zero nested pill borders) and PHIL-05 (one control grammar).
public struct SettingsAppearanceCard: View {
    @Environment(\.goatPalette) private var palette
    public let selected: AppearancePreference
    public let onSelect: (AppearancePreference) -> Void

    public init(selected: AppearancePreference, onSelect: @escaping (AppearancePreference) -> Void) {
        self.selected = selected
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Appearance")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.foreground.color)
                .accessibilityAddTraits(.isHeader)
            Text("Match your device appearance or lock Light or Dark mode.")
                .font(.footnote)
                .foregroundStyle(palette.foregroundMuted.color)

            HStack(spacing: 4) {
                ForEach(AppearancePreference.allCases) { option in
                    let isSelected = selected == option
                    Button {
                        onSelect(option)
                    } label: {
                        Text(option.rawValue)
                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(
                                isSelected ? palette.primaryForeground.color : palette.foreground.color
                            )
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .background(isSelected ? palette.primary.color : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Appearance \(option.rawValue)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(4)
            .background(palette.groupedCard.color)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
    }
}

/// Notification preferences section split into two single-grammar cards:
/// 1) Notification Alerts (switches only) and 2) Lock-Screen Privacy (flat single-select rows).
/// Eliminates PHIL-01 nested boxes and PHIL-05 mixed switch+radio grammars within one card.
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
        VStack(alignment: .leading, spacing: GoatTokens.Layout.sectionSpacing) {
            // Card 1: Toggle switches only (PHIL-05)
            VStack(alignment: .leading, spacing: 12) {
                Text("Notification Alerts")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                    .accessibilityAddTraits(.isHeader)

                SettingsToggleRow(
                    title: "Push notifications",
                    subtitle: "Deliver approval requests and @mentions to this device.",
                    isOn: snapshot.pushNotificationsEnabled,
                    onToggle: onTogglePush
                )

                Divider().overlay(palette.border.color)

                SettingsToggleRow(
                    title: "Quiet hours",
                    subtitle: "Silence non-critical alerts during \(snapshot.quietHoursSummary).",
                    isOn: snapshot.quietHoursEnabled,
                    onToggle: onToggleQuietHours
                )
            }
            .padding(GoatTokens.Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .goatCardStyle(palette)

            // Card 2: Single-select flat rows only — chosen row marked once by trailing checkmark (PHIL-01, PHIL-05)
            VStack(alignment: .leading, spacing: 0) {
                Text("Lock-Screen Privacy")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 8)

                ForEach(Array(NotificationPrivacyMode.allCases.enumerated()), id: \.element.id) { index, mode in
                    if index > 0 {
                        Divider().overlay(palette.border.color)
                    }
                    let isSelected = snapshot.notificationPrivacy == mode
                    Button {
                        onSelectPrivacy(mode)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.displayTitle)
                                    .font(.body.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(palette.foreground.color)
                                Text(mode.explanation)
                                    .font(.footnote)
                                    .foregroundStyle(palette.foregroundMuted.color)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "checkmark")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(palette.primary.color)
                                .opacity(isSelected ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 10)
                        .frame(minHeight: GoatTokens.Layout.minTouchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mode.displayTitle)
                    .accessibilityValue(isSelected ? "Selected" : "Not selected")
                    .accessibilityHint(mode.explanation)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(GoatTokens.Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .goatCardStyle(palette)
        }
    }
}

/// Privacy & Security section split into two single-grammar cards:
/// 1) Privacy & Security (device-level switches) and 2) Protected Apps (flat hairline-separated switch rows).
/// Eliminates triple-nested bordered boxes, always-on green shield badges (PHIL-02), and shifting button text (PHIL-04).
public struct SettingsPrivacySecurityCard: View {
    @Environment(\.goatPalette) private var palette
    public let snapshot: SettingsSnapshot
    public let isBusy: Bool
    public let onToggleAgentCursor: (Bool) -> Void
    public let onToggleBiometricLock: (Bool) -> Void
    public let onToggleProtectedApp: (String) -> Void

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
        VStack(alignment: .leading, spacing: GoatTokens.Layout.sectionSpacing) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Privacy & Security")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                    .accessibilityAddTraits(.isHeader)

                SettingsToggleRow(
                    title: "Show agent cursor",
                    subtitle: "Display live cursor indicator when an agent controls screen UI.",
                    isOn: snapshot.showAgentCursor,
                    onToggle: onToggleAgentCursor
                )

                Divider().overlay(palette.border.color)

                SettingsToggleRow(
                    title: "Biometric lock & approvals",
                    subtitle: "Require Face ID or Touch ID before unlocking protected sessions or approving actions.",
                    isOn: snapshot.requireBiometricLock,
                    isDisabled: isBusy,
                    onToggle: onToggleBiometricLock
                )
            }
            .padding(GoatTokens.Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .goatCardStyle(palette)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Protected Apps")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.foreground.color)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("\(snapshot.protectedAppCount)/\(snapshot.protectedApps.count) shielded")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.foregroundMuted.color)
                        .goatTabularDigits()
                }
                .padding(.bottom, 4)

                Text("Shielded apps block agent observation and synthetic input. Unshielding requires confirmation and biometrics.")
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)

                if snapshot.protectedApps.isEmpty {
                    Text("No protected apps configured yet.")
                        .font(.footnote)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .padding(.vertical, 8)
                } else {
                    ForEach(Array(snapshot.protectedApps.enumerated()), id: \.element.id) { index, app in
                        if index > 0 {
                            Divider().overlay(palette.border.color)
                        }
                        Toggle(
                            isOn: Binding(
                                get: { app.isProtected },
                                set: { _ in onToggleProtectedApp(app.id) }
                            )
                        ) {
                            HStack(alignment: .center, spacing: 10) {
                                Image(systemName: app.isProtected ? "lock.shield" : "shield.slash")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(
                                        app.isProtected ? palette.iconMuted.color : palette.warning.color
                                    )
                                    .frame(width: 22)
                                    .accessibilityHidden(true)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(app.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(palette.foreground.color)
                                        // PHIL-02: Shielded default is silent; surface unshielded security exception
                                        if !app.isProtected {
                                            Text("Unshielded")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(palette.warning.color)
                                        }
                                    }
                                    Text("\(app.categoryLabel) · \(app.bundleIdentifier)")
                                        .font(.footnote)
                                        .foregroundStyle(palette.foregroundMuted.color)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .tint(palette.primary.color)
                        .disabled(isBusy)
                        .padding(.vertical, 8)
                        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                        .accessibilityLabel("\(app.name), \(app.categoryLabel)")
                        .accessibilityValue(app.isProtected ? "Shielded" : "Unshielded")
                        .accessibilityHint(
                            app.isProtected
                                ? "Requires confirmation and biometric verification to unshield."
                                : "Toggle on to shield from agent access."
                        )
                    }
                }
            }
            .padding(GoatTokens.Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .goatCardStyle(palette)
        }
    }
}

/// Account card with explicit confirmation for Sign Out and a Sign Back In reverse path.
public struct SettingsAccountCard: View {
    @Environment(\.goatPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var avatarDiameter: CGFloat = 40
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
        VStack(alignment: .leading, spacing: 12) {
            Text("Account")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.foreground.color)
                .accessibilityAddTraits(.isHeader)

            switch account {
            case .signedIn(let displayName, let email, let initials, let workspaceLabel):
                HStack(spacing: 12) {
                    Text(initials)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.primaryForeground.color)
                        .frame(width: avatarDiameter, height: avatarDiameter)
                        .background(palette.primary.color)
                        .clipShape(Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName)
                            .font(.body.weight(.medium))
                            .foregroundStyle(palette.foreground.color)
                        Text("\(email) · \(workspaceLabel)")
                            .font(.footnote)
                            .foregroundStyle(palette.foregroundMuted.color)
                    }
                    Spacer()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Signed in as \(displayName), \(email), \(workspaceLabel)")

                GoatSecondaryButton(
                    "Sign Out",
                    systemImage: "rectangle.portrait.and.arrow.right",
                    isDestructive: true,
                    isFullWidth: true,
                    isDisabled: isBusy,
                    action: onRequestSignOut
                )
                .accessibilityHint("Prompts for confirmation before revoking local session credentials.")
            case .signedOut(let lastEmail):
                Text("Signed out (\(lastEmail)). Re-authenticate to resume cloud sync and notifications.")
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
                GoatPrimaryButton(
                    "Sign Back In",
                    systemImage: "person.badge.key",
                    isFullWidth: true,
                    isDisabled: isBusy,
                    action: onSignBackIn
                )
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
    }
}

/// Reusable neutral-chrome toggle row meeting the `44pt` touch floor and Dynamic Type scaling.
public struct SettingsToggleRow: View {
    @Environment(\.goatPalette) private var palette
    public let title: String
    public let subtitle: String
    public let isOn: Bool
    public let isDisabled: Bool
    public let onToggle: (Bool) -> Void

    public init(
        title: String,
        subtitle: String,
        isOn: Bool,
        isDisabled: Bool = false,
        onToggle: @escaping (Bool) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isOn = isOn
        self.isDisabled = isDisabled
        self.onToggle = onToggle
    }

    public var body: some View {
        Toggle(
            isOn: Binding(
                get: { isOn },
                set: { onToggle($0) }
            )
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.foreground.color)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(palette.primary.color)
        .disabled(isDisabled)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }
}
