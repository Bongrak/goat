import Foundation

/// Host paging of the Threads list (R7-07, RN `usePagedThreadList.ts:80-262`).
extension ThreadsViewModel {
    /// The host query scope: the chosen machine (RN `environmentId`). The project filter stays local because
    /// `ThreadSearchQuery` has no project scope (missing host call, RN `projectSearchScope`).
    public var pagerScope: ThreadListPager.Scope {
        ThreadListPager.Scope(machineID: selectedMachineID, query: "")
    }

    /// Changes whenever the list must ask the host again.
    public var pageRequestKey: String {
        "\(pagerScope.machineID ?? "*")|\(pagerScope.query)|\(pageLimit)|\(pager.extra)|\(reloadToken)"
    }

    public func loadPage(fetch: ThreadListPager.Fetch) async {
        await pager.load(scope: pagerScope, pageLimit: pageLimit, fetch: fetch)
    }

    /// The threads the list partitions: the host page.
    public func listedThreads(snapshot: WorkspaceSnapshot?) -> [ThreadSummary] {
        pager.threads
    }

    private var browsing: Bool {
        !isSearchPresented || searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// RN `less`: browsing past page 1.
    public var showLessAvailable: Bool {
        browsing && pageLimit > ThreadListPartition.previewCount
    }

    /// RN `canPage` and `hidden` (`usePagedThreadList.ts:214-232`). A failed host page reads "Load failed · Retry"
    /// so the list never sits empty without a way back.
    public func paging(layout: ThreadListLayout) -> ThreadListPaging? {
        guard browsing else { return nil }
        let expanded = preferences.shelves.settledShelfExpanded
        let canPage = expanded || layout.idleCount > 0 || layout.settledCount == 0 || pager.hasMore
        let hidden = layout.hiddenIdleCount + (expanded ? layout.hiddenSettledCount : 0) + pager.unloadedCount
        let offersMore = canPage && (hidden > 0 || pager.isPending || pager.failed)
        guard offersMore || showLessAvailable else { return nil }
        return ThreadListPaging(hidden: hidden, loading: pager.isPending, failed: pager.failed,
                                canShowLess: showLessAvailable, offersMore: offersMore)
    }

    /// RN `more`: a failed page is asked for again; otherwise 20 more window rows and 50 more host rows.
    public func showMore() {
        guard !pager.isPending else { return }
        if pager.failed {
            reloadToken &+= 1
            return
        }
        if pager.hasMore { pager.growBudget() }
        pageLimit += ThreadListPartition.pageCount
    }

    public func showLess() {
        pageLimit = ThreadListPartition.previewCount
    }

    /// RN `hasAnyThreads` (`HomeScreen.tsx:775-778`): any thread at all, a settled row, or a page to load.
    public func hasAnyThreads(layout: ThreadListLayout, snapshot: WorkspaceSnapshot) -> Bool {
        layout.hasAnyThreads || snapshot.threads.contains { !$0.isArchived } || layout.settledCount > 0
            || paging(layout: layout)?.offersMore == true
    }
}
