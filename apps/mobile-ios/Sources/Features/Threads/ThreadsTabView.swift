import SwiftUI

public struct ThreadsTabView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var workspace: WorkspaceViewModel
    @State private var viewModel = ThreadsViewModel()

    public init(workspace: WorkspaceViewModel) {
        self.workspace = workspace
    }

    public var body: some View {
        let primaryAction = viewModel.resolvePrimaryHeaderAction(snapshot: workspace.snapshot)
        VStack(spacing: 0) {
            WorkspaceTabHeader(
                accountInitials: workspace.accountInitials,
                trailingSymbol: "square.and.pencil",
                trailingAccessibilityLabel: trailingHeaderLabel(for: primaryAction),
                onAccountTap: { workspace.isMachinePickerPresented = true },
                onTrailingTap: {
                    switch primaryAction {
                    case .composeNewThread(let defaultBot, _):
                        viewModel.beginNewThreadCompose(defaultBot: defaultBot)
                    case .pairMachine:
                        workspace.presentPairing()
                    }
                }
            ) {
                WorkspaceMachinePill(machine: workspace.snapshot?.activeMachine) {
                    workspace.isMachinePickerPresented = true
                }
            }

            ThreadsFilterBarView(
                viewModel: viewModel,
                machines: workspace.snapshot?.machines ?? [],
                onQueryChanged: {
                    Task { await viewModel.executeSearch(using: workspace.client) }
                }
            )
            Divider().overlay(palette.border.color)

            if let actionError = viewModel.actionErrorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(palette.danger.color)
                        .accessibilityHidden(true)
                    Text(actionError)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.danger.color)
                    Spacer()
                }
                .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
                .padding(.vertical, 8)
            }

            content
        }
        .background(palette.screen.color)
        .sheet(
            isPresented: $viewModel.isNewThreadSheetPresented,
            onDismiss: { viewModel.cancelNewThreadCompose() }
        ) {
            NewThreadComposeSheetView(
                availableBots: workspace.snapshot?.bots ?? [],
                viewModel: viewModel
            ) {
                Task {
                    let expectedTab = workspace.selectedTab
                    let expectedMachineID = workspace.snapshot?.activeMachine?.id
                    let expectedThreadID = workspace.selectedThreadID
                    let expectedThreadMachineID = workspace.selectedThreadMachineID
                    if let created = await viewModel.submitNewThread(using: workspace.client) {
                        await workspace.refresh()
                        await viewModel.executeSearch(using: workspace.client)
                        workspace.openLaunchedThreadIfContextUnchanged(
                            created,
                            expectedTab: expectedTab,
                            expectedActiveMachineID: expectedMachineID,
                            expectedSelectedThreadID: expectedThreadID,
                            expectedSelectedThreadMachineID: expectedThreadMachineID
                        )
                    }
                }
            }
            .environment(\.goatPalette, palette)
        }
        .onChange(of: viewModel.searchQuery) { _, _ in
            Task { await viewModel.executeSearch(using: workspace.client) }
        }
        .onChange(of: workspace.pendingThreadsFilterScope) { _, pendingScope in
            if let pendingScope {
                applyPendingScope(pendingScope)
            }
        }
        .onChange(of: workspace.snapshot?.machines.map(\.id) ?? []) { _, machineIDs in
            viewModel.invalidateForMachineChange(validMachineIDs: Set(machineIDs))
            Task { await viewModel.executeSearch(using: workspace.client) }
        }
        .onChange(of: workspace.snapshot?.activeMachine?.id) { _, _ in
            let valid = Set(workspace.snapshot?.machines.map(\.id) ?? [])
            viewModel.invalidateForMachineChange(validMachineIDs: valid)
            Task { await viewModel.executeSearch(using: workspace.client) }
        }
        .task {
            if let pendingScope = workspace.pendingThreadsFilterScope {
                applyPendingScope(pendingScope)
            } else if case .loaded = workspace.loadState, !viewModel.hasSyncedRemoteSearch {
                await viewModel.executeSearch(using: workspace.client)
            }
        }
    }

    private func applyPendingScope(_ scope: ThreadsFilterScope) {
        viewModel.filterScope = scope
        workspace.pendingThreadsFilterScope = nil
        Task { await viewModel.executeSearch(using: workspace.client) }
    }

    private func trailingHeaderLabel(for action: ThreadsPrimaryHeaderAction) -> String {
        switch action {
        case .composeNewThread:
            return "New thread"
        case .pairMachine:
            return "Pair a machine"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch workspace.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Loading threads", rowCount: 4)
        case .failed(let message):
            GoatErrorStateView(
                symbolName: "bolt.slash",
                title: "Threads unavailable",
                message: message,
                onRetry: { Task { await workspace.refresh() } },
                secondaryTitle: "Pair machine",
                onSecondary: { workspace.presentPairing() }
            )
        case .loaded(let snapshot):
            let resolved = viewModel.resolvedThreads(from: snapshot.threads)
            let canLoadMore = viewModel.hasMore || (!viewModel.hasSyncedRemoteSearch && snapshot.hasMoreThreads)
            if resolved.isEmpty && !canLoadMore {
                GoatEmptyStateView(
                    symbolName: viewModel.filterScope == .archived ? "archivebox" : "text.alignleft",
                    title: viewModel.filterScope == .archived ? "No archived threads" : "No matching threads",
                    subtitle: "Clear filters or pair a host to view active conversations.",
                    actionTitle: "Reset filters",
                    onAction: {
                        viewModel.clearAllFilters()
                        Task { await viewModel.executeSearch(using: workspace.client) }
                    }
                )
            } else {
                List {
                    if resolved.isEmpty {
                        Text("No matches on the first page. Load older threads to search further back.")
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .padding(.vertical, 8)
                            .listRowInsets(rowInsets)
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    } else if viewModel.layoutMode == .grouped {
                        let groups = viewModel.groupedByProject(from: resolved)
                        ForEach(groups, id: \.project) { group in
                            Section {
                                ForEach(group.items) { thread in
                                    rowView(for: thread)
                                }
                            } header: {
                                HStack {
                                    Text(group.project)
                                        .font(GoatTokens.Typography.sectionTitle)
                                        .foregroundStyle(palette.foregroundMuted.color)
                                    Spacer()
                                    Text("\(group.items.count)")
                                        .font(GoatTokens.Typography.caption)
                                        .foregroundStyle(palette.foregroundMuted.color)
                                        .goatTabularDigits()
                                }
                                .padding(.horizontal, 4)
                                .textCase(nil)
                            }
                            .listSectionSeparator(.hidden)
                        }
                    } else {
                        ForEach(resolved) { thread in
                            rowView(for: thread)
                        }
                    }

                    if canLoadMore {
                        HStack {
                            Spacer()
                            GoatSecondaryButton(
                                viewModel.isLoadingMore ? "Loading..." : "Load older threads",
                                systemImage: "arrow.down.circle",
                                isDisabled: viewModel.isLoadingMore
                            ) {
                                Task {
                                    if !viewModel.hasSyncedRemoteSearch {
                                        await viewModel.executeSearch(using: workspace.client)
                                    }
                                    await viewModel.loadMore(using: workspace.client)
                                }
                            }
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        .listRowInsets(rowInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.screen.color)
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await workspace.refresh()
                    await viewModel.executeSearch(using: workspace.client)
                }
            }
        }
    }

    private var rowInsets: EdgeInsets {
        EdgeInsets(
            top: 6,
            leading: GoatTokens.Layout.screenHorizontalPadding,
            bottom: 6,
            trailing: GoatTokens.Layout.screenHorizontalPadding
        )
    }

    private func rowView(for thread: ThreadSummary) -> some View {
        ThreadRowCard(
            thread: thread,
            onOpen: { workspace.openThread(id: thread.id, machineID: thread.machineID) },
            onTogglePin: {
                Task {
                    _ = await viewModel.togglePin(thread: thread, using: workspace.client)
                    await workspace.refresh()
                }
            },
            onToggleArchive: {
                Task {
                    _ = await viewModel.toggleArchive(thread: thread, using: workspace.client)
                    await workspace.refresh()
                }
            }
        )
        .listRowInsets(rowInsets)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }
}
