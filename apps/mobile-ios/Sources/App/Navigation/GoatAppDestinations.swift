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
        // The one app-wide preference document (RN keeps one settings store); the app root reads its appearance.
        let settingsPreferences = SettingsPreferences.app
        let settingsPages = SettingsPageDestinations.live(SettingsPageContext(
            client: workspace.client,
            preferences: settingsPreferences,
            identity: workspace.identity,
            machines: { [weak workspace] in
                (workspace?.snapshot?.machines ?? []).map { SettingsMachineRecord(hubMachine: SettingsHubMachine(summary: $0)) }
            },
            // No onOpenFleet: RN's fleet sheet opens a machine's Settings detail and pairs through Add Environment
            // (SettingsEnvironmentsRouteScreen.tsx:392-406); the shell's machine picker switches the selected machine
            // instead, so the pill stays a summary until the pairing lane's fleet sheet is mounted here.
            hostedByNavigator: true,
            canOpenExternal: { [weak workspace] name in
                guard let workspace, let route = GoatRouteName(rawValue: name.rawValue) else { return false }
                return workspace.navigator.canOpen(route)
            }
        ))
        let openRoute: @MainActor (SettingsRouteRequest) -> Void = { [weak workspace] request in
            if let workspace { openSettingsRoute(request, in: workspace.navigator) }
        }
        registry.register(.settings) { [weak workspace] _ in
            // Drawn only while the Settings tab is open: the shell keeps hidden slots mounted inside its one
            // NavigationStack, so a hidden hub would still put its "Settings" title, toolbar and rows into the
            // shared navigation bar and the accessibility tree on every tab. Closing removes the hub, which resets
            // its scope and checklist review the way settingsClosed() does.
            if let workspace, workspace.navigator.isSettingsOpen {
                SettingsTabRootView(
                    client: workspace.client,
                    preferences: settingsPreferences,
                    identity: workspace.identity,
                    destinations: settingsPages,
                    isOpen: workspace.navigator.isSettingsOpen,
                    embedsNavigationStack: false,
                    // A row shows only when the navigator can open its route, this lane's pages and other lanes'
                    // screens alike (Decision inbox appears once the inbox lane registers it).
                    canOpenRoute: { [weak workspace] name in
                        guard let workspace, let route = GoatRouteName(rawValue: name.rawValue) else { return false }
                        return workspace.navigator.canOpen(route)
                    },
                    onRoute: openRoute
                )
            }
        }
        // Every page this lane builds, one registration per RN route; the navigator applies RN's presentation.
        for name in settingsPages.routeNames {
            guard let routeName = GoatRouteName(rawValue: name.rawValue) else { continue }
            registry.registerPartial(routeName) { route in
                SettingsRouteRequest(route: route).flatMap { settingsPages.page(for: $0, onOpen: openRoute) }
            }
        }
    }

    /// Opens a Settings route through the navigator once its screen is registered (this lane's pages, Decision
    /// inbox, Add Environment); an unregistered route does nothing instead of tripping the navigator's assertion,
    /// and the hub does not draw its row.
    static func openSettingsRoute(_ request: SettingsRouteRequest, in navigator: GoatNavigator) {
        guard let route = GoatRoute(settings: request), navigator.canOpen(route.name) else { return }
        navigator.navigate(route)
    }
}
