import SwiftUI

// MARK: - 1. Account & Active Sessions (`SettingsAccountRouteScreen` parity)

public struct SettingsSuiteAccountView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel
    public let onOpenDeleteAccount: () -> Void

    public init(
        viewModel: SettingsSuiteViewModel,
        onOpenDeleteAccount: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.onOpenDeleteAccount = onOpenDeleteAccount
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Account") { snapshot in
            let account = snapshot.account

            SettingsSuiteSection(title: "Profile") {
                if account.isSignedIn {
                    HStack(spacing: 12) {
                        Text(initials(from: account.displayName))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(palette.primaryForeground.color)
                            .frame(width: 42, height: 42)
                            .background(palette.primary.color)
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.displayName)
                                .font(SettingsSuiteMetrics.rowLabelMediumFont)
                                .foregroundStyle(palette.foreground.color)
                            Text("\(account.email) · \(account.authProviderLabel)")
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text(account.planTierLabel)
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, 14)

                    SettingsSuiteDivider(leadingInset: 16)

                    SettingsSuiteActionRow(
                        title: "Account ID",
                        subtitle: viewModel.revealAccountID ? account.accountID : account.maskedAccountID,
                        trailingLabel: viewModel.revealAccountID ? "Hide" : "Reveal"
                    ) {
                        viewModel.revealAccountID.toggle()
                    }

                    SettingsSuiteDivider(leadingInset: 16)

                    HStack {
                        Text("Relay & mesh")
                            .font(SettingsSuiteMetrics.rowLabelFont)
                            .foregroundStyle(palette.foreground.color)
                        Spacer()
                        Text(account.meshBound ? account.relayHostLabel : "Unbound")
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(account.deletionPending ? "Account deletion pending" : "Signed out")
                            .font(SettingsSuiteMetrics.rowLabelMediumFont)
                            .foregroundStyle(palette.foreground.color)
                        Text(
                            account.deletionPending
                                ? "Finish pending deletion steps below before signing in again."
                                : "Sign back in as \(account.email) to resume Pen relay sync and account management."
                        )
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                    }
                    .padding(SettingsSuiteMetrics.rowHorizontalPadding)

                    if !account.deletionPending {
                        SettingsSuiteDivider(leadingInset: 16)

                        SettingsSuiteActionRow(
                            symbolName: "person.badge.key",
                            title: "Sign Back In",
                            isDisabled: viewModel.isMutating
                        ) {
                            Task { await viewModel.signBackInAccount() }
                        }
                    }
                }
            }

            if !account.activeSessions.isEmpty {
                SettingsSuiteSection(
                    title: "Active Sessions",
                    footer: "Revoking a session immediately signs out that client."
                ) {
                    ForEach(Array(account.activeSessions.enumerated()), id: \.element.id) { index, session in
                        if index > 0 {
                            SettingsSuiteDivider(leadingInset: 16)
                        }
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(session.deviceLabel)
                                    .font(SettingsSuiteMetrics.rowLabelFont)
                                    .foregroundStyle(palette.foreground.color)
                                Text("\(session.locationSummary) · \(session.lastActiveLabel)")
                                    .font(SettingsSuiteMetrics.rowValueFont)
                                    .foregroundStyle(palette.foregroundMuted.color)
                            }
                            Spacer(minLength: 8)
                            if session.isCurrentSession {
                                Text("This device")
                                    .font(SettingsSuiteMetrics.rowCaptionFont)
                                    .foregroundStyle(palette.foregroundMuted.color)
                            } else {
                                Button("Revoke") {
                                    viewModel.requestConfirmation(
                                        .revokeWebSession(sessionID: session.id, deviceLabel: session.deviceLabel)
                                    )
                                }
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.danger.color)
                                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                        .padding(.vertical, 8)
                    }
                }
            }

            if account.isSignedIn {
                SettingsSuiteSection(title: "Session & Mesh") {
                    SettingsSuiteActionRow(
                        symbolName: "rectangle.portrait.and.arrow.right",
                        title: "Sign Out",
                        isDestructive: true,
                        isDisabled: viewModel.isMutating
                    ) {
                        viewModel.requestConfirmation(.signOut(email: account.email))
                    }

                    if account.meshBound {
                        SettingsSuiteDivider()
                        SettingsSuiteActionRow(
                            symbolName: "link.badge.minus",
                            title: "Unbind Mesh from Account",
                            subtitle: "Detaches \(account.relayHostLabel) from cloud sync.",
                            isDestructive: true,
                            isDisabled: viewModel.isMutating
                        ) {
                            viewModel.requestConfirmation(.unbindMesh(hostLabel: account.relayHostLabel))
                        }
                    }
                }

                SettingsSuiteSection(
                    title: "Danger Zone",
                    footer: "Deleting your account permanently revokes cloud relay, push tokens, and mesh bindings."
                ) {
                    SettingsSuiteNavigationRow(
                        symbolName: "person.crop.circle.badge.xmark",
                        title: account.deletionPending ? "Continue Account Deletion" : "Delete Account",
                        trailingValue: account.deletionPending ? "Pending" : nil,
                        isAttentionValue: account.deletionPending,
                        isDestructive: true,
                        action: onOpenDeleteAccount
                    )
                }
            } else if account.deletionPending {
                SettingsSuiteSection(
                    title: "Pending Deletion Recovery",
                    footer: "An earlier account deletion did not finish every cleanup step. Resume deletion to complete revocation."
                ) {
                    SettingsSuiteNavigationRow(
                        symbolName: "person.crop.circle.badge.xmark",
                        title: "Continue Account Deletion",
                        trailingValue: "Pending",
                        isAttentionValue: true,
                        isDestructive: true,
                        action: onOpenDeleteAccount
                    )
                }
            }
        }
    }

    private func initials(from name: String) -> String {
        let parts = name.split(separator: " ")
        let letters = parts.prefix(2).compactMap(\.first)
        return letters.isEmpty ? "G" : String(letters).uppercased()
    }
}

