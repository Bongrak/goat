import Foundation
import Observation

/// `@Observable` ViewModel for the multi-agent Thread Board surface.
///
/// Mirrors RN `useMobileBoard.ts` + `boardPresentation.ts`:
/// - Monotonic generation tokens + structured `Task` cancellation prevent stale board loads from
///   overwriting newer thread switches or refreshes.
/// - Retries reuse the same `clientRequestId` per unchanged draft payload so double-sends cannot
///   duplicate board posts.
/// - Urgent escalations stay surfaced above filters until explicitly resolved.
@Observable
@MainActor
public final class ThreadBoardViewModel {
    private let service: any ThreadBoardServiceProtocol
    private let idGenerator: @Sendable () -> String

    public private(set) var threadID: String
    public private(set) var loadState: ThreadBoardLoadState = .idle
    public var selectedFilter: ThreadBoardFilter = .all
    public var selectedChannel: String = "all"
    public var draft: ThreadBoardPostDraft = ThreadBoardPostDraft()
    public private(set) var isPosting: Bool = false
    public private(set) var resolvingPostIDs: Set<String> = []
    public private(set) var actionErrorMessage: String?
    public private(set) var highlightedSeq: Int?
    public var isOutcomesExpanded: Bool = false

    private var loadGeneration: UInt64 = 0
    private var activeLoadTask: Task<Void, Never>?
    private var pendingAttempt: (payloadKey: String, clientRequestID: String)?

