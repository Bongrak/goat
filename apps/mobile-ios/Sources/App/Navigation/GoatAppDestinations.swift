import SwiftUI

/// The one place feature lanes register the native screen for an RN route (charter section 4: one line per
/// route is the hook a lane adds outside its own files). Runs after `WorkspaceViewModel`'s own
/// registrations, so a line here replaces them. Example:
///
/// ```swift
/// registry.register(.settingsUsage) { _ in UsageScreenView(client: workspace.client) }
/// registry.register(.gitOverview) { route in
///     if case .gitOverview(let ref) = route { GitOverviewSheet(thread: ref, client: workspace.client) }
/// }
/// ```
///
/// Routes with no line here and no workspace registration are refused by `GoatNavigator` (assertion in
/// Debug), and entry points that RN only shows for working screens stay hidden.
@MainActor
public enum GoatAppDestinations {
    public static func register(into registry: GoatDestinationRegistry, workspace: WorkspaceViewModel) {
        LiveSurfaceDestinations.register(into: registry, navigator: workspace.navigator, clients: .current)
        registerSettings(into: registry, workspace: workspace)
        registerAddEnvironment(into: registry, workspace: workspace)
    }

    // MARK: - Add Environment (RN `SettingsEnvironmentNew`, lane S1b)

    /// RN pushes Add Environment as a card (`Stack.tsx`, no presentation set). Every entry point (Settings rows
    /// with their intent, the account menu's Pair a machine, the Machines sheet, empty states) goes through
    /// `WorkspaceViewModel.presentPairing(route:)` or this route, so one page draws them all.
    static func registerAddEnvironment(into registry: GoatDestinationRegistry, workspace: WorkspaceViewModel) {
        registry.register(.settingsEnvironmentNew) { [weak workspace] route in
            if let workspace {
                WorkspaceAddEnvironmentPage(
                    workspace: workspace,
                    route: AddEnvironmentRoute(settingsParams: settingsRequest(for: route)?.params ?? [:])
                )
            }
        }
        registry.registerPartial(.artifactViewer) { [weak workspace] route in
            workspace.flatMap { ArtifactViewerDestination.view(for: route, workspace: $0) }
        }
    }

    // MARK: - Settings (RN Settings tab and its pages)

    /// RN's Settings tab and every Settings page the Settings lane builds. The tab sits inside the shell's
    /// NavigationStack, so its pages are shell routes (`GoatRoute.settingsPage` and friends) pushed through
    /// GoatNavigator; that is also what the iPad Settings column and `openSettings(page)` expect.
    static func registerSettings(into registry: GoatDestinationRegistry, workspace: WorkspaceViewModel) {
        let preferences = SettingsPreferences.app
        let pages = SettingsPageDestinations.live(SettingsPageContext(
            client: workspace.client,
            preferences: preferences,
            identity: workspace.identity,
            machines: { [weak workspace] in workspace?.snapshot?.machines.map(SettingsMachineRecord.init(summary:)) ?? [] },
            onOpenFleet: { [weak workspace] in workspace?.isMachinePickerPresented = true }
        ))
        let open: @MainActor (SettingsRouteRequest) -> Void = { [weak workspace] request in
            guard let workspace else { return }
            openSettingsRoute(request, pages: pages, workspace: workspace)
        }

        registry.register(.settings) { [weak workspace] _ in
            // Drawn only while the Settings tab is open: the shell keeps hidden slots mounted inside its one
            // NavigationStack, so a hidden hub would still put its "Settings" title, toolbar and rows into the
            // shared navigation bar and the accessibility tree on every tab. Closing removes the hub, which resets
            // its scope and checklist review the way settingsClosed() does.
            if let workspace, workspace.navigator.isSettingsOpen {
                SettingsTabRootView(
                    client: workspace.client,
                    preferences: preferences,
                    identity: workspace.identity,
                    destinations: pages,
                    onOpenFleet: { workspace.isMachinePickerPresented = true },
                    isOpen: workspace.navigator.isSettingsOpen,
                    embedsNavigationStack: false,
                    onOpenInShell: open,
                    onExternalRoute: open
                )
            }
        }

        for name in SettingsRouteName.allCases where name != .settings && pages.canOpen(name) {
            guard let goatName = GoatRouteName(rawValue: name.rawValue) else { continue }
            registry.registerPartial(goatName) { route in
                guard let request = settingsRequest(for: route) else { return nil }
                return pages.page(for: request, onOpen: open)
            }
        }
    }