// MARK: - 2. Destructive Account Deletion (`SettingsAccountDeleteRouteScreen` parity)

public struct SettingsSuiteAccountDeleteView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Delete Account") { snapshot in
            let account = snapshot.account
            let canSubmit = viewModel.deletionForm.canSubmit(profile: account)

            SettingsSuiteSection(
                title: "Permanent Deletion",
                footer: "Local repositories and threads on your paired computers are not deleted, but cloud account data and relay tokens are removed permanently."
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("This removes your GOAT Cloud account, revokes Pen relay credentials, clears push tokens, and unbinds your mesh.")
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .fixedSize(horizontal: false, vertical: true)

                    if account.activeRunsCount > 0 {
                        Text("\(account.activeRunsCount) active agent run in progress. Deletion disconnects remote relay immediately.")
                            .font(SettingsSuiteMetrics.rowCaptionFont)
                            .foregroundStyle(palette.warning.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(SettingsSuiteMetrics.rowHorizontalPadding)

                SettingsSuiteDivider(leadingInset: 16)

                SettingsSuiteToggleRow(
                    title: "I understand this cannot be undone",
                    isOn: viewModel.deletionForm.acknowledged,
                    isDisabled: viewModel.deletionForm.isSubmitting
                ) { next in
                    viewModel.deletionForm.acknowledged = next
                }
            }

            SettingsSuiteSection(
                title: "Typed Confirmation",
                footer: "Enter your account email and type \(AccountDeletionFormState.requiredPhrase) exactly."
            ) {
                if !account.deletionPending && !account.email.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Account email (\(account.email))")
                            .font(SettingsSuiteMetrics.rowCaptionFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                        TextField(account.email, text: $viewModel.deletionForm.typedEmail)
                            .font(SettingsSuiteMetrics.rowLabelFont)
                            .foregroundStyle(palette.foreground.color)
                            .textFieldStyle(.plain)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                            #endif
                            .autocorrectionDisabled()
                            .frame(minHeight: 36)
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, 10)

                    SettingsSuiteDivider(leadingInset: 16)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Type \(AccountDeletionFormState.requiredPhrase)")
                        .font(SettingsSuiteMetrics.rowCaptionFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                    TextField(AccountDeletionFormState.requiredPhrase, text: $viewModel.deletionForm.typedPhrase)
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(palette.foreground.color)
                        .textFieldStyle(.plain)
                        #if os(iOS)
                        .textInputAutocapitalization(.characters)
                        #endif
                        .autocorrectionDisabled()
                        .frame(minHeight: 36)
                }
                .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                .padding(.vertical, 10)
            }

            if !account.deletionSteps.isEmpty {
                SettingsSuiteSection(title: "Deletion Progress") {
                    ForEach(Array(account.deletionSteps.enumerated()), id: \.element.id) { index, step in
                        if index > 0 {
                            SettingsSuiteDivider(leadingInset: 16)
                        }
                        HStack {
                            Text(step.label)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(palette.foreground.color)
                            Spacer()
                            Text(step.status)
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                        }
                        .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                        .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
                    }
                }
            }

            SettingsSuiteSection {
                SettingsSuiteActionRow(
                    symbolName: "trash",
                    title: viewModel.deletionForm.isSubmitting ? "Deleting Account…" : "Delete Account Permanently",
                    isDestructive: true,
                    isDisabled: !canSubmit
                ) {
                    Task { await viewModel.submitAccountDeletion() }
                }
            }
        }
    }
}

