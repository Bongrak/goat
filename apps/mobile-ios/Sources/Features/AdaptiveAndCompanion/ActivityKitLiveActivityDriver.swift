// ActivityKit Live Activity driver.
// Port of origin/goat2:apps/mobile/src/features/agent-awareness/agentLiveActivity.ios.ts.

#if canImport(ActivityKit) && os(iOS)
import Foundation
import ActivityKit
#endif

// MARK: - Platform drivers

#if canImport(ActivityKit) && os(iOS)
public struct GoatAgentActivityAttributes: ActivityAttributes, Sendable {
    public typealias ContentState = AgentActivityContent

    public init() {}
}

@MainActor
public final class ActivityKitLiveActivityDriver: LiveActivityDriving {
    public init() {}

    public var isSupported: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    public func currentActivityIDs() -> [String] {
        Activity<GoatAgentActivityAttributes>.activities.map(\.id)
    }

    public func dismissEnded() {
        let finished = Activity<GoatAgentActivityAttributes>.activities.filter {
            $0.activityState == .ended || $0.activityState == .dismissed
        }
        guard !finished.isEmpty else { return }
        Task { @MainActor in
            for activity in finished {
                // ActivityKit's end(_:) is @concurrent and Activity is not Sendable.
                nonisolated(unsafe) let ending = activity
                await ending.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    public func start(_ content: AgentActivityContent, staleDate: Date) -> String? {
        do {
            let activity = try Activity.request(
                attributes: GoatAgentActivityAttributes(),
                content: ActivityContent(state: content, staleDate: staleDate),
                pushType: nil
            )
            return activity.id
        } catch {
            return nil
        }
    }

    public func update(_ id: String, content: AgentActivityContent, staleDate: Date) async {
        guard let activity = Activity<GoatAgentActivityAttributes>.activities.first(where: { $0.id == id }) else {
            return
        }
        nonisolated(unsafe) let updating = activity
        await updating.update(ActivityContent(state: content, staleDate: staleDate))
    }

    public func end(_ id: String, policy: LiveActivityDismissalPolicy) async {
        guard let activity = Activity<GoatAgentActivityAttributes>.activities.first(where: { $0.id == id }) else {
            return
        }
        let dismissal: ActivityUIDismissalPolicy = policy == .immediate ? .immediate : .default
        nonisolated(unsafe) let ending = activity
        await ending.end(nil, dismissalPolicy: dismissal)
    }
}
#endif
