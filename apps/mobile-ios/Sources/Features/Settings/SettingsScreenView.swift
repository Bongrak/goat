import SwiftUI

/// M4-C Settings surface covering Appearance, Notification Preferences, Privacy & Security
/// (`showAgentCursor`, biometric lock, biometric-gated protected apps), and Account sign-out/sign-in.
public struct SettingsScreenView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsViewModel
    public let onNavigateBack: (() -> Void)?
    public let onAppearanceApplied: ((AppearancePreference) -> Void)?

    public init(
        viewModel: SettingsViewModel,
        onNavigateBack: (() -> Void)? = nil,
        onAppearanceApplied: ((AppearancePreference) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onNavigateBack = onNavigateBack
        self.onAppearanceApplied = onAppearanceApplied
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.border.color)
            contentBody
        }
        .background(palette.screen.color)
        .task {
            if case .idle = viewModel.loadState {
                await viewModel.load()
            }
        }
        .confirmationDialog(
            viewModel.pendingConfirmation?.title ?? "",
            isPresented: Binding(
                get: { viewModel.pendingConfirmation != nil },
                set: { if !$0 { viewModel.cancelConfirmation() } }
            ),
            titleVisibility: .visible
        ) {
            if let pending = viewModel.pendingConfirmation {
                Button(pending.confirmButtonTitle, role: .destructive) {
                    if let claimed = viewModel.claimPendingConfirmation(matching: pending) {
                        Task { await viewModel.executeClaimedConfirmation(claimed) }
                    }
                }
                Button("Cancel", role: .cancel) {
                    viewModel.cancelConfirmation()
                }
            }
        } message: {
            Text(viewModel.pendingConfirmation?.message ?? "")
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            if let onNavigateBack {
                Button(action: onNavigateBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.icon.color)
                        .goatMinTouchTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }
            Text("Settings")
                .font(.headline)
                .foregroundStyle(palette.foreground.color)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                Task { await viewModel.load() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.icon.color)
                    .goatMinTouchTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Refresh settings")
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .frame(minHeight: GoatTokens.Layout.workspaceHeaderHeight)
    }

    @ViewBuilder
    private var contentBody: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Loading settings", rowCount: 4)
        case .failed(let message):
            GoatErrorStateView(
                title: "Could not load settings",
                message: message,
                onRetry: { Task { await viewModel.load() } }
            )
        case .loaded(let snapshot):
            ScrollView {
                VStack(alignment: .leading, spacing: GoatTokens.Layout.sectionSpacing) {
                    if snapshot.isOffline {
                        offlineBanner
                    }
                    if let error = viewModel.actionErrorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(palette.danger.color)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let banner = viewModel.statusBannerMessage {
                        Text(banner)
                            .font(.footnote)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    SettingsAppearanceCard(selected: snapshot.appearance) { pref in
                        Task {
                            if let saved = await viewModel.updateAppearance(pref) {
                                onAppearanceApplied?(saved)
                            }
                        }
                    }

                    SettingsNotificationPrefsCard(
                        snapshot: snapshot,
                        onTogglePush: { enabled in
                            Task { await viewModel.setPushNotificationsEnabled(enabled) }
                        },
                        onToggleQuietHours: { enabled in
                            Task { await viewModel.setQuietHoursEnabled(enabled) }
                        },
                        onSelectPrivacy: { mode in
                            Task { await viewModel.updateNotificationPrivacy(mode) }
                        }
                    )

                    SettingsPrivacySecurityCard(
                        snapshot: snapshot,
                        isBusy: viewModel.isMutating,
                        onToggleAgentCursor: { enabled in
                            Task { await viewModel.setShowAgentCursor(enabled) }
                        },
                        onToggleBiometricLock: { enabled in
                            Task { await viewModel.setRequireBiometricLock(enabled) }
                        },
                        onToggleProtectedApp: { appID in
                            Task { await viewModel.toggleProtectedApp(appID: appID) }
                        }
                    )

                    SettingsAccountCard(
                        account: snapshot.account,
                        isBusy: viewModel.isMutating,
                        onRequestSignOut: { viewModel.requestSignOutConfirmation() },
                        onSignBackIn: { Task { await viewModel.signBackIn() } }
                    )
                }
                .padding(GoatTokens.Layout.screenHorizontalPadding)
            }
            .refreshable {
                await viewModel.load()
            }
        }
    }

    private var offlineBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.warning.color)
                .accessibilityHidden(true)
            Text("Offline mode — changes apply locally and sync once a host reconnects.")
                .font(.footnote)
                .foregroundStyle(palette.foreground.color)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(12)
        .goatCardStyle(palette)
        .accessibilityElement(children: .combine)
    }
}
