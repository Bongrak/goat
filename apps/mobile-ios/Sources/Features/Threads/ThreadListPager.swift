import Foundation
import Observation

/// The host query behind the Threads list (RN `useRustShellThreadListQuery`, `useRustShellQueries.ts:315-470`).
/// Native has no on-device card index, so the page comes from `GoatCoreClientProtocol.searchThreads`; a client
/// that cannot answer leaves the list empty with "Load failed · Retry" (fail closed, no fallback list).
@MainActor
@Observable
public final class ThreadListPager {
    public struct Scope: Hashable, Sendable {
        public var machineID: String?
        public var query: String

        public init(machineID: String?, query: String) {
            self.machineID = machineID
            self.query = query
        }
    }

    public typealias Fetch = @MainActor (ThreadSearchQuery) async throws -> ThreadPageResult

    /// RN `RUST_SHELL_DEFAULT_PAGE_LIMIT`: host rows each Show more adds.
    public static let pageStep = 50

    public private(set) var scope: Scope?
    public private(set) var threads: [ThreadSummary] = []
    /// Rows the host query itself returned for the scope.
    public private(set) var hostCount = 0
    public private(set) var hasMore = false
    public private(set) var totalCount = 0
    public private(set) var isPending = false
    public private(set) var failed = false
    public private(set) var extra = 0

    @ObservationIgnored private var generation: UInt64 = 0

    public init() {}

    /// Host rows still unread for the scope, for the "Show more ({count})" label (RN adds 1 when only
    /// `hasMore` is known).
    public var unloadedCount: Int {
        hasMore ? max(1, totalCount - hostCount) : 0
    }

    /// RN asks for `max(50, limit + 50)` rows plus the Show more budget (`useThreadListV2.ts:160-168`).
    public func requestLimit(pageLimit: Int) -> Int {
        max(Self.pageStep, pageLimit + Self.pageStep) + extra
    }

    public func growBudget() {
        extra += Self.pageStep
    }

    public func load(scope: Scope, pageLimit: Int, fetch: Fetch) async {
        if scope != self.scope {
            self.scope = scope
            extra = 0
        }
        generation &+= 1
        let current = generation
        threads = []
        isPending = true
        failed = false
        let limit = requestLimit(pageLimit: pageLimit)
        do {
            let page = try await fetchPage(scope: scope, limit: limit, fetch: fetch)
            guard current == generation else { return }
            threads = page.items
            hostCount = page.items.count
            hasMore = page.hasMore
            totalCount = page.totalCount
            isPending = false
        } catch {
            guard current == generation else { return }
            threads = []
            hostCount = 0
            hasMore = false
            totalCount = 0
            isPending = false
            failed = true
        }
    }

    /// Follows the host cursor until `limit` rows (RN `queryPagedCardsFromRust` walks 256-row native pages).
    private func fetchPage(scope: Scope, limit: Int, fetch: Fetch) async throws -> ThreadPageResult {
        var items: [ThreadSummary] = []
        var seen = Set<String>()
        var cursor: String?
        var hasMore = false
        var total = 0
        repeat {
            let page = try await fetch(ThreadSearchQuery(
                query: scope.query, machineID: scope.machineID, runState: nil, runStates: nil,
                ownedAgentsOnly: false, includeArchived: false, cursor: cursor, limit: limit - items.count))
            let before = items.count
            for item in page.items where items.count < limit && seen.insert(item.id).inserted {
                items.append(item)
            }
            // Rows past the limit stay on the host for the next Show more.
            hasMore = page.hasMore || !page.items.allSatisfy { seen.contains($0.id) }
            total = max(total, page.totalCount)
            cursor = page.nextCursor
            // A page with nothing new (empty or only rows already listed) ends the walk.
            if items.count == before { break }
        } while hasMore && cursor != nil && items.count < limit
        return ThreadPageResult(items: items, nextCursor: cursor, hasMore: hasMore, totalCount: total)
    }
}

/// The list footer (RN `ThreadListV2ShowMoreRow`, `thread-list-v2-group-rows.tsx:120-147`).
public struct ThreadListPaging: Equatable, Sendable {
    public let hidden: Int
    public let loading: Bool
    public let failed: Bool
    public let canShowLess: Bool
    public let offersMore: Bool

    public var label: String? {
        guard offersMore else { return nil }
        if loading { return "Loading" }
        if failed { return "Load failed · Retry" }
        return "Show more (\(hidden))"
    }
}
