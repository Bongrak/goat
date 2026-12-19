import Foundation

/// Host paging of the Threads list (R7-07, RN `usePagedThreadList.ts:80-262`).
extension ThreadsViewModel {
    /// The host query scope: the chosen machine (RN `environmentId`) and, while searching, the trimmed query (RN
    /// `searchQuery` on `queryRustShellThreadPage`). The project filter stays local because `ThreadSearchQuery` has
    /// no project scope (missing host call, RN `projectSearchScope`).
    public var pagerScope: ThreadListPager.Scope {
        ThreadListPager.Scope(machineID: selectedMachineID, query: browsing ? "" : trimmedSearch)
    }

    /// Changes whenever the list must ask the host again.
    public var pageRequestKey: String {
        "\(pagerScope.machineID ?? "*")|\(pagerScope.query)|\(pageLimit)|\(pager.extra)|\(reloadToken)"
    }

    public func loadPage(fetch: ThreadListPager.Fetch) async {
        await pager.load(scope: pagerScope, pageLimit: pageLimit, fetch: fetch)
    }

    /// The threads the list partitions: the host page, then while browsing the held Priority rows, the selected
    /// thread and queued sends the page missed (RN exemptions, `threadListV2.ts:530-553`). Exemptions keep RN's
    /// `inScope`: never archived and on the chosen machine; the partition applies the project rule.
    public func listedThreads(snapshot: WorkspaceSnapshot?, selectedThreadID: String? = nil) -> [ThreadSummary] {
        var listed = pager.threads
        guard browsing, let snapshot else { return listed }
        var seen = Set(listed.map(\.id))
        let candidates = snapshot.threads.filter { thread in
            !thread.isArchived && (selectedMachineID == nil || thread.machineID == selectedMachineID)
        }
        func add(where include: (ThreadSummary) -> Bool) {
            for thread in candidates where include(thread) && seen.insert(thread.id).inserted {
                listed.append(thread)
            }
        }
        add { priorityHolds[$0.id] != nil }
        if let selectedThreadID { add { $0.id == selectedThreadID } }
        add { lifecycle.lifecycle(for: $0.id).hasQueuedSend }
        return listed
    }

    private var trimmedSearch: String { searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var browsing: Bool {
        !isSearchPresented || trimmedSearch.isEmpty
    }

    /// RN search `loading` and `failed` (`usePagedThreadList.ts:247-250`): the host search page.
    public var isSearchPending: Bool { !browsing && pager.isPending }
    public var searchFailed: Bool { !browsing && pager.failed }

    /// RN `less`: browsing past page 1.
    public var showLessAvailable: Bool {
        browsing && pageLimit > ThreadListPartition.previewCount
    }

    /// RN `canPage` and `hidden` (`usePagedThreadList.ts:214-232`). A failed host page reads "Load failed · Retry"
    /// so the list never sits empty without a way back.
    public func paging(layout: ThreadListLayout) -> ThreadListPaging? {
        guard browsing else {
            // Search pages only the host's matches (RN `usePagedThreadList.ts:244-257`).
            let offersMore = pager.hasMore || pager.isPending || pager.failed
            guard offersMore else { return nil }
            return ThreadListPaging(hidden: pager.unloadedCount, loading: pager.isPending, failed: pager.failed,
                                    canShowLess: false, offersMore: true)
        }
        let expanded = preferences.shelves.settledShelfExpanded
        let canPage = expanded || layout.idleCount > 0 || layout.settledCount == 0 || pager.hasMore
        let hidden = layout.hiddenIdleCount + (expanded ? layout.hiddenSettledCount : 0) + pager.unloadedCount
        let offersMore = canPage && (hidden > 0 || pager.isPending || pager.failed)
        guard offersMore || showLessAvailable else { return nil }
        return ThreadListPaging(hidden: hidden, loading: pager.isPending, failed: pager.failed,
                                canShowLess: showLessAvailable, offersMore: offersMore)
    }

    /// RN `more`: a failed page is asked for again; otherwise 20 more window rows and 50 more host rows. Search asks
    /// only for 50 more host rows (RN `moreTitles`).
    public func showMore() {
        guard !pager.isPending else { return }
        if pager.failed {
            reloadToken &+= 1
            return
        }
        guard browsing else {
            if pager.hasMore { pager.growBudget() }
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
