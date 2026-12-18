import SwiftUI

public struct BotsTabView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var workspace: WorkspaceViewModel
    @State private var viewModel = BotsViewModel()

    public init(workspace: WorkspaceViewModel) {
        self.workspace = workspace
    }

    public var body: some View {
        let primaryAction = viewModel.resolvePrimaryHeaderAction(snapshot: workspace.snapshot)
        VStack(spacing: 0) {
            WorkspaceTabHeader(
                accountInitials: workspace.accountInitials,
                trailingSymbol: "plus",
                trailingAccessibilityLabel: trailingHeaderLabel(for: primaryAction),
                onAccountTap: { workspace.isMachinePickerPresented = true },
                onTrailingTap: {
                    switch primaryAction {
                    case .quickLaunch(let bot):
                        viewModel.beginQuickLaunch(for: bot)
                    case .pairMachine:
                        workspace.presentPairing()
                    }
                }
            ) {
                WorkspaceMachinePill(machine: workspace.snapshot?.activeMachine) {
                    workspace.isMachinePickerPresented = true
                }
            }

            filterBar
            Divider().overlay(palette.border.color)

            content
        }
        .background(palette.screen.color)
        .sheet(
            item: $viewModel.launchingBot,
            onDismiss: { viewModel.cancelQuickLaunch() }
        ) { bot in
            BotQuickPromptSheetView(bot: bot, viewModel: viewModel) {
                Task {
                    let expectedTab = workspace.selectedTab
                    let expectedMachineID = workspace.snapshot?.activeMachine?.id
                    let expectedThreadID = workspace.selectedThreadID
                    let expectedThreadMachineID = workspace.selectedThreadMachineID
                    if let created = await viewModel.submitQuickLaunch(using: workspace.client) {
                        await workspace.refresh()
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
    }

    private var filterBar: some View {
        VStack(spacing: 8) {
            GoatSearchField("Search bots or schedules", text: $viewModel.searchQuery)

            HStack(spacing: 8) {
                GoatFilterChip(
                    "Owned only",
                    isSelected: viewModel.ownedAgentsOnly
                ) {
                    viewModel.ownedAgentsOnly.toggle()
                }
                let bots = workspace.snapshot?.bots ?? []
                Text("\(viewModel.activeWorkingCount(in: bots)) running · \(viewModel.scheduledCount(in: bots)) scheduled")
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
                    .opacity(workspace.snapshot == nil ? 0 : 1)
                Spacer()
            }
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var content: some View {
        switch workspace.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Loading bots", rowCount: 3)
        case .failed(let message):
            GoatErrorStateView(
                title: "Bots unavailable",
                message: message,
                onRetry: { Task { await workspace.refresh() } },
                secondaryTitle: "Pair machine",
                onSecondary: { workspace.presentPairing() }
            )
        case .loaded(let snapshot):
            let bots = viewModel.filteredBots(from: snapshot.bots)
            if bots.isEmpty {
                GoatEmptyStateView(
                    symbolName: "cpu",
                    title: viewModel.searchQuery.isEmpty && !viewModel.ownedAgentsOnly
                        ? "No bots on this machine"
                        : "No matching bots",
                    subtitle: viewModel.searchQuery.isEmpty && !viewModel.ownedAgentsOnly
                        ? "Pair a GOAT 2 host to see active bots, routines, and quick-launch prompts."
                        : "Clear the search or \"Owned only\" filter to see all bots.",
                    actionTitle: viewModel.searchQuery.isEmpty && !viewModel.ownedAgentsOnly
                        ? "Pair a machine"
                        : "Clear filters",
                    onAction: {
                        if viewModel.searchQuery.isEmpty && !viewModel.ownedAgentsOnly {
                            workspace.presentPairing()
                        } else {
                            viewModel.searchQuery = ""
                            viewModel.ownedAgentsOnly = false
                        }
                    }
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: GoatTokens.Layout.sectionSpacing) {
                        ForEach(bots) { bot in
                            BotRosterRowCard(
                                bot: bot,
                                onOpenThread: {
                                    if let threadID = bot.activeThreadID {
                                        let machineID = workspace.resolvedMachineID(for: bot, threadID: threadID)
                                        workspace.openThread(id: threadID, machineID: machineID)
                                    } else {
                                        viewModel.beginQuickLaunch(for: bot)
                                    }
                                },
                                onQuickPrompt: {
                                    viewModel.beginQuickLaunch(for: bot)
                                }
                            )
                        }
                    }
                    .padding(GoatTokens.Layout.screenHorizontalPadding)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await workspace.refresh()
                }
            }
        }
    }

    private func trailingHeaderLabel(for action: BotsPrimaryHeaderAction) -> String {
        switch action {
        case .quickLaunch(let bot):
            return "Quick prompt \(bot.name)"
        case .pairMachine:
            return "Pair a machine"
        }
    }
}
