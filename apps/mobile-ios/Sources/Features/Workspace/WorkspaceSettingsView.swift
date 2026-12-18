import SwiftUI

/// Settings opened from the account menu (RN `AccountMenuPopover` → Settings).
/// Holds the device settings that used to sit in Library: Appearance, Notification privacy,
/// Storage & cache, and Diagnostics & build.
public struct WorkspaceSettingsView: View {
    private enum Page: String, Hashable, Identifiable {
        case appearance
        case privacy
        case storage
        case diagnostics

        var id: String { rawValue }

        var title: String {
            switch self {
            case .appearance: return "Appearance"
            case .privacy: return "Notification privacy"
            case .storage: return "Storage & cache"
            case .diagnostics: return "Diagnostics & build"
            }
        }

        var sfSymbol: String {
            switch self {
            case .appearance: return "circle.lefthalf.filled"
            case .privacy: return "bell.badge"
            case .storage: return "internaldrive"
            case .diagnostics: return "wrench.and.screwdriver"
            }
        }
    }

    @Environment(\.goatPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Bindable public var workspace: WorkspaceViewModel

    public init(workspace: WorkspaceViewModel) {
        self.workspace = workspace
    }

    private var settingsModel: LibraryViewModel { workspace.deviceSettings }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let error = settingsModel.actionErrorMessage {
                        Text(error)
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.danger.color)
                            .padding(.horizontal, 4)
                    }
                    deviceSection
                }
                .padding(GoatTokens.Layout.screenHorizontalPadding)
            }
            .background(palette.screen.color.ignoresSafeArea())
            .navigationTitle("Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationDestination(for: Page.self) { page in
                detailPage(page)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(palette.foreground.color)
                }
            }
        }
        .task {
            if case .idle = settingsModel.settingsState {
                await workspace.loadDeviceSettings()
            }
        }
    }

    @ViewBuilder
    private var deviceSection: some View {
        switch settingsModel.settingsState {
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
                        Task { await workspace.loadDeviceSettings() }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .loaded(let settings):
            RNInsetListSection(title: "Device") {
                pageLink(.appearance, value: settings.appearance.rawValue)
                insetDivider
                pageLink(.privacy, value: settings.notificationPrivacy.displayTitle)
                insetDivider
                pageLink(.storage, value: settings.storage.formattedTotalVolatile)
                insetDivider
                pageLink(.diagnostics, value: settings.diagnostics.penChannelLabel)
            }
        }
    }

    private func pageLink(_ page: Page, value: String) -> some View {
        NavigationLink(value: page) {
            HStack(spacing: 14) {
                Image(systemName: page.sfSymbol)
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(palette.icon.color)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(page.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(value)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 54, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(page.title), \(value)")
    }

    private var insetDivider: some View {
        Rectangle()
            .fill(RNWorkspaceSurfaces.borderSubtle(for: palette))
            .frame(height: 1)
            .padding(.leading, 50)
    }

    @ViewBuilder
    private func detailPage(_ page: Page) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let settings = settingsModel.settings {
                    switch page {
                    case .appearance:
                        AppearanceSettingsCard(selectedPreference: settings.appearance) { preference in
                            Task {
                                if let saved = await settingsModel.updateAppearance(preference, using: workspace.client) {
                                    workspace.applyAppearance(saved)
                                }
                            }
                        }
                    case .privacy:
                        NotificationPrivacySettingsCard(selectedMode: settings.notificationPrivacy) { mode in
                            Task { await settingsModel.updateNotificationPrivacy(mode, using: workspace.client) }
                        }
                    case .storage:
                        StorageAndCacheCard(
                            storage: settings.storage,
                            clearState: settingsModel.cacheClearState
                        ) {
                            Task { await settingsModel.clearVolatileCache(using: workspace.client) }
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
        .navigationTitle(page.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Keeps one `PullRequestsViewModel` for the life of the Pull requests sheet.
struct WorkspacePullRequestsSheet: View {
    @State private var viewModel: PullRequestsViewModel
    let onJumpToDiff: (PrDetailItem) -> Void

    init(client: any GoatCoreClientProtocol, onJumpToDiff: @escaping (PrDetailItem) -> Void) {
        _viewModel = State(initialValue: PullRequestsViewModel(client: client))
        self.onJumpToDiff = onJumpToDiff
    }

    var body: some View {
        PullRequestsView(viewModel: viewModel, onJumpToDiff: onJumpToDiff)
    }
}

/// Keeps one `DiffViewerViewModel` for the diff opened from a Pull request.
struct WorkspacePullRequestDiffSheet: View {
    @State private var viewModel: DiffViewerViewModel

    init(threadID: String, initialFilePath: String?, client: any GoatCoreClientProtocol) {
        _viewModel = State(
            initialValue: DiffViewerViewModel(
                threadID: threadID,
                initialScope: .branchBase,
                initialFilePath: initialFilePath,
                client: client
            )
        )
    }

    var body: some View {
        DiffViewerView(viewModel: viewModel)
    }
}
