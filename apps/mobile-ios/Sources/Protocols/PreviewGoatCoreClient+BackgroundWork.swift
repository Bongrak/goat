import Foundation

extension PreviewGoatCoreClient {
    /// One demo thread has background work (a subagent whose child thread exists, a command and a PR watch); every
    /// other thread has none, so the demo shows the background status in one place.
    public func subscribeThreadBackgroundWork(environmentID: String, threadID: String) -> AsyncThrowingStream<ThreadBackgroundWork, any Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            if let forcedError { continuation.finish(throwing: forcedError); return }
            let items: [ThreadBackgroundWork.Item] = threadID == Self.backgroundWorkDemoThreadID ? [
                .init(taskID: "agent", kind: .subagent, label: "Inspect sources", description: "Inspect sources",
                      childThreadID: "thr-ios-scaffold", waiting: true),
                .init(taskID: "command", kind: .command, label: "git status", description: "git status", childThreadID: nil, waiting: false),
                .init(taskID: "pull-request-watch:github.com/goat-si/goat#6528", kind: .monitor, label: "PR #6528 checks",
                      description: "PR #6528 checks", childThreadID: nil, waiting: true),
            ] : []
            continuation.yield(.init(items: items, parentBusy: false, canOperateThread: true))
        }
    }

    static let backgroundWorkDemoThreadID = "thr-keychain"

    /// Stops the thread only on the machine that named it; a thread of another machine fails like the host would.
    public func interruptThreadTurn(environmentID: String, threadID: String) async throws {
        _ = try await loadThreadDetail(threadID: threadID, machineID: environmentID.isEmpty ? nil : environmentID)
        _ = try await stopThreadRun(threadID: threadID)
    }
}
