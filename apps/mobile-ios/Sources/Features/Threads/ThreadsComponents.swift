import SwiftUI

/// Unified Threads filter bar obeying `PHIL-04` (invariant silhouette across host counts)
/// and `PHIL-05` (one control grammar: monochrome `Menu` dropdowns across all secondary filters).
public struct ThreadsFilterBarView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: ThreadsViewModel
    public let machines: [MachineSummary]
    public let onQueryChanged: () -> Void

    public init(
        viewModel: ThreadsViewModel,
        machines: [MachineSummary],
        onQueryChanged: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.machines = machines
        self.onQueryChanged = onQueryChanged
    }

    public var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                GoatSearchField("Search threads, projects, or hosts", text: $viewModel.searchQuery)
                Button {
                    viewModel.layoutMode = viewModel.layoutMode == .grouped ? .flat : .grouped
                } label: {
                    Image(systemName: viewModel.layoutMode == .grouped ? "rectangle.3.group" : "list.bullet")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(palette.icon.color)
                        .frame(width: GoatTokens.Layout.minTouchTarget, height: GoatTokens.Layout.minTouchTarget)
                        .background(palette.groupedCard.color)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Thread layout")
                .accessibilityValue(viewModel.layoutMode.rawValue)
                .accessibilityHint("Switches between grouped and flat list")
            }

            HStack(spacing: 8) {
                scopeFilterMenu
                hostFilterMenu
                ownershipFilterMenu
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .padding(.bottom, 10)
    }

    private var scopeFilterMenu: some View {
        let isActive = viewModel.filterScope != .all
        return Menu {
            ForEach(ThreadsFilterScope.allCases) { scope in
                Button {
                    viewModel.filterScope = scope
                    onQueryChanged()
                } label: {
                    if viewModel.filterScope == scope {
                        Label(scope.rawValue, systemImage: "checkmark")
                    } else {
                        Text(scope.rawValue)
                    }
                }
            }
        } label: {
            filterMenuLabel(
                title: viewModel.filterScope.rawValue,
                systemImage: nil,
                isActive: isActive,
                isDisabled: false
            )
        }
        .accessibilityLabel("Thread filter")
        .accessibilityValue(viewModel.filterScope.rawValue)
    }

    private var hostFilterMenu: some View {
        let isHostSelectionAvailable = machines.count > 1
        let isActive = viewModel.selectedMachineID != nil
        return Menu {
            Button {
                viewModel.selectedMachineID = nil
                onQueryChanged()
            } label: {
                if viewModel.selectedMachineID == nil {
                    Label("All hosts", systemImage: "checkmark")
                } else {
                    Text("All hosts")
                }
            }
            ForEach(machines) { machine in
                Button {
                    viewModel.selectedMachineID = machine.id
                    onQueryChanged()
                } label: {
                    if viewModel.selectedMachineID == machine.id {
                        Label(machine.name, systemImage: "checkmark")
                    } else {
                        Text(machine.name)
                    }
                }
            }
        } label: {
            filterMenuLabel(
                title: selectedMachineLabel,
                systemImage: "desktopcomputer",
                isActive: isActive,
                isDisabled: !isHostSelectionAvailable
            )
        }
        .disabled(!isHostSelectionAvailable)
        .accessibilityLabel("Host filter")
        .accessibilityValue(selectedMachineLabel)
        .accessibilityHint(isHostSelectionAvailable ? "Choose a host to filter threads" : "Pair another machine to filter by host")
    }

    private var ownershipFilterMenu: some View {
        let isActive = viewModel.ownedAgentsOnly
        let currentLabel = viewModel.ownedAgentsOnly ? "Owned only" : "All agents"
        return Menu {
            Button {
                viewModel.ownedAgentsOnly = false
                onQueryChanged()
            } label: {
                if !viewModel.ownedAgentsOnly {
                    Label("All agents", systemImage: "checkmark")
                } else {
                    Text("All agents")
                }
            }
            Button {
                viewModel.ownedAgentsOnly = true
                onQueryChanged()
            } label: {
                if viewModel.ownedAgentsOnly {
                    Label("Owned only", systemImage: "checkmark")
                } else {
                    Text("Owned only")
                }
            }
        } label: {
            filterMenuLabel(
                title: currentLabel,
                systemImage: nil,
                isActive: isActive,
                isDisabled: false
            )
        }
        .accessibilityLabel("Agent ownership filter")
        .accessibilityValue(currentLabel)
    }

    private func filterMenuLabel(
        title: String,
        systemImage: String?,
        isActive: Bool,
        isDisabled: Bool
    ) -> some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
            }
            Text(title)
                .font(GoatTokens.Typography.pill)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(isActive ? palette.primaryForeground.color : palette.foreground.color)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(isActive ? palette.primary.color : palette.groupedCard.color)
        .clipShape(Capsule())
        .opacity(isDisabled ? 0.45 : 1.0)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .contentShape(Rectangle())
    }

    private var selectedMachineLabel: String {
        guard let id = viewModel.selectedMachineID else { return "All hosts" }
        return machines.first(where: { $0.id == id })?.name ?? id
    }
}

