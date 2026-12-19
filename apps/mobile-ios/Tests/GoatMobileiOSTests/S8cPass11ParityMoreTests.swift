import Foundation
import XCTest
@testable import GoatMobileiOSCore

@MainActor
final class S8cPass11ParityMoreTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("s8c-pass11-more-\(UUID().uuidString)")

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore(_ name: String = "drafts.json") -> NewTaskDraftStore {
        NewTaskDraftStore(fileURL: directory.appendingPathComponent(name), scheduler: { _, work in work() })
    }

    /// P11N-13: `NewTaskDraftScreen` waits while initial `loadContext()` is in flight instead of flashing
    /// `noModelStateView`, and Preview enables `supportsAttachmentImport`.
    func testP11N13InitialContextWaitAndPreviewAttachmentImport() async {
        let client = PreviewGoatCoreClient()
        XCTAssertTrue(
            client.newTaskContext.supportsAttachmentImport,
            "P11N-13: PreviewNewTaskBacking.sampleContext must enable supportsAttachmentImport"
        )

        let gate = AsyncLoadGate()
        client.setProjectsManagerClient(SuspendingProjectsManagerClient(gate: gate))
        let flow = NewTaskFlowStore(client: client, store: makeStore("p11n13.json"))
        let draftId = flow.activate(
            GoatThreadDraft(requestId: "p11n13", environmentId: "mac-studio", projectId: "proj-goat")
        )
        let vm = NewTaskDraftViewModel(draftId: draftId, flow: flow, onOpenThread: { _ in })

        let loadTask = Task { await flow.loadContext() }
        await gate.waitUntilEntered()

        XCTAssertNil(flow.context)
        XCTAssertTrue(flow.isLoadingContext)
        XCTAssertTrue(
            vm.isWaitingForInitialContext,
            "P11N-13: draft must wait while flow.context == nil && flow.isLoadingContext instead of flashing noModelStateView"
        )

        gate.release()
        await loadTask.value

        XCTAssertNotNil(flow.context)
        XCTAssertFalse(vm.isWaitingForInitialContext)
        XCTAssertTrue(vm.supportsAttachmentImport)
    }
}

private final class AsyncLoadGate: @unchecked Sendable {
    private let lock = NSLock()
    private var entered = false
    private var released = false
    private var enterWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func enterAndWait() async {
        let enterContinuation = lock.withLock { () -> CheckedContinuation<Void, Never>? in
            entered = true
            let w = enterWaiter
            enterWaiter = nil
            return w
        }
        enterContinuation?.resume()
        await withCheckedContinuation { continuation in
            let alreadyReleased = lock.withLock { () -> Bool in
                if released { return true }
                releaseWaiter = continuation
                return false
            }
            if alreadyReleased { continuation.resume() }
        }
    }

    func waitUntilEntered() async {
        await withCheckedContinuation { continuation in
            let alreadyEntered = lock.withLock { () -> Bool in
                if entered { return true }
                enterWaiter = continuation
                return false
            }
            if alreadyEntered { continuation.resume() }
        }
    }

    func release() {
        let waiter = lock.withLock { () -> CheckedContinuation<Void, Never>? in
            released = true
            let w = releaseWaiter
            releaseWaiter = nil
            return w
        }
        waiter?.resume()
    }
}

private final class SuspendingProjectsManagerClient: ProjectsManagerClient, Sendable {
    private let inner = PreviewProjectsManagerClient(projects: [], environments: [])
    private let gate: AsyncLoadGate

    init(gate: AsyncLoadGate) {
        self.gate = gate
    }

    func loadProjects() async throws -> [ManagedProjectGroup] {
        await gate.enterAndWait()
        return []
    }

    func loadEnvironments() async throws -> [AddProjectEnvironment] { try await inner.loadEnvironments() }
    func setPinned(groupID: String, pinned: Bool) async throws { try await inner.setPinned(groupID: groupID, pinned: pinned) }
    func setArchived(groupID: String, archived: Bool) async throws { try await inner.setArchived(groupID: groupID, archived: archived) }
    func rename(groupID: String, title: String) async throws { try await inner.rename(groupID: groupID, title: title) }
    func remove(groupID: String) async throws { try await inner.remove(groupID: groupID) }
    func removeMembers(groupID: String, members: [ManagedProjectMember]) async throws { try await inner.removeMembers(groupID: groupID, members: members) }
    func setThreadEnvMode(groupID: String, mode: ProjectThreadEnvMode) async throws { try await inner.setThreadEnvMode(groupID: groupID, mode: mode) }
    func setSubmoduleMode(groupID: String, mode: ProjectWorktreeSubmoduleMode) async throws { try await inner.setSubmoduleMode(groupID: groupID, mode: mode) }
    func addLocalProject(environmentID: String, path: String) async throws -> ManagedProjectGroup { try await inner.addLocalProject(environmentID: environmentID, path: path) }
    func createNewProject(environmentID: String, name: String) async throws -> NewProjectCreation { try await inner.createNewProject(environmentID: environmentID, name: name) }
    func publishRepository(environmentID: String, cwd: String, providerID: String, repository: String) async throws { try await inner.publishRepository(environmentID: environmentID, cwd: cwd, providerID: providerID, repository: repository) }
    func waitForProject(environmentID: String, projectID: String, timeoutMs: Int) async -> ManagedProjectGroup? { await inner.waitForProject(environmentID: environmentID, projectID: projectID, timeoutMs: timeoutMs) }
    func startProjectClone(environmentID: String, projectID: String, title: String, remoteURL: String, destinationPath: String) async throws -> String { try await inner.startProjectClone(environmentID: environmentID, projectID: projectID, title: title, remoteURL: remoteURL, destinationPath: destinationPath) }
    func lookupRepository(environmentID: String, providerID: String, query: String) async throws -> AddProjectRepositoryRef { try await inner.lookupRepository(environmentID: environmentID, providerID: providerID, query: query) }
    func cloneRepository(environmentID: String, remoteURL: String, destinationPath: String) async throws -> ManagedProjectGroup { try await inner.cloneRepository(environmentID: environmentID, remoteURL: remoteURL, destinationPath: destinationPath) }
}
