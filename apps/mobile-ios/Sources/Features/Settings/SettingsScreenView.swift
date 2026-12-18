import SwiftUI

/// Native iOS Settings surface matching RN inset-grouped `24pt` section chrome on the
/// `#F1F2F4` / `#0B0B0D` sheet floor with Appearance, Notifications, Privacy & Security, and Account.
public struct SettingsScreenView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsViewModel
    public let onNavigateBack: (() -> Void)?
    public let onAppearanceApplied: ((AppearancePreference) -> Void)?

    @ScaledMetric(relativeTo: .subheadline) private var bannerFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize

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
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        VStack(spacing: 0) {
            RNInsetGroupedHeaderBar(
                chrome: chrome,
                title: "Settings",
                refreshAccessibilityLabel: "Refresh settings",
                onNavigateBack: onNavigateBack,
                onRefresh: { Task { await viewModel.load() } }
            )
            contentBody(chrome: chrome)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(chrome.sheetFloor.color)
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

    @ViewBuilder
    private func contentBody(chrome: RNInsetGroupedPalette) -> some View {
        switch viewModel.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Loading settings", rowCount: 4)
                .background(chrome.sheetFloor.color)
        case .failed(let message):
            GoatErrorStateView(
                title: "Could not load settings",
                message: DiagnosticsDisplayCopy.sanitizeUserFacingText(message),
                onRetry: { Task { await viewModel.load() } }
            )
            .background(chrome.sheetFloor.color)
        case .loaded(let snapshot):
            ScrollView {
                loadedSectionsContent(snapshot: snapshot, chrome: chrome)
            }
            .background(chrome.sheetFloor.color)
            .refreshable {
                await viewModel.load()
            }
        }
    }

    @ViewBuilder
    internal func loadedSectionsContent(
        snapshot: SettingsSnapshot,
        chrome: RNInsetGroupedPalette
    ) -> some View {
        VStack(alignment: .leading, spacing: RNInsetGroupedMetrics.sectionSpacing) {
            if snapshot.isOffline {
                offlineBanner(chrome: chrome)
            }
            if let error = viewModel.actionErrorMessage {
                Text(DiagnosticsDisplayCopy.sanitizeUserFacingText(error))
                    .font(.system(size: bannerFontSize, weight: .regular))
                    .foregroundStyle(chrome.dangerInk.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, RNInsetGroupedMetrics.sectionHeaderHorizontalPadding)
            } else if let banner = viewModel.statusBannerMessage {
                Text(DiagnosticsDisplayCopy.sanitizeUserFacingText(banner))
                    .font(.system(size: bannerFontSize, weight: .regular))
                    .foregroundStyle(chrome.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, RNInsetGroupedMetrics.sectionHeaderHorizontalPadding)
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
        .padding(.top, 12)
        .padding(.bottom, 28)
    }

    /// Non-scrolling composite of the exact header + loaded sections for headless `ImageRenderer` snapshot proof.
    @ViewBuilder
    internal func snapshotRenderableView(
        for snapshot: SettingsSnapshot,
        palette resolvedPalette: GoatColorPalette
    ) -> some View {
        let chrome = RNInsetGroupedPalette.resolved(for: resolvedPalette)
        VStack(spacing: 0) {
            RNInsetGroupedHeaderBar(
                chrome: chrome,
                title: "Settings",
                refreshAccessibilityLabel: "Refresh settings",
                onNavigateBack: onNavigateBack,
                onRefresh: { Task { await viewModel.load() } }
            )
            loadedSectionsContent(snapshot: snapshot, chrome: chrome)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .background(chrome.sheetFloor.color)
        .environment(\.goatPalette, resolvedPalette)
    }

    private func offlineBanner(chrome: RNInsetGroupedPalette) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(chrome.warningInk.color)
                .frame(width: RNInsetGroupedMetrics.rowIconLeadingWidth)
                .accessibilityHidden(true)
            Text("Offline mode — changes apply locally and sync once a host reconnects.")
                .font(.system(size: bannerFontSize, weight: .regular))
                .foregroundStyle(chrome.foreground.color)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
        }
        .padding(.horizontal, RNInsetGroupedMetrics.rowHorizontalPadding)
        .padding(.vertical, 14)
        .background(chrome.groupedSection.color)
        .clipShape(
            RoundedRectangle(
                cornerRadius: RNInsetGroupedMetrics.sectionCornerRadius,
                style: .continuous
            )
        )
        .padding(.horizontal, RNInsetGroupedMetrics.sectionHorizontalInset)
        .accessibilityElement(children: .combine)
    }
}
