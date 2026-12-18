import SwiftUI

/// Exact 1:1 RN `InboxTabScreen` rebuild:
/// - `WorkspaceTabHeader` (`AccountAvatar` | `"Inbox"` + `bg-primary` count capsule | `clock` "Decision history", NO bottom divider)
/// - Single compact capsule filter strip with trailing edge fade (unconditionally rendered for `PHIL-04` invariant silhouette)
/// - `20pt` rounded `PendingApprovalCard` / `DecisionDurableCard` (`cardAlt`), `16pt` plain custom answer `TextField`, borderless tonal option tiles, crisp pill CTAs.
public struct InboxTabView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var workspace: WorkspaceViewModel
    @State private var viewModel = InboxViewModel()
    @State private var isHistorySheetPresented = false

    public init(workspace: WorkspaceViewModel) {
        self.workspace = workspace
    }

    public var body: some View {
        VStack(spacing: 0) {
            WorkspaceTabHeader(
                accountInitials: workspace.accountInitials,
                trailingSymbol: "clock",
                trailingAccessibilityLabel: "Decision history",
                onAccountTap: { workspace.isMachinePickerPresented = true },
                onTrailingTap: { isHistorySheetPresented = true }
            ) {
                HStack(spacing: 8) {
                    Text("Inbox")
                        .font(GoatTokens.Typography.headerTitle)
                        .foregroundStyle(palette.foreground.color)
                    if workspace.needsYouCount > 0 {
                        Text("\(workspace.needsYouCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.primaryForeground.color)
                            .goatTabularDigits()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .frame(minWidth: 22)
                            .background(palette.primary.color)
                            .clipShape(Capsule())
                            .accessibilityLabel("\(workspace.needsYouCount) pending")
                    }
                }
            }

            bucketFilterBar(items: workspace.snapshot?.inboxItems ?? [])

            if let error = viewModel.actionErrorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(palette.danger.color)
                        .accessibilityHidden(true)
                    Text(error)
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
        .sheet(isPresented: $isHistorySheetPresented) {
            InboxDecisionHistorySheet(
                items: workspace.snapshot?.inboxItems ?? [],
                unreadCount: viewModel.unreadCount(in: workspace.snapshot?.inboxItems ?? []),
                onMarkAllRead: {
                    Task {
                        if await viewModel.markAllRead(using: workspace.client) {
                            await workspace.refresh()
                        }
                    }
                },
                onOpenThread: { threadID in
                    isHistorySheetPresented = false
                    workspace.openThread(id: threadID)
                }
            )
            .environment(\.goatPalette, palette)
        }
    }

    /// Exact RN single compact capsule filter strip with subtle trailing fade.
    private func bucketFilterBar(items: [InboxDecisionItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                inboxFilterPill(
                    title: "All",
                    count: items.count,
                    isSelected: viewModel.filterSelection == .allBuckets
                ) {
                    viewModel.filterSelection = .allBuckets
                }
                ForEach(InboxPriorityBucket.allCases) { bucket in
                    inboxFilterPill(
                        title: bucket.rawValue,
                        count: viewModel.count(for: bucket, in: items),
                        isSelected: viewModel.filterSelection == .bucket(bucket)
                    ) {
                        viewModel.filterSelection = .bucket(bucket)
                    }
                }
            }
            .padding(.leading, GoatTokens.Layout.screenHorizontalPadding)
            .padding(.trailing, 28)
            .padding(.top, 2)
            .padding(.bottom, 8)
        }
        .mask(
            HStack(spacing: 0) {
                Color.black
                LinearGradient(
                    colors: [.black, .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 24)
            }
        )
    }

    private func inboxFilterPill(
        title: String,
        count: Int,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text("\(count)")
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? palette.primaryForeground.color : palette.foregroundMuted.color)
                    .goatTabularDigits()
            }
            .foregroundStyle(isSelected ? palette.primaryForeground.color : palette.foreground.color)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(isSelected ? palette.primary.color : palette.groupedCard.color)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected ? Color.clear : palette.border.color,
                        lineWidth: GoatTokens.Layout.borderWidth
                    )
            )
            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var content: some View {
        switch workspace.loadState {
        case .idle, .loading:
            GoatLoadingSkeletonView(label: "Checking priority inbox", rowCount: 3)
        case .failed(let message):
            GoatErrorStateView(
                symbolName: "tray.fill",
                title: "Inbox unavailable",
                message: message,
                onRetry: { Task { await workspace.refresh() } }
            )
        case .loaded(let snapshot):
            let sections = viewModel.sections(from: snapshot.inboxItems)
            if sections.isEmpty {
                GoatEmptyStateView(
                    symbolName: "tray",
                    title: "Nothing needs you",
                    subtitle: "Approvals, questions, and sign-in codes from every machine land here."
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                InboxBucketSectionHeader(bucket: section.bucket, count: section.items.count)
                                ForEach(section.items) { item in
                                    InboxDecisionCard(
                                        item: item,
                                        isBusy: viewModel.inFlightItemIDs.contains(item.id),
                                        answerDraft: Binding(
                                            get: { viewModel.draftAnswer(for: item.id) },
                                            set: { viewModel.setDraftAnswer($0, for: item.id) }
                                        ),
                                        onApprove: {
                                            Task {
                                                if await viewModel.resolve(
                                                    item: item,
                                                    action: .approve,
                                                    using: workspace.client,
                                                    authorizer: workspace.biometricAuthorizer
                                                ) {
                                                    await workspace.refresh()
                                                }
                                            }
                                        },
                                        onDeny: {
                                            Task {
                                                if await viewModel.resolve(
                                                    item: item,
                                                    action: .deny,
                                                    using: workspace.client,
                                                    authorizer: workspace.biometricAuthorizer
                                                ) {
                                                    await workspace.refresh()
                                                }
                                            }
                                        },
                                        onAnswer: { answer in
                                            Task {
                                                if await viewModel.submitAnswer(itemID: item.id, answer: answer, using: workspace.client) {
                                                    await workspace.refresh()
                                                }
                                            }
                                        },
                                        onSnooze: {
                                            Task {
                                                if await viewModel.snooze(itemID: item.id, using: workspace.client) {
                                                    await workspace.refresh()
                                                }
                                            }
                                        },
                                        onUnsnooze: {
                                            Task {
                                                if await viewModel.unsnooze(itemID: item.id, using: workspace.client) {
                                                    await workspace.refresh()
                                                }
                                            }
                                        },
                                        onMarkRead: {
                                            Task {
                                                if await viewModel.markRead(itemID: item.id, using: workspace.client) {
                                                    await workspace.refresh()
                                                }
                                            }
                                        },
                                        onOpenThread: {
                                            workspace.openThread(id: item.threadID)
                                        }
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await workspace.refresh()
                }
            }
        }
    }
}