// MARK: - 3. Appearance (`SettingsAppearanceRouteScreen` parity — System/Light/Dark + 6 Palettes)

public struct SettingsSuiteAppearanceView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Appearance") { snapshot in
            SettingsSuiteSection(title: "Color Scheme") {
                ForEach(Array(AppearancePreference.allCases.enumerated()), id: \.element.id) { index, mode in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    SettingsSuiteChoiceRow(
                        title: mode.rawValue,
                        isSelected: snapshot.appearanceMode == mode,
                        isDisabled: viewModel.isMutating
                    ) {
                        Task {
                            await viewModel.updateAppearance(mode: mode, palette: snapshot.selectedPalette)
                        }
                    }
                }
            }

            SettingsSuiteSection(
                title: "Palette",
                footer: "All six Recessed Precision palettes preserve neutral chrome and WCAG 2.2 AA contrast in Light and Dark modes."
            ) {
                ForEach(Array(SettingsThemePaletteID.allCases.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 58)
                    }
                    let spec = item.spec
                    Button {
                        Task {
                            await viewModel.updateAppearance(mode: snapshot.appearanceMode, palette: item)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            paletteSwatchPair(spec: spec)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.displayName)
                                    .font(SettingsSuiteMetrics.rowLabelFont)
                                    .foregroundStyle(palette.foreground.color)
                                Text("\(spec.lightCanvas.hexString) · \(spec.darkCanvas.hexString)")
                                    .font(SettingsSuiteMetrics.rowCaptionFont)
                                    .foregroundStyle(palette.foregroundMuted.color)
                                    .goatTabularDigits()
                            }
                            Spacer(minLength: 8)
                            if snapshot.selectedPalette == item {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(palette.foreground.color)
                            }
                        }
                        .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                        .padding(.vertical, 10)
                        .frame(minHeight: GoatTokens.Layout.minTouchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isMutating)
                    .accessibilityAddTraits(snapshot.selectedPalette == item ? .isSelected : [])
                }
            }

            SettingsSuiteSection(title: "Text & Host Sync") {
                SettingsSuiteMenuRow(
                    symbolName: "textformat.size",
                    title: "Interface text size",
                    selectedLabel: snapshot.fontScale.rawValue,
                    options: SettingsFontScalePreset.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.fontScale },
                    isDisabled: viewModel.isMutating
                ) { next in
                    Task { await viewModel.setFontScale(next) }
                }

                SettingsSuiteDivider()

                SettingsSuiteToggleRow(
                    symbolName: "desktopcomputer",
                    title: "Sync computer theme",
                    subtitle: "Use custom palette settings configured on your connected host.",
                    isOn: snapshot.syncComputerTheme,
                    isDisabled: viewModel.isMutating
                ) { enabled in
                    Task { await viewModel.setSyncComputerTheme(enabled) }
                }
            }
        }
    }

    private func paletteSwatchPair(spec: SettingsThemePaletteSpec) -> some View {
        HStack(spacing: -6) {
            Circle()
                .fill(spec.lightCanvas.color)
                .frame(width: 20, height: 20)
                .overlay(
                    Circle()
                        .fill(spec.lightAccent.color)
                        .frame(width: 7, height: 7)
                )
                .overlay(Circle().strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.hairlineWidth))

            Circle()
                .fill(spec.darkCanvas.color)
                .frame(width: 20, height: 20)
                .overlay(
                    Circle()
                        .fill(spec.darkAccent.color)
                        .frame(width: 7, height: 7)
                )
                .overlay(Circle().strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.hairlineWidth))
        }
        .frame(width: 34, alignment: .leading)
        .accessibilityHidden(true)
    }
}

