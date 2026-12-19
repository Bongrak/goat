import Foundation

/// New-thread, projects-manager, and fleet forwarding through `BootstrapCutoverGate` (P11N-02).
extension CutoverGatedGoatCoreClient {
    public func loadNewTaskContext() async throws -> NewTaskContextSnapshot {
        try await ensureCutoverAllowed(operation: "loading new thread context")
        return try await underlying.loadNewTaskContext()
    }

    public func openScratchLocation(environmentId: String) async throws -> NewTaskStartLocation {
        try await ensureCutoverAllowed(operation: "opening a scratch folder")
        return try await underlying.openScratchLocation(environmentId: environmentId)
    }

    public func loadNewTaskBranches(
        environmentId: String,
        cwd: String,
        query: String,
        refKind: NewTaskRefKind,
        cursor: Int?,
        refresh: Bool
    ) async throws -> NewTaskBranchPage {
        try await ensureCutoverAllowed(operation: "loading branches")
        return try await underlying.loadNewTaskBranches(
            environmentId: environmentId,
            cwd: cwd,
            query: query,
            refKind: refKind,
            cursor: cursor,
            refresh: refresh
        )
    }

    public func switchNewTaskBranch(environmentId: String, cwd: String, refName: String) async throws -> String? {
        try await ensureCutoverAllowed(operation: "switching branch")
        return try await underlying.switchNewTaskBranch(environmentId: environmentId, cwd: cwd, refName: refName)
    }

    public func enqueueNewThread(_ request: NewTaskEnqueueRequest) async throws -> GoatThreadRef {
        try await ensureCutoverAllowed(operation: "starting a new thread")
        return try await underlying.enqueueNewThread(request)
    }

    public func newThreadEnqueueStatus(messageId: String) async throws -> GoatThreadRef? {
        try await ensureCutoverAllowed(operation: "checking queued thread status")
        return try await underlying.newThreadEnqueueStatus(messageId: messageId)
    }

    public var projectsManagerClient: (any ProjectsManagerClient)? {
        guard let inner = underlying.projectsManagerClient else { return nil }
        return CutoverGatedProjectsManagerClient(underlying: inner, gate: self)
    }
}

extension CutoverGatedGoatCoreClient: GoatCoreNewTaskFleetClient {
    public func fleetTarget(environmentId: String) -> NewTaskFleetTarget? {
        (underlying as? any GoatCoreNewTaskFleetClient)?.fleetTarget(environmentId: environmentId)
    }

    public func uploadDraftAttachment(
        transportEnvironmentId: String,
        attachment: ComposerAttachmentItem,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> NewTaskUploadedAttachment {
        try await ensureCutoverAllowed(operation: "uploading draft attachment")
        guard let fleet = underlying as? any GoatCoreNewTaskFleetClient else {
            throw GoatCoreError.coreBindingNotAttached(operation: "uploadDraftAttachment")
        }
        return try await fleet.uploadDraftAttachment(
            transportEnvironmentId: transportEnvironmentId,
            attachment: attachment,
            progress: progress
        )
    }

    public func startFleetThread(_ request: NewTaskFleetStartRequest) async throws -> GoatThreadRef {
        try await ensureCutoverAllowed(operation: "starting a fleet thread")
        guard let fleet = underlying as? any GoatCoreNewTaskFleetClient else {
            throw GoatCoreError.coreBindingNotAttached(operation: "startFleetThread")
        }
        return try await fleet.startFleetThread(request)
    }

    public func openFleetMachine(environmentId: String) async throws -> [NewTaskProjectOption] {
        try await ensureCutoverAllowed(operation: "opening a fleet machine")
        guard let fleet = underlying as? any GoatCoreNewTaskFleetClient else {
            throw GoatCoreError.coreBindingNotAttached(operation: "openFleetMachine")
        }
        return try await fleet.openFleetMachine(environmentId: environmentId)
    }
}

private final class CutoverGatedProjectsManagerClient: ProjectsManagerClient, Sendable {
    private let underlying: any ProjectsManagerClient
    private let gate: CutoverGatedGoatCoreClient

    init(underlying: any ProjectsManagerClient, gate: CutoverGatedGoatCoreClient) {
        self.underlying = underlying
        self.gate = gate
    }

