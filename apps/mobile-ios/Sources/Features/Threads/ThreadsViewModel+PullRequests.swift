import Foundation

/// The row badge's data (P6G4-12). RN reads the thread shell's `pullRequests`; `FfiThreadSummary` has none, so the
/// list asks `loadThreadLinkedPullRequests` for each listed thread (missing host field: the thread's pull request
/// links on the list summary).
extension ThreadsViewModel {
    public func loadLinkedPullRequests(threads: [ThreadSummary], client: any GoatCoreClientProtocol) async {
        linkedPullRequestGeneration &+= 1
        let generation = linkedPullRequestGeneration
        let refs = threads.filter { !$0.isArchived }
            .map { GoatThreadRef(environmentId: $0.machineID, threadId: $0.id) }
        var loaded: [String: [ThreadLinkedPullRequestRecord]] = [:]
        await withTaskGroup(of: (String, [ThreadLinkedPullRequestRecord]?).self) { group in
            for ref in refs {
                group.addTask { (ref.threadId, try? await client.loadThreadLinkedPullRequests(thread: ref)) }
            }
            for await (id, links) in group {
                if let links { loaded[id] = links }
            }
        }
        guard generation == linkedPullRequestGeneration, !Task.isCancelled else { return }
        linkedPullRequests = loaded
    }
}
