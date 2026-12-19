import SwiftUI

/// Root SwiftUI container connecting `GoatAppIdentity`, `ProtectedDataGate`, shared `BootstrapCutoverGate`,
/// `GoatCoreClientProtocol`, and `WorkspaceShellView`.
public struct GoatAppRootView: View {
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var workspaceViewModel: WorkspaceViewModel
    @State private var pendingWorkspaceRefreshTask: Task<Void, Never>?
    @State private var pendingThreadRefreshTask: Task<Void, Never>?

    public init(
        client: any GoatCoreClientProtocol = UnconfiguredGoatCoreClient(),
        identity: GoatAppIdentity = .current(),
        protectedDataGate: ProtectedDataGate? = nil,
        cutoverGate: BootstrapCutoverGate? = nil,
        migrator: LegacyExpoSecureStoreMigrator? = nil
    ) {
        let resolvedGate = cutoverGate ?? migrator.map { BootstrapCutoverGate(migrator: $0) }
        let workspace = WorkspaceViewModel(
            client: client,
            identity: identity,
            protectedDataGate: protectedDataGate,
            cutoverGate: resolvedGate
        )
        GoatAppDestinations.register(into: workspace.navigator.registry, workspace: workspace)
        _workspaceViewModel = State(initialValue: workspace)
    }

    public var body: some View {
        // Settings > Appearance (device preferences): color scheme and the theme per appearance.
        let appearance = SettingsPreferences.app.document.appearance
        let resolvedScheme = appearance.colorScheme ?? systemColorScheme
        let palette = GoatColorPalette.resolved(theme: appearance.theme(for: resolvedScheme), for: resolvedScheme)
        WorkspaceShellView(viewModel: workspaceViewModel)
            .environment(\.goatPalette, palette)
            .preferredColorScheme(appearance.colorScheme)
            .settingsTextSize(appearance.dynamicTypeSize)
            .tint(palette.focus.color)
            // RN app links (`App.tsx:231-257`): goat2://inbox, goat2://threads/<machine>/<thread>, settings/...,
            // plus Pen pairing links (`goat2://pair?pen=...`, `goat2-native-dev://pair?pen=...`).
            .onOpenURL { url in
                guard !workspaceViewModel.navigator.open(url: url) else { return }
                let scheme = url.scheme?.lowercased() ?? ""
                guard PairingLinkParser.acceptedPairLinkSchemes.contains(scheme),
                      PairingLinkParser.tryParse(url.absoluteString) != nil else {
                    return
                }
                let normalizedLink = Self.normalizeNativePairLink(url.absoluteString, scheme: scheme)
                workspaceViewModel.dismissPairing()
                workspaceViewModel.presentPairing(route: AddEnvironmentRoute(penDeepLink: normalizedLink))
            }
            .onReceive(NotificationCenter.default.publisher(for: .goatLiveWorkspaceDidChange)) { _ in
                guard !workspaceViewModel.isBlockedByCutover else { return }
                pendingWorkspaceRefreshTask?.cancel()
                pendingWorkspaceRefreshTask = Task {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled else { return }
                    await workspaceViewModel.refresh()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .goatLiveThreadDidChange)) { notification in
                guard !workspaceViewModel.isBlockedByCutover,
                      let info = notification.userInfo,
                      let scopedID = info["threadId"] as? String else { return }
                let rawID = (info["rawThreadId"] as? String) ?? HostScopedThreadID.rawThreadID(from: scopedID)
                let envID = info["environmentId"] as? String
                let activeOpenThreadID = Self.activeOpenThreadID(
                    in: workspaceViewModel,
                    scopedID: scopedID,
                    rawID: rawID
                )
                guard let activeOpenThreadID else { return }
                pendingThreadRefreshTask?.cancel()
                pendingThreadRefreshTask = Task {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled else { return }
                    await workspaceViewModel.detailViewModel(for: activeOpenThreadID, machineID: envID).refreshSilently()
                }
            }
    }

    private static func activeOpenThreadID(
        in workspace: WorkspaceViewModel,
        scopedID: String,
        rawID: String
    ) -> String? {
        if let selected = workspace.selectedThreadID,
           selected == scopedID || selected == rawID || HostScopedThreadID.rawThreadID(from: selected) == rawID {
            return selected
        }
        if case .thread(.existing(let ref)) = workspace.navigator.path.last,
           ref.threadId == scopedID || ref.threadId == rawID || HostScopedThreadID.rawThreadID(from: ref.threadId) == rawID {
            return ref.threadId
        }
        return nil
    }

    /// Maps native-only custom URL schemes (`goat2-native-dev://`, `goat2-native-preview://`, `goat2-native://`)
    /// onto canonical Pen schemes (`goat2-dev://`, `goat2-preview://`, `goat2://`) so `PairingInputClassifier`
    /// recognizes the channel while `Info.plist` avoids colliding with the RN app's schemes.
    private static func normalizeNativePairLink(_ raw: String, scheme: String) -> String {
        let replacement: String? = switch scheme {
        case "goat2-native-dev": "goat2-dev"
        case "goat2-native-preview": "goat2-preview"
        case "goat2-native": "goat2"
        default: nil
        }
        guard let replacement else { return raw }
        return replacement + raw.dropFirst(scheme.count)
    }
}

#if DEBUG
#Preview("GOAT 2 Native — Dark") {
    GoatAppRootView(client: PreviewGoatCoreClient(), identity: .preview)
        .preferredColorScheme(.dark)
}

#Preview("GOAT 2 Native — Light") {
    GoatAppRootView(client: PreviewGoatCoreClient(), identity: .preview)
        .preferredColorScheme(.light)
}
#endif