    func loadProjects() async throws -> [ManagedProjectGroup] {
        try await gate.ensureCutoverAllowed(operation: "loading projects")
        return try await underlying.loadProjects()
    }

    func loadEnvironments() async throws -> [AddProjectEnvironment] {
        try await gate.ensureCutoverAllowed(operation: "loading project environments")
        return try await underlying.loadEnvironments()
    }

    func setPinned(groupID: String, pinned: Bool) async throws {
        try await gate.ensureCutoverAllowed(operation: "pinning project")
        try await underlying.setPinned(groupID: groupID, pinned: pinned)
    }

    func setArchived(groupID: String, archived: Bool) async throws {
        try await gate.ensureCutoverAllowed(operation: "archiving project")
        try await underlying.setArchived(groupID: groupID, archived: archived)
    }

    func rename(groupID: String, title: String) async throws {
        try await gate.ensureCutoverAllowed(operation: "renaming project")
        try await underlying.rename(groupID: groupID, title: title)
    }

    func remove(groupID: String) async throws {
        try await gate.ensureCutoverAllowed(operation: "removing project")
        try await underlying.remove(groupID: groupID)
    }

    func removeMembers(groupID: String, members: [ManagedProjectMember]) async throws {
        try await gate.ensureCutoverAllowed(operation: "removing project members")
        try await underlying.removeMembers(groupID: groupID, members: members)
    }

    func setThreadEnvMode(groupID: String, mode: ProjectThreadEnvMode) async throws {
        try await gate.ensureCutoverAllowed(operation: "updating project thread environment mode")
        try await underlying.setThreadEnvMode(groupID: groupID, mode: mode)
    }

    func setSubmoduleMode(groupID: String, mode: ProjectWorktreeSubmoduleMode) async throws {
        try await gate.ensureCutoverAllowed(operation: "updating project submodule mode")
        try await underlying.setSubmoduleMode(groupID: groupID, mode: mode)
    }

    func addLocalProject(environmentID: String, path: String) async throws -> ManagedProjectGroup {
        try await gate.ensureCutoverAllowed(operation: "adding a local project")
        return try await underlying.addLocalProject(environmentID: environmentID, path: path)
    }

    func createNewProject(environmentID: String, name: String) async throws -> NewProjectCreation {
        try await gate.ensureCutoverAllowed(operation: "creating a project")
        return try await underlying.createNewProject(environmentID: environmentID, name: name)
    }

    func publishRepository(environmentID: String, cwd: String, providerID: String, repository: String) async throws {
        try await gate.ensureCutoverAllowed(operation: "publishing a repository")
        try await underlying.publishRepository(
            environmentID: environmentID,
            cwd: cwd,
            providerID: providerID,
            repository: repository
        )
    }

    func waitForProject(environmentID: String, projectID: String, timeoutMs: Int) async -> ManagedProjectGroup? {
        guard (try? await gate.ensureCutoverAllowed(operation: "waiting for project")) != nil else {
            return nil
        }
        return await underlying.waitForProject(environmentID: environmentID, projectID: projectID, timeoutMs: timeoutMs)
    }

    func startProjectClone(
        environmentID: String,
        projectID: String,
        title: String,
        remoteURL: String,
        destinationPath: String
    ) async throws -> String {
        try await gate.ensureCutoverAllowed(operation: "cloning a project")
        return try await underlying.startProjectClone(
            environmentID: environmentID,
            projectID: projectID,
            title: title,
            remoteURL: remoteURL,
            destinationPath: destinationPath
        )
    }

    func lookupRepository(environmentID: String, providerID: String, query: String) async throws -> AddProjectRepositoryRef {
        try await gate.ensureCutoverAllowed(operation: "looking up a repository")
        return try await underlying.lookupRepository(environmentID: environmentID, providerID: providerID, query: query)
    }

    func cloneRepository(environmentID: String, remoteURL: String, destinationPath: String) async throws -> ManagedProjectGroup {
        try await gate.ensureCutoverAllowed(operation: "cloning a repository")
        return try await underlying.cloneRepository(
            environmentID: environmentID,
            remoteURL: remoteURL,
            destinationPath: destinationPath
        )
    }
}