    /// Opens a Settings request: a page this app registered pushes (or presents, for Legal) through the navigator;
    /// Add Environment opens through `presentPairing(route:)` with the request's intent; any other route opens
    /// only once its screen is registered, so an unbuilt one does nothing instead of tripping the navigator's
    /// unregistered-route assertion.
    static func openSettingsRoute(_ request: SettingsRouteRequest, pages: SettingsPageDestinations, workspace: WorkspaceViewModel) {
        let navigator = workspace.navigator
        if request.name == .settingsEnvironmentNew {
            // Carries the Settings intent (hub, change-hub, add-server) into the pairing model.
            workspace.presentPairing(route: AddEnvironmentRoute(settingsParams: request.params))
        } else if let route = goatRoute(for: request), navigator.canOpen(route.name) {
            navigator.navigate(route)
        }
    }

    static func openExternalSettingsRoute(_ request: SettingsRouteRequest, in navigator: GoatNavigator) {
        guard let route = goatRoute(for: request), navigator.canOpen(route.name) else { return }
        navigator.navigate(route)
    }

    /// The shell route for a Settings request (RN route names are shared).
    static func goatRoute(for request: SettingsRouteRequest) -> GoatRoute? {
        guard let name = GoatRouteName(rawValue: request.name.rawValue) else { return nil }
        switch name {
        case .settingsEnvironmentDetail:
            guard let id = request.params["environmentId"] else { return nil }
            return .settingsEnvironmentDetail(environmentId: id)
        case .settingsOpenSourceLicense:
            guard let key = request.params["entryKey"] else { return nil }
            return .settingsOpenSourceLicense(entryKey: key)
        case .settingsLegal:
            return .settingsLegal
        default:
            return GoatRoute.settingsPageRoute(name, GoatRouteParams(request.params))
        }
    }

    /// The Settings request a shell route carries, for drawing it with the Settings lane's page builders.
    static func settingsRequest(for route: GoatRoute) -> SettingsRouteRequest? {
        switch route {
        case .settingsPage(let name, let params):
            return SettingsRouteName(rawValue: name.rawValue).map { SettingsRouteRequest($0, params: params.values) }
        case .settingsEnvironmentDetail(let id):
            return SettingsRouteRequest(.settingsEnvironmentDetail, params: ["environmentId": id])
        case .settingsOpenSourceLicense(let key):
            return SettingsRouteRequest(.settingsOpenSourceLicense, params: ["entryKey": key])
        case .settingsLegal:
            return SettingsRouteRequest(.settingsLegal)
        default:
            return nil
        }
    }
}

/// The Add Environment card. It reuses the pairing model `presentPairing(route:)` created, or makes one for the
/// route when the navigator opened it directly (account menu, links). Finishing pops the card and refreshes.
private struct WorkspaceAddEnvironmentPage: View {
    let workspace: WorkspaceViewModel
    @State private var model: PairingViewModel

    init(workspace: WorkspaceViewModel, route: AddEnvironmentRoute) {
        self.workspace = workspace
        _model = State(initialValue: workspace.activePairingViewModel
            ?? PairingViewModel(client: workspace.client, identity: workspace.identity, route: route))
    }

    var body: some View {
        let owner = workspace
        let model = model
        return AddEnvironmentView(viewModel: model, presentation: .card)
            .onAppear { [weak owner] in
                model.onFinished = { [weak owner] in
                    guard let workspace = owner else { return }
                    if workspace.navigator.path.last?.name == .settingsEnvironmentNew {
                        workspace.navigator.goBack()
                    }
                    workspace.dismissPairing()
                    Task { await workspace.refresh() }
                }
            }
            .onDisappear {
                if workspace.navigator.path.last?.name != .settingsEnvironmentNew,
                   workspace.activePairingViewModel === model {
                    workspace.dismissPairing()
                }
            }
    }
}

extension AddEnvironmentRoute {
    /// RN route params of `SettingsEnvironmentNew` (`connectionsNewRouteHelpers.ts:15-28`): `intent` is
    /// `hub`, `change-hub` or `add-server`; `routeFor` makes it an added route; `pen` is an OS camera link.
    init(settingsParams params: [String: String]) {
        let intent: ConnectHubIntent? = switch params["intent"] {
        case "hub": .hub
        case "change-hub": .changeHub
        case "add-server": .addServer
        default: nil
        }
        self.init(
            intent: intent,
            routeFor: params["routeFor"],
            replaceEnvironmentId: params["replaceEnvironmentId"],
            penDeepLink: params["pen"]
        )
    }

    /// The same params, for opening the route.
    var settingsParams: [String: String] {
        var params: [String: String] = [:]
        switch intent {
        case .hub: params["intent"] = "hub"
        case .changeHub: params["intent"] = "change-hub"
        case .addServer: params["intent"] = "add-server"
        case .addRoute, nil: break
        }
        params["routeFor"] = routeFor
        params["replaceEnvironmentId"] = replaceEnvironmentId
        params["pen"] = penDeepLink
        return params
    }
}
