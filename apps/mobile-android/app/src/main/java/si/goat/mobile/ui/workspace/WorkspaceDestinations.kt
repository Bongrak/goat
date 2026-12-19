package si.goat.mobile.ui.workspace

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import si.goat.mobile.core.DiffScope
import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.core.UsageLimitWindowKind
import si.goat.mobile.features.diffviewer.DiffViewerScreen
import si.goat.mobile.features.pullrequests.PullRequestsScreen
import si.goat.mobile.features.usage.UsageAccountScreen
import si.goat.mobile.features.usage.UsageScreen
import si.goat.mobile.navigation.GoatDestinationRegistry
import si.goat.mobile.navigation.GoatRoute
import si.goat.mobile.navigation.GoatRouteName
import si.goat.mobile.navigation.GoatRouteParams
import si.goat.mobile.navigation.GoatThreadDraft
import si.goat.mobile.navigation.GoatThreadRef
import si.goat.mobile.navigation.GoatThreadTarget
import si.goat.mobile.navigation.LocalGoatNavigator
import si.goat.mobile.ui.features.thread.ThreadDetailScreen
import si.goat.mobile.ui.features.thread.ThreadDraftStore

/**
 * The native screens behind RN routes. A lane mounts its screen with one line here, for example
 * `registry.register(GoatRouteName.SettingsUsage) { UsageScreen(coreClient) }`. A route without a line stays
 * closed: the navigator refuses it and entry points gated on `canOpen` stay hidden.
 */
internal fun GoatDestinationRegistry.registerWorkspaceDestinations(
    coreClient: GoatCoreClient,
    draftStore: ThreadDraftStore,
    isPreviewDemoActive: Boolean,
    lastOpenedThreadId: () -> String?,
) {
    // Existing threads only; drafts belong to the thread lane (A3) and stay closed until it registers them.
    registerPartial(
        GoatRouteName.Thread,
        canDraw = { route -> (route as GoatRoute.Thread).target is GoatThreadTarget.Existing },
    ) { route ->
        val navigator = LocalGoatNavigator.current
        ThreadDetailScreen(
            threadId = checkNotNull(route.threadRef).threadId,
            coreClient = coreClient,
            onNavigateBack = { navigator.goBack() },
            draftStore = draftStore,
            isPreviewDemoActive = isPreviewDemoActive,
        )
    }
    register(GoatRouteName.PullRequests) {
        PullRequestsDestination(coreClient, lastOpenedThreadId)
    }
    register(GoatRouteName.SettingsUsage) { route ->
        val navigator = LocalGoatNavigator.current
        val tabParam = (route as? GoatRoute.SettingsPage)?.params?.get("tab")
        UsageScreen(
            coreClient = coreClient,
            initialTabParam = tabParam,
            onNavigateBack = { navigator.goBack() },
            onOpenAccount = { accountKey, windowId, windowKind, environmentIds ->
                val params = buildMap {
                    put("accountKey", accountKey)
                    if (windowId != null) put("windowId", windowId)
                    if (windowKind != null) put("windowKind", windowKind.wireName)
                    if (environmentIds != null) put("environmentIds", environmentIds.joinToString(","))
                }
                val accountRoute = GoatRoute.settingsPageRoute(
                    GoatRouteName.SettingsUsageAccount,
                    GoatRouteParams(params),
                )
                if (accountRoute != null) {
                    navigator.navigate(accountRoute)
                }
            },
            onOpenConnections = {
                if (navigator.canOpen(GoatRouteName.SettingsEnvironments)) {
                    GoatRoute.settingsPageRoute(GoatRouteName.SettingsEnvironments)
                        ?.let(navigator::openSettings)
                } else if (navigator.canOpen(GoatRouteName.Connections)) {
                    navigator.navigate(GoatRoute.Connections)
                }
            },
            onOpenThread = { environmentId, threadId ->
                navigator.navigate(
                    GoatRoute.Thread(GoatThreadTarget.Existing(GoatThreadRef(environmentId, threadId))),
                )
            },
            onNewThread = {
                val draftRoute = GoatRoute.Thread(GoatThreadTarget.Draft(GoatThreadDraft()))
                if (navigator.canDraw(draftRoute)) {
                    navigator.navigate(draftRoute)
                }
            },
        )
    }
    register(GoatRouteName.SettingsUsageAccount) { route ->
        val navigator = LocalGoatNavigator.current
        val params = (route as? GoatRoute.SettingsPage)?.params ?: GoatRouteParams.None
        val accountKey = params["accountKey"].orEmpty()
        val windowId = params["windowId"]?.takeIf { it.isNotBlank() }
        val windowKind = params["windowKind"]?.let { wire ->
            UsageLimitWindowKind.entries.firstOrNull { it.wireName == wire }
        }
        val environmentIds = params["environmentIds"]?.let { raw ->
            if (raw.isBlank()) emptySet() else raw.split(',').filter { it.isNotBlank() }.toSet()
        }
        UsageAccountScreen(
            coreClient = coreClient,
            accountKey = accountKey,
            windowId = windowId,
            windowKind = windowKind,
            environmentIds = environmentIds,
            onNavigateBack = { navigator.goBack() },
        )
    }
}

/**
 * RN `PullRequests` (Stack.tsx:713-717). The native list opens its diff in place; Back from the diff returns
 * to the list, and Back from the list pops the route (pass-2 U1-28).
 */
@Composable
private fun PullRequestsDestination(coreClient: GoatCoreClient, lastOpenedThreadId: () -> String?) {
    val navigator = LocalGoatNavigator.current
    var showingDiff by rememberSaveable { mutableStateOf(false) }
    if (showingDiff) {
        BackHandler { showingDiff = false }
        DiffViewerScreen(
            threadId = lastOpenedThreadId(),
            coreClient = coreClient,
            initialScope = DiffScope.BRANCH_BASE,
            onNavigateBack = { showingDiff = false },
        )
    } else {
        PullRequestsScreen(
            coreClient = coreClient,
            onNavigateBack = { navigator.goBack() },
            onJumpToDiff = { showingDiff = true },
        )
    }
}
