import XCTest
@testable import GoatMobileiOSCore

/// Review round 1 P1: `FfiThreadSummary` has no pull requests, so the list loads each listed thread's links through
/// `loadThreadLinkedPullRequests` (a call the client has) and the badge reads those; a failed load shows no badge.
@MainActor
final class ThreadsLinkedPullRequestsTests: XCTestCase {
    private func thread(_ id: String) -> ThreadSummary {
        ThreadSummary(id: id, title: "T", projectName: "", machineName: "", previewText: "", runState: .idle,
                      unreadCount: 0, isPinned: false, machineID: "mac-studio")
    }

    func testTheListLoadsLinkedPullRequestsForItsRows() async {
        let client = PreviewGoatCoreClient()
        let vm = ThreadListFixtures.viewModel()
        await vm.loadLinkedPullRequests(threads: [thread("thr-ios-scaffold"), thread("thr-keychain")], client: client)
        XCTAssertEqual(vm.linkedPullRequests["thr-ios-scaffold"]?.map(\.number), [6528, 6539], "Preview seeds a two-layer stack")
        XCTAssertEqual(vm.linkedPullRequests["thr-keychain"], [], "a thread with no links has none")
        let badge = ThreadRowPullRequest.resolve(for: thread("thr-ios-scaffold"),
                                                 links: vm.linkedPullRequests["thr-ios-scaffold"] ?? [],
                                                 canOpen: { _ in true })
        XCTAssertEqual(badge?.badge.label, "2")
    }

    func testAFailedLoadShowsNoBadge() async {
        let client = PreviewGoatCoreClient()
        client.forcedError = .rpcFailure(message: "offline")
        let vm = ThreadListFixtures.viewModel()
        await vm.loadLinkedPullRequests(threads: [thread("thr-ios-scaffold")], client: client)
        XCTAssertNil(vm.linkedPullRequests["thr-ios-scaffold"])
    }
}
