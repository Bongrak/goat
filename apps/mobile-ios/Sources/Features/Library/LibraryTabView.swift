import SwiftUI

public struct LibraryTabView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var workspace: WorkspaceViewModel
    @State private var viewModel = LibraryViewModel()
    @State private var activeDevSheet: ThreadDevSurfaceSheet?
    @State private var pendingSheetAfterDismiss: ThreadDevSurfaceSheet?
    public let onOpenSection: ((LibrarySectionSummary) -> Void)?

    public init(
        workspace: WorkspaceViewModel,
        onOpenSection: ((LibrarySectionSummary) -> Void)? = nil
    ) {
        self.workspace = workspace
        self.onOpenSection = onOpenSection
    }

    public var body: some View {
        VStack(spacing: 0) {
            WorkspaceTabHeader(
                accountInitials: workspace.accountInitials,
                trailingSymbol: "plus",
                trailingAccessibilityLabel: "Pair new machine",
                onAccountTap: { workspace.isMachinePickerPresented = true },
                onTrailingTap: { workspace.presentPairing() }
            ) {
                Text("Library")
                    .font(GoatTokens.Typography.headerTitle)
                    .foregroundStyle(palette.foreground.color)
            }

            Divider().overlay(palette.border.color)

            ScrollView {
                VStack(alignment: .leading, spacing: GoatTokens.Layout.sectionSpacing) {
                    if let error = viewModel.actionErrorMessage {
                        Text(error)
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.danger.color)
                    }

                    if let diffNotice = viewModel.pullRequestDiffNotice {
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
                        .goatCardStyle(palette)
                    }

                    ConnectedMachinesSettingsCard(
                        machines: workspace.snapshot?.machines ?? [],
                        activeMachineID: workspace.snapshot?.activeMachine?.id,
                        onManageHosts: { workspace.isMachinePickerPresented = true },
                        onPairNew: { workspace.presentPairing() }
                    )

                    if let sections = workspace.snapshot?.librarySections, !sections.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Workspace library")
                                .font(GoatTokens.Typography.sectionTitle)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .padding(.horizontal, 4)

                            ForEach(sections) { section in
                                libraryRow(section)
                            }
                        }
                    }

                    settingsContent
                }
                .padding(GoatTokens.Layout.screenHorizontalPadding)
            }
            .refreshable {
                await workspace.refresh()
                await viewModel.load(using: workspace.client, identity: workspace.identity)
            }
        }
        .background(palette.screen.color)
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
    private var settingsContent: some View {
        switch viewModel.settingsState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Loading device settings", rowCount: 2)
        case .failed(let message):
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
            .padding(GoatTokens.Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .goatCardStyle(palette)
        case .loaded(let settings):
            NotificationPrivacySettingsCard(selectedMode: settings.notificationPrivacy) { mode in
                Task { await viewModel.updateNotificationPrivacy(mode, using: workspace.client) }
            }

            AppearanceSettingsCard(selectedPreference: settings.appearance) { pref in
                Task {
                    if let saved = await viewModel.updateAppearance(pref, using: workspace.client) {
                        workspace.applyAppearance(saved)
                    }
                }
            }

            StorageAndCacheCard(
                storage: settings.storage,
                clearState: viewModel.cacheClearState
            ) {
                Task { await viewModel.clearVolatileCache(using: workspace.client) }
            }

            DiagnosticsAndBuildCard(
                diagnostics: settings.diagnostics,
                cutoverState: workspace.cutoverState
            ) {
                Task { await workspace.retryCutoverMigration() }
            }
        }
    }

    @ViewBuilder
    private func libraryRow(_ section: LibrarySectionSummary) -> some View {
        let destination = LibrarySectionDestination.resolve(sectionID: section.id)
        if let destination {
            Button {
                openLibraryDestination(destination)
            } label: {
                libraryRowContent(section, showsDisclosure: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(section.title), \(section.itemCount) items")
            .accessibilityHint(section.subtitle)
        } else if let onOpenSection {
            Button {
                onOpenSection(section)
            } label: {
                libraryRowContent(section, showsDisclosure: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(section.title), \(section.itemCount) items")
            .accessibilityHint(section.subtitle)
        } else {
            libraryRowContent(section, showsDisclosure: false)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(section.title), \(section.subtitle), \(section.itemCount) items")
        }
    }

    private func libraryRowContent(_ section: LibrarySectionSummary, showsDisclosure: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: section.sfSymbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(showsDisclosure ? palette.icon.color : palette.iconMuted.color)
                .frame(width: 36, height: 36)
                .background(palette.groupedCard.color)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(GoatTokens.Typography.rowTitle)
                    .foregroundStyle(showsDisclosure ? palette.foreground.color : palette.foregroundMuted.color)
                Text(section.subtitle)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
            }

            Spacer(minLength: 8)

            Text("\(section.itemCount)")
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
                .goatTabularDigits()

            if showsDisclosure {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .goatCardStyle(palette)
        .contentShape(Rectangle())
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
