import Foundation

extension PreviewGoatCoreClient {
    public func subscribeThreadBackgroundWork(environmentID: String, threadID: String) -> AsyncThrowingStream<ThreadBackgroundWork, any Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            if let forcedError { continuation.finish(throwing: forcedError); return }
            continuation.yield(.init(items: [
                .init(taskID: "agent", kind: .subagent, label: "Inspect sources", description: "Inspect sources", childThreadID: "preview-child", waiting: true),
                .init(taskID: "command", kind: .command, label: "git status", description: "git status", childThreadID: nil, waiting: false),
                .init(taskID: "pull-request-watch:preview/repo#1", kind: .monitor, label: "PR #1 checks", description: "PR #1 checks", childThreadID: nil, waiting: true)
            ], parentBusy: false))
        }
    }
}
