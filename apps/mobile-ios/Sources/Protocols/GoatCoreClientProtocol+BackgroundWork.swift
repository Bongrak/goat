import Foundation

/// RN threadExecution.ts:754–765, 792–822; the producer supplies the presented labels and collected PR watches.
public struct ThreadBackgroundWork: Sendable, Equatable {
    public struct Item: Sendable, Equatable, Identifiable {
        public enum Kind: String, Sendable, Equatable { case subagent, command, monitor, backgroundTask = "background_task" }
        public var taskID: String
        public var kind: Kind
        public var label: String
        public var description: String?
        public var childThreadID: String?
        public var waiting: Bool
        public var id: String { taskID }

        public init(taskID: String, kind: Kind, label: String, description: String?, childThreadID: String?, waiting: Bool) {
            self.taskID = taskID; self.kind = kind; self.label = label; self.description = description
            self.childThreadID = childThreadID; self.waiting = waiting
        }
    }
    public var items: [Item]
    public var parentBusy: Bool
    /// RN `canOperateThread`: this connection may stop the thread's work (ThreadDetailScreen.tsx:676-680).
    public var canOperateThread: Bool
    public init(items: [Item], parentBusy: Bool, canOperateThread: Bool) {
        self.items = items; self.parentBusy = parentBusy; self.canOperateThread = canOperateThread
    }
}

public extension GoatCoreClientProtocol {
    func subscribeThreadBackgroundWork(environmentID: String, threadID: String) -> AsyncThrowingStream<ThreadBackgroundWork, any Error> {
        AsyncThrowingStream { $0.finish(throwing: GoatCoreError.coreBindingNotAttached(operation: "subscribeThreadBackgroundWork")) }
    }
}
