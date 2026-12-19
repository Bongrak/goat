import SwiftUI

/// Native SwiftUI sheet for launching a terminal on any paired or linked machine
/// (`apps/mobile/src/features/terminal/NewTerminalSheet.tsx`).
public struct NewTerminalSheetView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: NewTerminalSheetViewModel
    @State private var detent: PresentationDetent = .large

    private let onClose: (@MainActor () -> Void)?

    public init(
        workspace: WorkspaceViewModel,
        onClose: (@MainActor () -> Void)? = nil
    ) {
        let draftAllowed = workspace.navigator.registry.canDraw(.thread(.draft(GoatThreadDraft())))
        let closeCallback = onClose
        let vm = NewTerminalSheetViewModel(
            client: workspace.client,
            canOpenNewThreadDraft: draftAllowed,
            onClose: {
                closeCallback?()
            },
            onOpenTerminal: { [weak workspace] ref, target in
                if let workspace, workspace.navigator.canOpen(.threadTerminal) {
                    workspace.navigator.navigate(.threadTerminal(ref, terminal: target))
                }
            },
            onOpenNewThreadDraft: { [weak workspace] draft in
                workspace?.navigator.selectDetail(.thread(.draft(draft)))
            }
        )
        self._viewModel = State(initialValue: vm)
        self.onClose = onClose
    }

    public init(
        viewModel: NewTerminalSheetViewModel,
        onClose: (@MainActor () -> Void)? = nil
    ) {
        self._viewModel = State(initialValue: viewModel)
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.sheet.color.ignoresSafeArea())
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text("New terminal")
                            .font(.headline)
                            .foregroundStyle(palette.foreground.color)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: closeFromToolbar) {
                            Image(systemName: "xmark")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(palette.icon.color)
                        }
                        .accessibilityLabel("Close")
                    }
                }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .task {
            if viewModel.loadState == .idle {
                await viewModel.load()
            }
        }
        .onChange(of: viewModel.didRequestClose) { _, shouldClose in
            if shouldClose {
                dismiss()
            }
        }
        .onAppear {
            viewModel.markPresented()
        }
        .onDisappear {
            viewModel.markDismissed()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Loading machines…")

        case .unattached:
            NewTerminalUnattachedView()

        case .failed(let message):
            GoatErrorStateView(
                title: "Couldn't load machines",
                message: message,
                onRetry: {
                    Task {
                        await viewModel.load()
                    }
                }
            )

        case .loaded:
            loadedContent
        }
    }

    private var loadedContent: some View {
        @Bindable var bindable = viewModel
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if viewModel.showsMachineNotice, let notice = viewModel.noticeMessage {
                        NewTerminalMachineNoticeView(
                            message: notice,
                            primaryEnvironmentId: viewModel.primaryEnvironmentId,
                            options: viewModel.noticeMachineOptions,
                            canRetry: viewModel.canRetryExecutionSettings,
                            isChoosing: $bindable.isChoosingNoticeMachine,
                            onPick: { id in
                                viewModel.pickMachineFromNotice(id: id)
                            },
                            onRetry: {
                                Task {
                                    await viewModel.retryExecutionSettings()
                                }
                            }
                        )
                    }

                    if viewModel.showsNewThreadAction, let actionTitle = viewModel.newThreadActionTitle {
                        NewTerminalMachineActionButton(title: actionTitle) {
                            viewModel.openNewThreadOnSelectedMachine()
                        }
                    }

                    if viewModel.isSearchVisible {
                        GoatSearchField("Search machines", text: $bindable.query)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                    }

                    if !viewModel.recentMachines.isEmpty {
                        sectionLabel("Recent")
                        ForEach(viewModel.recentMachines) { row in
                            NewTerminalMachineRow(row: row) {
                                viewModel.pickMachine(id: row.id, label: row.label)
                            }
                        }
                    }

                    if viewModel.hasMachines {
                        sectionLabel(viewModel.othersSectionTitle)
                    }

                    ForEach(viewModel.otherMachines) { row in
                        NewTerminalMachineRow(row: row) {
                            viewModel.pickMachine(id: row.id, label: row.label)
                        }
                    }

                    if viewModel.hasNoSearchMatches {
                        Text(viewModel.noSearchMatchesMessage)
                            .font(.subheadline)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .padding(.vertical, 8)
                    }

                    if viewModel.isSelectedMachineOnline, let machineLabel = viewModel.selectedMachineLabel {
                        sectionLabel("Folder on \(machineLabel)")

                        NewTerminalFolderChipsLayout(spacing: 8) {
                            ForEach(viewModel.folderChips) { chip in
                                NewTerminalFolderChip(
                                    label: chip.label,
                                    isSelected: viewModel.isFolderChipSelected(chip)
                                ) {
                                    viewModel.selectFolder(chip.path)
                                }
                            }
                        }

                        NewTerminalCustomFolderField(text: $bindable.customFolder)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)

            NewTerminalFooterBar(
                message: viewModel.footerMessage,
                summary: viewModel.footerSummary,
                openButtonTitle: viewModel.openButtonTitle,
                isCreating: viewModel.isCreating,
                isDisabled: viewModel.isOpenButtonDisabled,
                onOpen: {
                    Task {
                        await viewModel.openTerminal()
                    }
                }
            )
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.footnote)
            .foregroundStyle(palette.foregroundMuted.color)
            .padding(.top, 8)
    }

    private func closeFromToolbar() {
        viewModel.markDismissed()
        onClose?()
        dismiss()
    }
}
