import SwiftUI

/// Native iOS Diagnostics surface matching RN inset-grouped `24pt` section chrome on the
/// `#F1F2F4` / `#0B0B0D` sheet floor with redacted runtime/connection/cache health,
/// redacted copy/export actions, and confirmed volatile cache clearing.
public struct DiagnosticsScreenView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: DiagnosticsViewModel
    public let onNavigateBack: (() -> Void)?
    public let onExportReady: ((RedactedDiagnosticsExport) -> Void)?

    @ScaledMetric(relativeTo: .subheadline) private var bannerFontSize: CGFloat = RNInsetGroupedMetrics.rowSubtitleFontSize

    public init(
        viewModel: DiagnosticsViewModel,
        onNavigateBack: (() -> Void)? = nil,
        onExportReady: ((RedactedDiagnosticsExport) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onNavigateBack = onNavigateBack
        self.onExportReady = onExportReady
    }

    public var body: some View {
        let chrome = RNInsetGroupedPalette.resolved(for: palette)
        VStack(spacing: 0) {
            RNInsetGroupedHeaderBar(
                chrome: chrome,
                title: "Diagnostics",
                refreshAccessibilityLabel: "Refresh diagnostics",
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
                        Task { await viewModel.executeClaimedClearVolatileCache(claimed) }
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
            GoatLoadingSkeletonView(label: "Collecting redacted diagnostics", rowCount: 3)
                .background(chrome.sheetFloor.color)
        case .failed(let message):
            GoatErrorStateView(
                title: "Could not load diagnostics",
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
        snapshot: DiagnosticsBundleSnapshot,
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

            DiagnosticsRuntimeCardView(snapshot: snapshot)

            DiagnosticsCacheHealthCardView(
                storage: snapshot.storage,
                isBusy: viewModel.isPerformingAction,
                onRequestClearCache: { viewModel.requestClearVolatileCacheConfirmation() }
            )

            DiagnosticsExportCardView(
                logs: snapshot.recentLogs,
                lastExport: viewModel.lastExportedBundle,
                isBusy: viewModel.isPerformingAction,
                onCopyBundle: {
                    Task { _ = await viewModel.copyRedactedBundle() }
                },
                onExportBundle: {
                    Task {
                        if let bundle = await viewModel.exportRedactedBundle() {
                            onExportReady?(bundle)
                        }
                    }
                }
            )
        }
        .padding(.top, 12)
        .padding(.bottom, 28)
    }

    /// Non-scrolling composite of the exact header + loaded sections for headless `ImageRenderer` snapshot proof.
    @ViewBuilder
    internal func snapshotRenderableView(
        for snapshot: DiagnosticsBundleSnapshot,
        palette resolvedPalette: GoatColorPalette
    ) -> some View {
        let chrome = RNInsetGroupedPalette.resolved(for: resolvedPalette)
        VStack(spacing: 0) {
            RNInsetGroupedHeaderBar(
                chrome: chrome,
                title: "Diagnostics",
                refreshAccessibilityLabel: "Refresh diagnostics",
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
            Text("Offline — diagnostics reflect local device health and cached telemetry.")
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
