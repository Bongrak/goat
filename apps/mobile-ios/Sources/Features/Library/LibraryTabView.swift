import SwiftUI

/// Exact 1:1 RN inset-grouped `ListSection` Library tab rebuild:
/// - `WorkspaceTabHeader` (`AccountAvatar` | `"Library"` | `magnifyingglass`/`xmark` search toggle, NO bottom divider)
/// - Zero separate floating white pill cards per row!
/// - Three crisp RN inset-grouped `ListSection` containers (`cornerRadius: 24`, `groupedCard`, `1px` outer border,
///   flat rows inside with `20pt` leading monochrome icons, `16pt` medium title, trailing count + chevron, thin inset dividers):
///   `"Workspace library"`, `"Developer surfaces"`, `"Connected machines"` + compact `"Device & preferences"` group.
public struct LibraryTabView: View {
    private enum DeviceSettingsSheet: String, Identifiable {
        case appearance
        case privacy
        case storage
        case diagnostics

        var id: String { rawValue }
    }

    private struct DeveloperSurfaceRow: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let sfSymbol: String
        let destination: LibrarySectionDestination
    }

    @Environment(\.goatPalette) private var palette
    @Bindable public var workspace: WorkspaceViewModel
    @State private var viewModel = LibraryViewModel()
    @State private var activeDevSheet: ThreadDevSurfaceSheet?
    @State private var pendingSheetAfterDismiss: ThreadDevSurfaceSheet?
    @State private var activeSettingsSheet: DeviceSettingsSheet?
    public let onOpenSection: ((LibrarySectionSummary) -> Void)?

    public init(
        workspace: WorkspaceViewModel,
        onOpenSection: ((LibrarySectionSummary) -> Void)? = nil
    ) {
        self.workspace = workspace
        self.onOpenSection = onOpenSection
    }

    private var developerSurfaces: [DeveloperSurfaceRow] {
        let all = [
            DeveloperSurfaceRow(
                id: "files",
                title: "Files",
                subtitle: "Browse project tree and read files",
                sfSymbol: "folder",
                destination: .files
            ),
            DeveloperSurfaceRow(
                id: "diff",
                title: "Diff",
                subtitle: "Working tree and branch changes",
                sfSymbol: "doc.text.magnifyingglass",
                destination: .diff
            ),
            DeveloperSurfaceRow(
                id: "terminal",
                title: "Terminal",
                subtitle: "Live remote shell sessions",
                sfSymbol: "terminal",
                destination: .terminal
            ),
        ]
        let trimmed = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        return all.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.subtitle.localizedCaseInsensitiveContains(trimmed)
        }
    }

    public var body: some View {
        let filteredSections = viewModel.filteredSections(from: workspace.snapshot?.librarySections ?? [])
        let filteredMachines = viewModel.filteredMachines(from: workspace.snapshot?.machines ?? [])
        let surfaces = developerSurfaces

        VStack(spacing: 0) {
            WorkspaceTabHeader(
                accountInitials: workspace.accountInitials,
                trailingSymbol: viewModel.isSearchPresented ? "xmark" : "magnifyingglass",
                trailingAccessibilityLabel: viewModel.isSearchPresented ? "Close library search" : "Search library",
                onAccountTap: { workspace.isMachinePickerPresented = true },
                onTrailingTap: {
                    withAnimation(.snappy(duration: 0.2)) {
                        viewModel.toggleSearch()
                    }
                }
            ) {
                Text("Library")
                    .font(GoatTokens.Typography.headerTitle)
                    .foregroundStyle(palette.foreground.color)
            } bottomContent: {
                if viewModel.isSearchPresented {
                    WorkspaceSearchField("Filter library, tools, or machines", text: $viewModel.searchQuery)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let error = viewModel.actionErrorMessage {
                        Text(error)
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.danger.color)
                            .padding(.horizontal, 4)
                    }

                    if let diffNotice = viewModel.pullRequestDiffNotice {
                        pullRequestDiffNoticeView(diffNotice)
                    }

                    // Group 1: Workspace library (RN inset-grouped ListSection, cornerRadius: 24)
                    if !filteredSections.isEmpty {
                        RNInsetListSection(title: "Workspace library") {
                            ForEach(Array(filteredSections.enumerated()), id: \.element.id) { index, section in
                                libraryRow(section)
                                if index < filteredSections.count - 1 {
                                    insetDivider(leadingInset: 50)
                                }
                            }
                        }
                    }

                    // Group 2: Developer surfaces (RN inset-grouped ListSection, cornerRadius: 24)
                    if !surfaces.isEmpty {
                        RNInsetListSection(title: "Developer surfaces") {
                            ForEach(Array(surfaces.enumerated()), id: \.element.id) { index, surface in
                                Button {
                                    openLibraryDestination(surface.destination)
                                } label: {
                                    insetRowContent(
                                        sfSymbol: surface.sfSymbol,
                                        title: surface.title,
                                        subtitle: surface.subtitle,
                                        trailingText: nil,
                                        showsDisclosure: true
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(surface.title)
                                .accessibilityHint(surface.subtitle)

                                if index < surfaces.count - 1 {
                                    insetDivider(leadingInset: 50)
                                }
                            }
                        }
                    }

                    // Group 3: Connected machines (RN inset-grouped ListSection, cornerRadius: 24)
                    RNInsetListSection(
                        title: "Connected machines",
                        trailing: {
                            Button("Pair") {
                                workspace.presentPairing()
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.foreground.color)
                            .buttonStyle(.plain)
                            .accessibilityLabel("Pair new machine")
                        }
                    ) {
                        if filteredMachines.isEmpty {
                            Button {
                                workspace.presentPairing()
                            } label: {
                                insetRowContent(
                                    sfSymbol: "qrcode.viewfinder",
                                    title: "Pair a machine",
                                    subtitle: "Connect a computer to browse workspaces",
                                    trailingText: nil,
                                    showsDisclosure: true
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            ForEach(Array(filteredMachines.enumerated()), id: \.element.id) { index, machine in
                                Button {
                                    workspace.isMachinePickerPresented = true
                                } label: {
                                    machineInsetRow(machine)
                                }
                                .buttonStyle(.plain)
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("\(machine.name), \(machine.status.rawValue), \(machine.routeKind.rawValue)")

                                if index < filteredMachines.count - 1 {
                                    insetDivider(leadingInset: 38)
                                }
                            }
                        }
                    }

                    // Group 4: Compact Device & preferences inset group
                    if viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        deviceSettingsInsetSection
                    }
                }
                .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await workspace.refresh()
                await viewModel.load(using: workspace.client, identity: workspace.identity)
            }
        }
        .background(palette.screen.color)
        .sheet(item: $activeSettingsSheet) { sheet in
            settingsDetailSheet(for: sheet)
                .environment(\.goatPalette, palette)
        }
        .sheet(
            item: $activeDevSheet,
            onDismiss: {
                if let next = pendingSheetAfterDismiss {
                    pendingSheetAfterDismiss = nil
                    activeDevSheet = next
                }
            }
        ) { sheet in
            Group {
                switch sheet {
                case .diff(let vm):
                    DiffViewerView(viewModel: vm)
                case .files(let vm):
                    FilesBrowserView(viewModel: vm)
                case .terminal(let vm):
                    TerminalView(viewModel: vm)
                case .pullRequests(let vm):
                    PullRequestsView(
                        viewModel: vm,
                        onJumpToDiff: { prDetail in
                            switch LibraryViewModel.resolveDiffTarget(for: prDetail, in: workspace.snapshot) {
                            case .linkedThread(let threadID, let initialFilePath):
                                viewModel.dismissPullRequestDiffNotice()
                                pendingSheetAfterDismiss = .diff(
                                    DiffViewerViewModel(
                                        threadID: threadID,
                                        initialScope: .branchBase,
                                        initialFilePath: initialFilePath,
                                        client: workspace.client
                                    )
                                )
                            case .unavailable(let message, let externalURL):
                                viewModel.reportPullRequestDiffUnavailable(
                                    message: message,
                                    externalURL: externalURL
                                )
                            }
                        }
                    )
                }
            }
            .environment(\.goatPalette, palette)
        }
        .task {
            if case .idle = viewModel.settingsState {
                await viewModel.load(using: workspace.client, identity: workspace.identity)
                if let savedAppearance = viewModel.settings?.appearance {
                    workspace.applyAppearance(savedAppearance)
                }
            }
        }
    }

    @ViewBuilder
    private var deviceSettingsInsetSection: some View {
        switch viewModel.settingsState {
        case .idle, .loading:
            RNInsetListSection(title: "Device") {
                HStack(spacing: 10) {
                    ProgressView().tint(palette.primary.color)
                    Text("Loading device settings…")
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        case .failed(let message):
            RNInsetListSection(title: "Device") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Device settings offline")
                        .font(GoatTokens.Typography.rowTitle)
                        .foregroundStyle(palette.foreground.color)
                    Text(message)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                    GoatPrimaryButton("Retry") {
                        Task { await viewModel.load(using: workspace.client, identity: workspace.identity) }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .loaded(let settings):
            RNInsetListSection(title: "Device") {
                Button {
                    activeSettingsSheet = .appearance
                } label: {
                    insetRowContent(
                        sfSymbol: "circle.lefthalf.filled",
                        title: "Appearance",
                        subtitle: nil,
                        trailingText: settings.appearance.rawValue,
                        showsDisclosure: true
                    )
                }
                .buttonStyle(.plain)

                insetDivider(leadingInset: 50)

                Button {
                    activeSettingsSheet = .privacy
                } label: {
                    insetRowContent(
                        sfSymbol: "bell.badge",
                        title: "Notification privacy",
                        subtitle: nil,
                        trailingText: settings.notificationPrivacy.displayTitle,
                        showsDisclosure: true
                    )
                }
                .buttonStyle(.plain)

                insetDivider(leadingInset: 50)

                Button {
                    activeSettingsSheet = .storage
                } label: {
                    insetRowContent(
                        sfSymbol: "internaldrive",
                        title: "Storage & cache",
                        subtitle: nil,
                        trailingText: settings.storage.formattedTotalVolatile,
                        showsDisclosure: true
                    )
                }
                .buttonStyle(.plain)

                insetDivider(leadingInset: 50)

                Button {
                    activeSettingsSheet = .diagnostics
                } label: {
                    insetRowContent(
                        sfSymbol: "wrench.and.screwdriver",
                        title: "Diagnostics & build",
                        subtitle: nil,
                        trailingText: settings.diagnostics.penChannelLabel,
                        showsDisclosure: true
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func settingsDetailSheet(for sheet: DeviceSettingsSheet) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let settings = viewModel.settings {
                        switch sheet {
                        case .appearance:
                            AppearanceSettingsCard(selectedPreference: settings.appearance) { pref in
                                Task {
                                    if let saved = await viewModel.updateAppearance(pref, using: workspace.client) {
                                        workspace.applyAppearance(saved)
                                    }
                                }
                            }
                        case .privacy:
                            NotificationPrivacySettingsCard(selectedMode: settings.notificationPrivacy) { mode in
                                Task { await viewModel.updateNotificationPrivacy(mode, using: workspace.client) }
                            }
                        case .storage:
                            StorageAndCacheCard(
                                storage: settings.storage,
                                clearState: viewModel.cacheClearState
                            ) {
                                Task { await viewModel.clearVolatileCache(using: workspace.client) }
                            }
                        case .diagnostics:
                            DiagnosticsAndBuildCard(
                                diagnostics: settings.diagnostics,
                                cutoverState: workspace.cutoverState
                            ) {
                                Task { await workspace.retryCutoverMigration() }
                            }
                        }
                    }
                }
                .padding(GoatTokens.Layout.screenHorizontalPadding)
            }
            .background(palette.screen.color.ignoresSafeArea())
            .navigationTitle(sheetTitle(for: sheet))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { activeSettingsSheet = nil }
                        .foregroundStyle(palette.foreground.color)
                }
            }
        }
    }

    private func sheetTitle(for sheet: DeviceSettingsSheet) -> String {
        switch sheet {
        case .appearance: return "Appearance"
        case .privacy: return "Notification Privacy"
        case .storage: return "Storage & Cache"
        case .diagnostics: return "Diagnostics & Build"
        }
    }

    private func pullRequestDiffNoticeView(_ diffNotice: (message: String, externalURL: URL?)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
                Text(diffNotice.message)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foreground.color)
                Spacer(minLength: 4)
                GoatCardIconButton(
                    systemImage: "xmark",
                    accessibilityLabel: "Dismiss pull request diff notice"
                ) {
                    viewModel.dismissPullRequestDiffNotice()
                }
            }
            if let externalURL = diffNotice.externalURL {
                Link(destination: externalURL) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 14, weight: .medium))
                        Text("Open PR in browser")
                            .font(GoatTokens.Typography.pill)
                    }
                    .foregroundStyle(palette.foreground.color)
                    .padding(.horizontal, 14)
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                    .background(palette.groupedCard.color)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .rnInboxCardStyle(palette, radius: 20)
    }

    @ViewBuilder
    private func libraryRow(_ section: LibrarySectionSummary) -> some View {
        let destination = LibrarySectionDestination.resolve(sectionID: section.id)
        if let destination {
            Button {
                openLibraryDestination(destination)
            } label: {
                insetRowContent(
                    sfSymbol: section.sfSymbol,
                    title: section.title,
                    subtitle: section.subtitle,
                    trailingText: "\(section.itemCount)",
                    showsDisclosure: true
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(section.title), \(section.itemCount) items")
            .accessibilityHint(section.subtitle)
        } else if let onOpenSection {
            Button {
                onOpenSection(section)
            } label: {
                insetRowContent(
                    sfSymbol: section.sfSymbol,
                    title: section.title,
                    subtitle: section.subtitle,
                    trailingText: "\(section.itemCount)",
                    showsDisclosure: true
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(section.title), \(section.itemCount) items")
            .accessibilityHint(section.subtitle)
        } else {
            insetRowContent(
                sfSymbol: section.sfSymbol,
                title: section.title,
                subtitle: section.subtitle,
                trailingText: "\(section.itemCount)",
                showsDisclosure: false
            )
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(section.title), \(section.subtitle), \(section.itemCount) items")
        }
    }

    /// Exact RN flat row inside an inset-grouped `ListSection` (`20pt` leading monochrome icon, `16pt` medium title, trailing count + chevron).
    private func insetRowContent(
        sfSymbol: String,
        title: String,
        subtitle: String?,
        trailingText: String?,
        showsDisclosure: Bool
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: sfSymbol)
                .font(.system(size: 19, weight: .regular))
                .foregroundStyle(showsDisclosure ? palette.icon.color : palette.iconMuted.color)
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(showsDisclosure ? palette.foreground.color : palette.foregroundMuted.color)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if let trailingText {
                Text(trailingText)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
                    .lineLimit(1)
            }

            if showsDisclosure {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func machineInsetRow(_ machine: MachineSummary) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(machineStatusColor(machine.status))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(machine.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    GoatCardRouteBadge(routeKind: machine.routeKind, latencyMillis: machine.latencyMillis)
                    let hostText = machine.hostAddress.isEmpty ? machine.transportLabel : machine.hostAddress
                    Text(hostText)
                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.iconMuted.color)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 58, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func insetDivider(leadingInset: CGFloat) -> some View {
        Rectangle()
            .fill(RNWorkspaceSurfaces.borderSubtle(for: palette))
            .frame(height: 1)
            .padding(.leading, leadingInset)
    }

    private func machineStatusColor(_ status: MachineConnectionStatus) -> Color {
        switch status {
        case .online:
            return palette.statusOnline.color
        case .connecting, .degraded:
            return palette.attention.color
        case .offline, .authExpired:
            return palette.danger.color
        }
    }

    private func openLibraryDestination(_ destination: LibrarySectionDestination) {
        switch destination {
        case .pullRequests:
            activeDevSheet = .pullRequests(PullRequestsViewModel(client: workspace.client))
        case .archivedThreads:
            workspace.openArchivedThreads()
        case .files:
            activeDevSheet = .files(FilesBrowserViewModel(threadID: workspace.selectedThreadID, client: workspace.client))
        case .diff:
            activeDevSheet = .diff(DiffViewerViewModel(threadID: workspace.selectedThreadID, initialScope: .workingTree, client: workspace.client))
        case .terminal:
            activeDevSheet = .terminal(TerminalViewModel(threadID: workspace.selectedThreadID, client: workspace.client))
        }
    }
}
