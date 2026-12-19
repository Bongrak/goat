import Foundation
import Testing
@testable import GoatMobileiOSCore

@Suite @MainActor
struct UsageFreshnessTests {
    @Test func dropsStaleAndPassedResetButKeepsExhausted() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        let old = now.addingTimeInterval(-301)
        let account = UsageLimitAccount(id: "a", provider: .codex, name: "A", windows: [
            .init(id: "stale", label: "Stale", usedPercent: 20),
            .init(id: "exhausted", label: "Exhausted", usedPercent: 100),
            .init(id: "reset", label: "Reset", usedPercent: 100, resetsAt: now),
            .init(id: "fresh", label: "Fresh", usedPercent: 20, observedAt: now),
        ], checkedAt: old)
        let result = pooledUsageAccounts([.init(id: "e", label: "E", enabled: true, connected: true, limits: [account])], now: now)
        #expect(try #require(result.first).windows.map(\.id) == ["exhausted", "fresh"])
    }

    @Test func newestDuplicateWinsAcrossEnvironments() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        let older = UsageLimitAccount(id: "a", provider: .codex, name: "Older", windows: [
            .init(id: "week", label: "Week", usedPercent: 10),
        ], checkedAt: now.addingTimeInterval(-60))
        let newer = UsageLimitAccount(id: "a", provider: .codex, name: "Newer", windows: [
            .init(id: "week", label: "Week", usedPercent: 70),
        ], checkedAt: now)
        let result = pooledUsageAccounts([
            .init(id: "one", label: "One", enabled: true, connected: true, limits: [older]),
            .init(id: "two", label: "Two", enabled: true, connected: true, limits: [newer]),
        ], now: now)
        #expect(result.count == 1)
        #expect(try #require(result.first).windows.first?.usedPercent == 70)
    }
}
