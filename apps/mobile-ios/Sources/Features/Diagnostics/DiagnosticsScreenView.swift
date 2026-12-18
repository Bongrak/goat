import SwiftUI

/// M4-C Diagnostics surface displaying redacted runtime/connection/cache health,
/// redacted copy/export actions, and confirmed volatile cache clearing.
public struct DiagnosticsScreenView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: DiagnosticsViewModel
    public let onNavigateBack: (() -> Void)?
    public let onExportReady: ((RedactedDiagnosticsExport) -> Void)?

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
            Text("Diagnostics")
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
            .accessibilityLabel("Refresh diagnostics")
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .frame(minHeight: GoatTokens.Layout.workspaceHeaderHeight)
    }

    @ViewBuilder
    private var contentBody: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Collecting redacted diagnostics", rowCount: 3)
        case .failed(let message):
            GoatErrorStateView(
                title: "Could not load diagnostics",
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
            Text("Offline — diagnostics reflect local device health and cached telemetry.")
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
