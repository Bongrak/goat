package si.goat.mobile.features.pullrequests

import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.navigation.GoatDestinationRegistry
import si.goat.mobile.ui.features.thread.ThreadDraftStore

/**
 * Registers the pull request routes (RN Stack.tsx:713-813 and the ThreadPullRequests sheet, Stack.tsx:1022-1029).
 * WorkspaceDestinations calls this with one line; each screen file adds its own register call here.
 */
internal fun GoatDestinationRegistry.registerPullRequestDestinations(
    coreClient: GoatCoreClient,
    draftStore: ThreadDraftStore,
) {
}