    public init(
        threadID: String,
        service: any ThreadBoardServiceProtocol = PreviewThreadBoardService(),
        idGenerator: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() }
    ) {
        self.threadID = threadID
        self.service = service
        self.idGenerator = idGenerator
    }

    // MARK: - Derived Projections

    public var snapshot: ThreadBoardSnapshot? {
        if case .loaded(let snapshot) = loadState {
            return snapshot
        }
        return nil
    }

    public var activeMembers: [ThreadBoardMember] {
        (snapshot?.members ?? []).filter(\.isActive)
    }

    public var visibleOutcomes: [ThreadBoardOutcome] {
        let outcomes = snapshot?.outcomes ?? []
        return isOutcomesExpanded ? outcomes : Array(outcomes.prefix(3))
    }

    public var channelTabs: [String] {
        guard let snapshot else { return [] }
        let extra = snapshot.channels.filter { $0 != "main" }
        guard !extra.isEmpty else { return [] }
        return ["all", "main"] + extra
    }

    /// Unresolved urgent escalations, ordered newest-first so critical blockers stay prominent.
    public var urgentEscalations: [ThreadBoardPost] {
        (snapshot?.posts ?? [])
            .filter { !$0.isResolved && ($0.isUrgent || $0.kind == .urgent) }
            .sorted { $0.seq > $1.seq }
    }

    /// Actionable attention items (excluding stale departed/finished non-urgent asks).
    public var actionableAttentionCount: Int {
        (snapshot?.posts ?? [])
            .filter { $0.needsAttention && !$0.isStaleAttention }
            .count
    }

    /// Board posts matching the active channel and filter chip, ordered by ascending sequence.
    public var filteredPosts: [ThreadBoardPost] {
        let posts = channelFilteredPosts
        return posts
            .filter { matches($0, filter: selectedFilter) }
            .sorted { $0.seq < $1.seq }
    }

    public func count(for filter: ThreadBoardFilter) -> Int {
        channelFilteredPosts.filter { matches($0, filter: filter) }.count
    }

    public var canSubmitDraft: Bool {
        guard let snapshot, !snapshot.isReadOnly, !isPosting else { return false }
        return !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Loading & Stale-Load Cancellation

    /// Loads the board for `threadID`, cancelling any earlier in-flight load and discarding stale
    /// completions whose generation no longer matches.
    public func load() async {
        let targetThreadID = threadID
        activeLoadTask?.cancel()
        loadGeneration &+= 1
        let generation = loadGeneration
        loadState = .loading
        actionErrorMessage = nil

        let task = Task { [service] in
            do {
                let loaded = try await service.fetchBoard(threadID: targetThreadID)
                guard !Task.isCancelled, self.loadGeneration == generation, self.threadID == targetThreadID else {
                    return
                }
                self.loadState = .loaded(loaded)
                if self.selectedChannel != "all", !loaded.channels.contains(self.selectedChannel) {
                    self.selectedChannel = "all"
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.loadGeneration == generation, self.threadID == targetThreadID else {
                    return
                }
                self.loadState = .failed(error.localizedDescription)
            }
        }
        activeLoadTask = task
        await task.value
    }

    /// Cancels any active load cleanly (e.g., when navigating away from the board).
    public func cancelPendingLoad() {
        loadGeneration &+= 1
        activeLoadTask?.cancel()
        activeLoadTask = nil
    }

    /// Switches to a different thread's board, cancelling any stale load for the previous thread.
    public func switchThread(to newThreadID: String) async {
        threadID = newThreadID
        selectedFilter = .all
        selectedChannel = "all"
        highlightedSeq = nil
        pendingAttempt = nil
        await load()
    }

    // MARK: - Mutations (Post & Resolve)

    /// Posts the current draft to the board, preserving a deterministic `clientRequestId` across
    /// retries of the same payload.
    @discardableResult
    public func submitDraft() async -> Bool {
        guard let currentSnapshot = snapshot else { return false }
        guard !currentSnapshot.isReadOnly else {
            actionErrorMessage = ThreadBoardError.readOnly.localizedDescription
            return false
        }
        let trimmedBody = draft.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty, !isPosting else { return false }

        var payloadDraft = draft
        payloadDraft.body = trimmedBody
        if selectedChannel != "all" {
            payloadDraft.channel = selectedChannel
        }

        let payloadKey = [
            currentSnapshot.boardID,
            payloadDraft.kind.rawValue,
            payloadDraft.channel,
            payloadDraft.targetMemberID ?? "",
            payloadDraft.isUrgent ? "1" : "0",
            payloadDraft.body,
        ].joined(separator: "\u{1F}")

        let attempt: (payloadKey: String, clientRequestID: String)
        if let existing = pendingAttempt, existing.payloadKey == payloadKey {
            attempt = existing
        } else {
            attempt = (payloadKey: payloadKey, clientRequestID: idGenerator())
            pendingAttempt = attempt
        }

        isPosting = true
        actionErrorMessage = nil
        defer { isPosting = false }

        do {
            let posted = try await service.postMessage(
                boardID: currentSnapshot.boardID,
                draft: payloadDraft,
                clientRequestID: attempt.clientRequestID
            )
            if pendingAttempt?.clientRequestID == attempt.clientRequestID {
                pendingAttempt = nil
            }
            upsertPost(posted)
            draft = ThreadBoardPostDraft(
                body: "",
                kind: .instruction,
                targetMemberID: draft.targetMemberID,
                channel: selectedChannel == "all" ? "main" : selectedChannel,
                isUrgent: false
            )
            return true
        } catch {
            actionErrorMessage = error.localizedDescription
            return false
        }
    }

    /// Resolves a single board post (urgent escalation or ask) and updates the snapshot in place.
    @discardableResult
    public func resolvePost(id postID: String) async -> Bool {
        guard let currentSnapshot = snapshot else { return false }
        guard !currentSnapshot.isReadOnly, currentSnapshot.canResolve else {
            actionErrorMessage = ThreadBoardError.forbidden.localizedDescription
            return false
        }
        guard !resolvingPostIDs.contains(postID) else { return false }

        resolvingPostIDs.insert(postID)
        actionErrorMessage = nil
        defer { resolvingPostIDs.remove(postID) }

        do {
            let resolved = try await service.resolvePost(
                boardID: currentSnapshot.boardID,
                postID: postID
            )
            upsertPost(resolved)
            return true
        } catch {
            actionErrorMessage = error.localizedDescription
            return false
        }
    }

    /// Resolves all currently open urgent escalations one by one, stopping on the first refusal.
    @discardableResult
    public func resolveAllUrgent() async -> Int {
        var resolvedCount = 0
        for item in urgentEscalations {
            let ok = await resolvePost(id: item.id)
            if !ok { break }
            resolvedCount += 1
        }
        return resolvedCount
    }

    /// Jumps to a specific sequence number, switching channel to `"all"` if needed (RN `mobileChannelForJump`).
    public func jumpToPost(seq: Int) {
        if let post = snapshot?.posts.first(where: { $0.seq == seq }),
           selectedChannel != "all",
           post.channel != selectedChannel {
            selectedChannel = "all"
        }
        highlightedSeq = seq
    }

    public func clearFilters() {
        selectedFilter = .all
        selectedChannel = "all"
    }

    public func clearActionError() {
        actionErrorMessage = nil
    }

    // MARK: - Helpers

    private var channelFilteredPosts: [ThreadBoardPost] {
        let posts = snapshot?.posts ?? []
        guard selectedChannel != "all" else { return posts }
        return posts.filter { $0.channel == selectedChannel }
    }

    private func matches(_ post: ThreadBoardPost, filter: ThreadBoardFilter) -> Bool {
        switch filter {
        case .all:
            return true
        case .urgent:
            return post.isUrgent || post.kind == .urgent
        case .unresolved:
            return post.needsAttention && !post.isStaleAttention
        case .resolved:
            return post.isResolved
        }
    }

    private func upsertPost(_ post: ThreadBoardPost) {
        guard case .loaded(let current) = loadState else { return }
        var posts = current.posts
        if let index = posts.firstIndex(where: { $0.id == post.id }) {
            posts[index] = post
        } else {
            posts.append(post)
        }
        loadState = .loaded(
            ThreadBoardSnapshot(
                boardID: current.boardID,
                threadID: current.threadID,
                title: current.title,
                goal: current.goal,
                outcomes: current.outcomes,
                members: current.members,
                posts: posts,
                channels: current.channels,
                isReadOnly: current.isReadOnly,
                canResolve: current.canResolve,
                highWaterSeq: max(current.highWaterSeq, post.seq)
            )
        )
    }
}
