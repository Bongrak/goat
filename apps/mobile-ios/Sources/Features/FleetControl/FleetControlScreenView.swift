import SwiftUI

/// M4-C Bot & Fleet Control surface displaying overview metrics before lists (PHIL-07),
/// separated scope toggle and status radio filter bar (PHIL-05), and confirmation dialogs for
/// high-impact Run Now and active-agent drain actions (P0-4).
public struct FleetControlScreenView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: FleetControlViewModel
    public let onNavigateBack: (() -> Void)?

    public init(
        viewModel: FleetControlViewModel,
        onNavigateBack: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onNavigateBack = onNavigateBack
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
                Button(
                    pending.confirmButtonTitle,
                    role: pending.isDestructive ? .destructive : nil
                ) {
                    let confirmed = pending
                    viewModel.cancelConfirmation()
                    Task { await viewModel.confirmPendingAction(confirmed) }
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
            Text("Bot & Fleet Control")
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
            .accessibilityLabel("Refresh fleet")
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .frame(minHeight: GoatTokens.Layout.workspaceHeaderHeight)
    }

    @ViewBuilder
    private var contentBody: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Loading bots and scheduled runs", rowCount: 3)
        case .failed(let message):
            GoatErrorStateView(
                title: "Could not load fleet status",
                message: message,
                onRetry: { Task { await viewModel.load() } }
            )
        case .loaded(let snapshot):
            VStack(spacing: 0) {
                filterBar
                Divider().overlay(palette.border.color)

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

                        // PHIL-07: Overview metrics BEFORE lists
                        FleetSummaryMetricsCard(snapshot: snapshot)

                        if viewModel.filteredAgents.isEmpty && viewModel.filteredRoutines.isEmpty {
                            let hasActiveFilter = viewModel.onlyMyAgents
                                || viewModel.statusFilter != .all
                                || !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            GoatEmptyStateView(
                                symbolName: "cpu",
                                title: hasActiveFilter ? "No matching agents or schedules" : "No agents or schedules configured",
                                subtitle: hasActiveFilter
                                    ? "Clear your search or \"Only my agents\" filter to inspect the full fleet."
                                    : "Connect a host or create a scheduled bot routine to manage fleet runs here.",
                                actionTitle: hasActiveFilter ? "Reset filters" : nil,
                                onAction: hasActiveFilter ? { viewModel.resetFilters() } : nil
                            )
                        } else {
                            if !viewModel.filteredAgents.isEmpty {
                                Text("Active Bots")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.foregroundMuted.color)
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(viewModel.filteredAgents) { agent in
                                    FleetAgentCardView(
                                        agent: agent,
                                        isBusy: viewModel.busyItemID == agent.id,
                                        onTogglePause: {
                                            if !agent.isPaused && agent.activeRunsCount > 0 {
                                                viewModel.requestDrainAgentConfirmation(agentID: agent.id)
                                            } else {
                                                Task { await viewModel.toggleAgentPaused(agentID: agent.id) }
                                            }
                                        }
                                    )
                                }
                            }

                            if !viewModel.filteredRoutines.isEmpty {
                                Text("Scheduled Runs")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.foregroundMuted.color)
                                    .accessibilityAddTraits(.isHeader)
                                    .padding(.top, 4)
                                ForEach(viewModel.filteredRoutines) { routine in
                                    FleetRoutineCardView(
                                        routine: routine,
                                        isBusy: viewModel.busyItemID == routine.id,
                                        onTogglePause: {
                                            Task { await viewModel.toggleRoutinePaused(routineID: routine.id) }
                                        },
                                        onTriggerNow: {
                                            viewModel.requestTriggerRoutineNowConfirmation(routineID: routine.id)
                                        }
                                    )
                                }
                            }
                        }
                    }
                    .padding(GoatTokens.Layout.screenHorizontalPadding)
                }
                .refreshable {
                    await viewModel.load()
                }
            }
        }
    }

    /// PHIL-05: Strict grammar separation — scope Toggle lives on its own row,
    /// while the exclusive status chip bar carries ONLY radio status options.
    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            GoatSearchField("Search bots, routines, or hosts", text: $viewModel.searchQuery)

            Toggle(isOn: $viewModel.onlyMyAgents) {
                Text("Only my agents")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.foreground.color)
            }
            .tint(palette.primary.color)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            .accessibilityLabel("Only my agents")
            .accessibilityHint("Filters both bots and scheduled runs to agents owned by you.")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FleetStatusFilterOption.allCases) { option in
                        GoatFilterChip(option.rawValue, isSelected: viewModel.statusFilter == option) {
                            viewModel.statusFilter = option
                        }
                    }
                }
            }
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .padding(.vertical, 10)
    }

    private var offlineBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.warning.color)
                .accessibilityHidden(true)
            Text("Fleet telemetry is offline — showing last synced bot states.")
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