// MARK: - 4. Language (`SettingsLanguageRouteScreen` parity — System + 9 Locales)

public struct SettingsSuiteLanguageView: View {
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Language") { snapshot in
            SettingsSuiteSection(
                footer: "Applies immediately across GOAT 2 Mobile menus, date formats, and assistant prompts."
            ) {
                ForEach(Array(SettingsLocaleOption.allCases.enumerated()), id: \.element.id) { index, locale in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    SettingsSuiteChoiceRow(
                        title: locale.nativeDisplayName,
                        subtitle: locale == .system ? locale.englishName : "\(locale.englishName) · \(locale.rawValue)",
                        isSelected: snapshot.locale == locale,
                        isDisabled: viewModel.isMutating
                    ) {
                        Task { await viewModel.setLocale(locale) }
                    }
                }
            }
        }
    }
}

// MARK: - 5. Navigation & Project Grouping (`SettingsNavigationRouteScreen` parity)

public struct SettingsSuiteNavigationGroupingView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Navigation & Grouping") { snapshot in
            SettingsSuiteSection(
                title: "Navigation Tabs",
                footer: "Phones show the first four visible sections. Settings always stays last."
            ) {
                let enabledTabs = snapshot.navigationTabs.filter { !$0.isHidden }
                ForEach(Array(snapshot.navigationTabs.enumerated()), id: \.element.id) { index, tab in
                    if index > 0 {
                        SettingsSuiteDivider()
                    }
                    HStack(spacing: 10) {
                        Image(systemName: tab.sfSymbol)
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(tab.isHidden ? palette.iconMuted.color : palette.icon.color)
                            .frame(width: SettingsSuiteMetrics.iconGutterWidth)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(tab.title)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(tab.isHidden ? palette.foregroundMuted.color : palette.foreground.color)
                            Text(slotDescription(for: tab, enabledTabs: enabledTabs))
                                .font(SettingsSuiteMetrics.rowCaptionFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                        }

                        Spacer(minLength: 4)

                        Button {
                            Task { await viewModel.toggleNavigationTabVisibility(id: tab.id) }
                        } label: {
                            Image(systemName: tab.isHidden ? "eye.slash" : "eye")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(palette.iconMuted.color)
                                .goatMinTouchTarget()
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isMutating)
                        .accessibilityLabel(tab.isHidden ? "Show \(tab.title)" : "Hide \(tab.title)")

                        Button {
                            Task { await viewModel.moveNavigationTab(id: tab.id, direction: -1) }
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(index == 0 ? palette.border.color : palette.icon.color)
                                .goatMinTouchTarget()
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isMutating || index == 0)
                        .accessibilityLabel("Move \(tab.title) up")

                        Button {
                            Task { await viewModel.moveNavigationTab(id: tab.id, direction: 1) }
                        } label: {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(
                                    index == snapshot.navigationTabs.count - 1 ? palette.border.color : palette.icon.color
                                )
                                .goatMinTouchTarget()
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isMutating || index == snapshot.navigationTabs.count - 1)
                        .accessibilityLabel("Move \(tab.title) down")
                    }
                    .padding(.leading, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.trailing, 8)
                    .padding(.vertical, 6)
                }
            }

            SettingsSuiteSection(title: "Project Grouping") {
                SettingsSuiteMenuRow(
                    symbolName: "folder",
                    title: "Group projects",
                    subtitle: "Controls how repositories group in the Threads sidebar.",
                    selectedLabel: snapshot.projectGrouping.rawValue,
                    options: SettingsProjectGroupingMode.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.projectGrouping },
                    isDisabled: viewModel.isMutating
                ) { next in
                    Task { await viewModel.setProjectGrouping(next) }
                }
            }
        }
    }

    private func slotDescription(
        for tab: SettingsNavigationTabItem,
        enabledTabs: [SettingsNavigationTabItem]
    ) -> String {
        if tab.isHidden { return "Hidden" }
        guard let pos = enabledTabs.firstIndex(where: { $0.id == tab.id }) else { return "In Settings" }
        return pos < 4 ? "Tab \(pos + 1)" : "In Settings"
    }
}

