import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

@MainActor
final class S8cPass11ParityTests: XCTestCase {
    private func extractThreadChromeDestinations(from value: Any, depth: Int = 0) -> ThreadChromeDestinations? {
        guard depth < 12 else { return nil }
        if let destinations = value as? ThreadChromeDestinations {
            return destinations
        }
        let mirror = Mirror(reflecting: value)
        for child in mirror.children {
            if let found = extractThreadChromeDestinations(from: child.value, depth: depth + 1) {
                return found
            }
        }
        return nil
    }

    /// P11N-01: After `GoatAppDestinations.register`, existing threads must keep `workspace.threadChromeDestinations(for:)`
    /// (Git pull, Git quick action, View PR, and iPad Files inspector).
    func testP11N01ExistingThreadKeepsWorkspaceThreadChromeDestinations() throws {
        let navigator = GoatNavigator(
            registry: GoatDestinationRegistry(),
            effects: GoatNavigatorEffects(dismissKeyboard: {}, selectionHaptic: {}),
            onUnregisteredRoute: { route in XCTFail("Unregistered route \(route.name.rawValue)") }
        )
        navigator.usesColumns = true
        let suite = "S8cPass11ParityTests.p11n01.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let workspace = WorkspaceViewModel(
            client: PreviewGoatCoreClient(),
            identity: .preview,
            navigator: navigator,
            fleetUI: FleetUIStore(defaults: UserDefaults(suiteName: suite)!)
        )
        workspace.inspectorViewportWidth = 1024
        GoatAppDestinations.register(into: navigator.registry, workspace: workspace)

        let ref = GoatThreadRef(environmentId: "mac-studio", threadId: "thr-keychain")
        _ = navigator.selectDetail(.thread(.existing(ref)))

        let expected = workspace.threadChromeDestinations(for: ref)
        XCTAssertNotNil(expected.pullBranch)
        XCTAssertNotNil(expected.runGitAction)
        XCTAssertNotNil(expected.openChangeRequestInProject)
        XCTAssertNotNil(expected.openFiles)

        let built = try XCTUnwrap(navigator.registry.view(for: .thread(.existing(ref))))
        let actual = try XCTUnwrap(extractThreadChromeDestinations(from: built))
        XCTAssertNotNil(actual.pullBranch, "P11N-01: existing thread must offer Git pull")
        XCTAssertNotNil(actual.runGitAction, "P11N-01: existing thread must offer Git quick action")
        XCTAssertNotNil(actual.openChangeRequestInProject, "P11N-01: existing thread must offer View PR")
        XCTAssertEqual(actual.available, expected.available)

        actual.perform(.openFiles)
        XCTAssertTrue(workspace.isFilesInspectorPresented, "P11N-01: Files must open the iPad inspector when supported")
        XCTAssertEqual(navigator.path, [.thread(.existing(ref))], "P11N-01: Files must not push .threadFiles when inspector is supported")
    }

    /// P11N-03: Threads empty-state `newThread` and thread chrome `startNewTask` must call `workspace.startNewTask()`
    /// gated on `workspace.canStartNewTask`, honoring `.newTaskProject` and iPad `selectDetail`.
    func testP11N03ThreadsAndThreadChromeStartNewTaskUseWorkspaceStartNewTask() throws {
        let navigator = GoatNavigator(
            registry: GoatDestinationRegistry(),
            effects: GoatNavigatorEffects(dismissKeyboard: {}, selectionHaptic: {}),
            onUnregisteredRoute: { route in XCTFail("Unregistered route \(route.name.rawValue)") }
        )
        navigator.usesColumns = true
        let suite = "S8cPass11ParityTests.p11n03.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let workspace = WorkspaceViewModel(
            client: PreviewGoatCoreClient(),
            identity: .preview,
            navigator: navigator,
            fleetUI: FleetUIStore(defaults: UserDefaults(suiteName: suite)!)
        )
        let ref = GoatThreadRef(environmentId: "mac-studio", threadId: "thr-keychain")
        // Register `.thread` (including drafts) without `.newTaskProject` and with `newTaskDestination == nil`:
        // `canStartNewTask` is false, so neither entry point may be offered.
        navigator.registry.register(.thread) { _ in Text("thread") }
        XCTAssertFalse(workspace.canStartNewTask)
        XCTAssertNil(
            ThreadsTabDestinations.workspaceDefaults(workspace).newThread,
            "P11N-03: Threads empty-state newThread must be gated on workspace.canStartNewTask"
        )
        XCTAssertNil(
            workspace.threadChromeDestinations(for: ref).startNewTask,
            "P11N-03: Thread chrome startNewTask must be gated on workspace.canStartNewTask"
        )

        // Now register `.newTaskProject` and configure `newTaskDestination` to pick `.newTaskProject`.
        navigator.registry.register(.newTaskProject) { _ in Text("choose project") }
        workspace.newTaskDestination = { .newTaskProject(defaultMachine: true) }
        XCTAssertTrue(workspace.canStartNewTask)

        try XCTUnwrap(ThreadsTabDestinations.workspaceDefaults(workspace).newThread)()
        XCTAssertEqual(
            navigator.path.last,
            .newTaskProject(defaultMachine: true),
            "P11N-03: Threads empty-state newThread must open .newTaskProject when newTaskDestination returns it"
        )

        _ = navigator.selectDetail(.thread(.existing(ref)))
        workspace.threadChromeDestinations(for: ref).perform(.startNewTask)
        XCTAssertEqual(
            navigator.path.last,
            .newTaskProject(defaultMachine: true),
            "P11N-03: Thread chrome startNewTask must open .newTaskProject when newTaskDestination returns it"
        )

        // On iPad, when `newTaskDestination` returns a draft, empty-state newThread must use `selectDetail`
        // (replacing the existing thread detail instead of stacking on top of it).
        let targetDraft = GoatRoute.thread(.draft(GoatThreadDraft(requestId: "p11n03", environmentId: "mac-studio", projectId: "proj-goat", defaultMachine: true)))
        workspace.newTaskDestination = { targetDraft }
        _ = navigator.selectDetail(.thread(.existing(ref)))
        try XCTUnwrap(ThreadsTabDestinations.workspaceDefaults(workspace).newThread)()
        XCTAssertEqual(
            navigator.path,
            [targetDraft],
            "P11N-03: Threads empty-state newThread must use workspace.startNewTask() (selectDetail on iPad)"
        )
    }
}