public struct ThreadRowCard: View {
    @Environment(\.goatPalette) private var palette
    public let thread: ThreadSummary
    public let onOpen: () -> Void
    public let onTogglePin: () -> Void
    public let onToggleArchive: () -> Void

    public init(
        thread: ThreadSummary,
        onOpen: @escaping () -> Void,
        onTogglePin: @escaping () -> Void,
        onToggleArchive: @escaping () -> Void
    ) {
        self.thread = thread
        self.onOpen = onOpen
        self.onTogglePin = onTogglePin
        self.onToggleArchive = onToggleArchive
    }

    public var body: some View {
        let statusPresentation = ThreadRowStatusPresentation.presentation(for: thread.runState)
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let statusPresentation {
                        Circle()
                            .fill(statusColor(for: statusPresentation.tone))
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                    }
                    Text(thread.title)
                        .font(.system(size: 16, weight: thread.unreadCount > 0 ? .semibold : .medium))
                        .foregroundStyle(palette.foreground.color)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(thread.updatedRelativeLabel)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .goatTabularDigits()
                }

                Text(thread.previewText)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(thread.projectName)
                        .font(GoatTokens.Typography.badge)
                        .foregroundStyle(palette.foregroundMuted.color)
                    Text("·")
                        .foregroundStyle(palette.foregroundMuted.color)
                    Text(thread.machineName)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                    if let statusPresentation {
                        Text("·")
                            .foregroundStyle(palette.foregroundMuted.color)
                        Text(statusPresentation.label)
                            .font(GoatTokens.Typography.badge)
                            .foregroundStyle(statusColor(for: statusPresentation.tone))
                    }
                    if thread.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.iconMuted.color)
                            .accessibilityLabel("Pinned")
                    }
                    if thread.isArchived {
                        Text("Archived")
                            .font(GoatTokens.Typography.badge)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(palette.groupedCard.color)
                            .clipShape(Capsule())
                    }
                    Spacer()
                    if thread.unreadCount > 0 {
                        Text("\(thread.unreadCount)")
                            .font(GoatTokens.Typography.badge)
                            .foregroundStyle(palette.primaryForeground.color)
                            .goatTabularDigits()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(palette.primary.color)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(GoatTokens.Layout.cardPadding)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            .goatCardStyle(palette)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(rowAccessibilityLabel(status: statusPresentation))
        .accessibilityAction(named: thread.isPinned ? "Unpin thread" : "Pin thread", onTogglePin)
        .accessibilityAction(named: thread.isArchived ? "Unarchive thread" : "Archive thread", onToggleArchive)
        .contextMenu {
            Button(
                thread.isPinned ? "Unpin thread" : "Pin thread",
                systemImage: thread.isPinned ? "pin.slash" : "pin",
                action: onTogglePin
            )
            Button(
                thread.isArchived ? "Unarchive thread" : "Archive thread",
                systemImage: thread.isArchived ? "tray.and.arrow.up" : "archivebox",
                action: onToggleArchive
            )
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(action: onTogglePin) {
                Label(thread.isPinned ? "Unpin" : "Pin", systemImage: thread.isPinned ? "pin.slash" : "pin")
            }
            .tint(palette.primary.color)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(action: onToggleArchive) {
                Label(
                    thread.isArchived ? "Unarchive" : "Archive",
                    systemImage: thread.isArchived ? "tray.and.arrow.up" : "archivebox"
                )
            }
            .tint(palette.foregroundMuted.color)
        }
    }

    private func statusColor(for tone: ThreadRowStatusPresentation.Tone) -> Color {
        switch tone {
        case .neutral:
            return thread.runState == .failed ? palette.foregroundMuted.color : palette.foreground.color
        case .attention:
            return palette.attention.color
        }
    }

    private func rowAccessibilityLabel(status: ThreadRowStatusPresentation?) -> String {
        var parts = [thread.title, thread.projectName, thread.machineName]
        if let status {
            parts.append(status.label)
        }
        if thread.isPinned {
            parts.append("Pinned")
        }
        if thread.isArchived {
            parts.append("Archived")
        }
        if thread.unreadCount > 0 {
            parts.append("\(thread.unreadCount) unread")
        }
        parts.append(thread.updatedRelativeLabel)
        return parts.joined(separator: ", ")
    }
}