// MARK: - 6. Keyboard & Voice (`SettingsKeyboardRouteScreen` + Microphone parity)

public struct SettingsSuiteKeyboardVoiceView: View {
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Keyboard & Voice") { snapshot in
            SettingsSuiteSection(
                title: "Return Key",
                footer: "Applies to the composer when a hardware keyboard is connected."
            ) {
                ForEach(Array(SettingsReturnKeyBehavior.allCases.enumerated()), id: \.element.id) { index, option in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    SettingsSuiteChoiceRow(
                        title: option.rawValue,
                        subtitle: option.detail,
                        isSelected: snapshot.returnKeyBehavior == option,
                        isDisabled: viewModel.isMutating
                    ) {
                        Task { await viewModel.setReturnKeyBehavior(option) }
                    }
                }
            }

            SettingsSuiteSection(title: "Composer Assistance") {
                SettingsSuiteToggleRow(
                    symbolName: "text.cursor",
                    title: "Host prompt suggestions",
                    subtitle: "Suggest follow-up prompts based on repository and thread context.",
                    isOn: snapshot.hostPromptSuggestionsEnabled,
                    isDisabled: viewModel.isMutating
                ) { enabled in
                    Task { await viewModel.setHostPromptSuggestions(enabled) }
                }
            }

            SettingsSuiteSection(title: "Voice & Microphone") {
                SettingsSuiteMenuRow(
                    symbolName: "mic",
                    title: "Voice capture mode",
                    selectedLabel: snapshot.voiceInputMode.rawValue,
                    options: SettingsVoiceInputMode.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.voiceInputMode },
                    isDisabled: viewModel.isMutating
                ) { mode in
                    Task {
                        await viewModel.setVoiceSettings(
                            mode: mode,
                            bluetoothHandsFree: snapshot.bluetoothHandsFreeEnabled
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteToggleRow(
                    symbolName: "headphones",
                    title: "Allow Bluetooth hands-free",
                    subtitle: "Use paired headset microphones when dictating prompts.",
                    isOn: snapshot.bluetoothHandsFreeEnabled,
                    isDisabled: viewModel.isMutating
                ) { enabled in
                    Task {
                        await viewModel.setVoiceSettings(
                            mode: snapshot.voiceInputMode,
                            bluetoothHandsFree: enabled
                        )
                    }
                }
            }
        }
    }
}