/// New thread compose sheet wired to the Threads header `square.and.pencil` action (`P0-4`).
public struct NewThreadComposeSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.goatPalette) private var palette
    public let availableBots: [BotRosterItem]
    @Bindable public var viewModel: ThreadsViewModel
    public let onSubmit: () -> Void

    public init(
        availableBots: [BotRosterItem],
        viewModel: ThreadsViewModel,
        onSubmit: @escaping () -> Void
    ) {
        self.availableBots = availableBots
        self.viewModel = viewModel
        self.onSubmit = onSubmit
    }

    private var selectedBot: BotRosterItem? {
        availableBots.first(where: { $0.id == viewModel.composeBotID }) ?? availableBots.first
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        GoatBotGlyphView(size: 26, inkColor: palette.icon.color, eyeColor: palette.screen.color)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selectedBot?.name ?? "New thread")
                                .font(GoatTokens.Typography.sectionTitle)
                                .foregroundStyle(palette.foreground.color)
                            if let selectedBot {
                                Text("\(selectedBot.machineName) · \(selectedBot.defaultModelLabel)")
                                    .font(GoatTokens.Typography.caption)
                                    .foregroundStyle(palette.foregroundMuted.color)
                            }
                        }
                        Spacer()
                        if availableBots.count > 1 {
                            Menu {
                                ForEach(availableBots) { bot in
                                    Button {
                                        viewModel.composeBotID = bot.id
                                    } label: {
                                        if bot.id == selectedBot?.id {
                                            Label(bot.name, systemImage: "checkmark")
                                        } else {
                                            Text("\(bot.name) (\(bot.machineName))")
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text("Bot")
                                        .font(GoatTokens.Typography.pill)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundStyle(palette.foreground.color)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(palette.groupedCard.color)
                                .clipShape(Capsule())
                                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            }
                            .accessibilityLabel("Choose bot")
                            .accessibilityValue(selectedBot?.name ?? "None")
                        }
                    }

                    TextField("What should we work on?", text: $viewModel.composePromptText, axis: .vertical)
                        .lineLimit(3...8)
                        .font(GoatTokens.Typography.body)
                        .foregroundStyle(palette.foreground.color)
                        .padding(12)
                        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                        .background(palette.groupedCard.color)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityLabel("New thread prompt")

                    if case .failed(let message) = viewModel.composeState {
                        Text(message)
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.danger.color)
                    }

                    GoatPrimaryButton(
                        viewModel.composeState == .launching ? "Starting..." : "Start thread",
                        systemImage: "arrow.up",
                        isFullWidth: true,
                        isDisabled: viewModel.composeState == .launching
                    ) {
                        onSubmit()
                    }
                }
                .padding(GoatTokens.Layout.screenHorizontalPadding)
            }
            .background(palette.screen.color.ignoresSafeArea())
            .navigationTitle("New Thread")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(palette.foreground.color)
                }
            }
        }
    }
}