// MARK: - 7. Decision Inbox & Follow-ups

public struct SettingsSuiteDecisionFollowUpView: View {
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Decision Inbox & Follow-ups") { snapshot in
            SettingsSuiteSection(title: "Decision Inbox & Alerts") {
                SettingsSuiteToggleRow(
                    symbolName: "bell.badge",
                    title: "Decision approval alerts",
                    subtitle: "Notify immediately when an agent waits on approval or input.",
                    isOn: snapshot.decisionPushEnabled,
                    isDisabled: viewModel.isMutating
                ) { enabled in
                    Task {
                        await viewModel.setDecisionAndFollowUp(
                            privacy: snapshot.notificationPrivacy,
                            decisionPush: enabled,
                            followUp: snapshot.followUpBehavior,
                            autoSettle: snapshot.autoSettleThreadsEnabled,
                            toolVisibility: snapshot.toolCallVisibility
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "lock.shield",
                    title: "Lock-screen privacy",
                    selectedLabel: snapshot.notificationPrivacy.displayTitle,
                    options: NotificationPrivacyMode.allCases,
                    optionLabel: \.displayTitle,
                    isSelected: { $0 == snapshot.notificationPrivacy },
                    isDisabled: viewModel.isMutating
                ) { privacy in
                    Task {
                        await viewModel.setDecisionAndFollowUp(
                            privacy: privacy,
                            decisionPush: snapshot.decisionPushEnabled,
                            followUp: snapshot.followUpBehavior,
                            autoSettle: snapshot.autoSettleThreadsEnabled,
                            toolVisibility: snapshot.toolCallVisibility
                        )
                    }
                }
            }

            SettingsSuiteSection(
                title: "While Agent Is Running",
                footer: "Controls what happens when you send another message mid-turn."
            ) {
                ForEach(Array(SettingsFollowUpBehavior.allCases.enumerated()), id: \.element.id) { index, behavior in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    SettingsSuiteChoiceRow(
                        title: behavior.rawValue,
                        subtitle: behavior.detail,
                        isSelected: snapshot.followUpBehavior == behavior,
                        isDisabled: viewModel.isMutating
                    ) {
                        Task {
                            await viewModel.setDecisionAndFollowUp(
                                privacy: snapshot.notificationPrivacy,
                                decisionPush: snapshot.decisionPushEnabled,
                                followUp: behavior,
                                autoSettle: snapshot.autoSettleThreadsEnabled,
                                toolVisibility: snapshot.toolCallVisibility
                            )
                        }
                    }
                }
            }

            SettingsSuiteSection(title: "Threads") {
                SettingsSuiteToggleRow(
                    symbolName: "checkmark.circle",
                    title: "Auto-settle completed threads",
                    subtitle: "Move finished threads out of Priority once read.",
                    isOn: snapshot.autoSettleThreadsEnabled,
                    isDisabled: viewModel.isMutating
                ) { enabled in
                    Task {
                        await viewModel.setDecisionAndFollowUp(
                            privacy: snapshot.notificationPrivacy,
                            decisionPush: snapshot.decisionPushEnabled,
                            followUp: snapshot.followUpBehavior,
                            autoSettle: enabled,
                            toolVisibility: snapshot.toolCallVisibility
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "list.bullet.rectangle",
                    title: "Tool calls in chat",
                    selectedLabel: snapshot.toolCallVisibility.rawValue,
                    options: SettingsToolCallVisibility.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.toolCallVisibility },
                    isDisabled: viewModel.isMutating
                ) { visibility in
                    Task {
                        await viewModel.setDecisionAndFollowUp(
                            privacy: snapshot.notificationPrivacy,
                            decisionPush: snapshot.decisionPushEnabled,
                            followUp: snapshot.followUpBehavior,
                            autoSettle: snapshot.autoSettleThreadsEnabled,
                            toolVisibility: visibility
                        )
                    }
                }
            }
        }
    }
}
