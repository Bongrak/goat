import Foundation
import Observation

@Observable
@MainActor
public final class ProjectsManagerViewModel {
    public let client: any ProjectsManagerClient
    public let now: @Sendable () -> Int64

    public private(set) var projects: [ManagedProjectGroup] = []
    public private(set) var environments: [AddProjectEnvironment] = []
    public var selectedEnvironmentID: String?
    public private(set) var alert: UserVisibleAlert?
    public private(set) var pathError: String?
    public private(set) var removalConfirmation: ProjectRemovalConfirmation?
    public private(set) var removalPending = false
    public private(set) var removalPresentationCount = 0
    /// One provider lookup at a time (RN AddProjectScreen.tsx:452-458, `pendingLookup`).
    public internal(set) var isLookingUpRepository = false

    private var generation: UInt64 = 0
    private var removalMembers: [ManagedProjectMember]?

    public init(
        client: any ProjectsManagerClient,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.client = client
        self.now = now
    }

    public func refresh() async {
        generation &+= 1
        let token = generation
        do {
            let loadedProjects = try await client.loadProjects()
            let loadedEnvironments = try await client.loadEnvironments()
            guard token == generation else { return }
            projects = loadedProjects
            environments = loadedEnvironments
            if selectedEnvironmentID == nil {
                selectedEnvironmentID = loadedEnvironments.first?.id
            }
        } catch {
            guard token == generation else { return }
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdate, message: visible(error))
        }
    }

    public func dismissAlert() { alert = nil }

    public func requestRemoval(
        groupID: String,
        threads: [ProjectRemovalThread],
        unloadedThreadCount: ProjectUnloadedThreadCount = .known(0)
    ) {
        guard let group = projects.first(where: { $0.id == groupID }) else { return }
        if !group.canOperate {
            alert = UserVisibleAlert(
                title: ProjectCopy.failedToRemove,
                message: ProjectCopy.cannotChangeProjects(in: environmentName(for: group))
            )
            return
        }
        guard !removalPending else { return }
        removalPending = true
        let plan = planProjectRemoval(
            members: group.members,
            groupMemberCount: group.groupMemberCount,
            hasOtherMembers: group.hasOtherMembers,
            displayName: group.displayName,
            threads: threads,
            unloadedThreadCount: unloadedThreadCount
        )
        let title = projectRemovalConfirmTitle(plan.targetKind)
        removalConfirmation = ProjectRemovalConfirmation(
            groupID: groupID,
            title: title,
            message: plan.confirmationMessage,
            confirmButton: title
        )
        removalPresentationCount += 1
    }

    public func cancelRemoval() {
        guard removalPending else { return }
        finishRemoval()
    }

    // RN: SettingsProjectOverviewRouteScreen.tsx:242-264, 427-432.
    public func requestCheckoutRemoval(groupID: String, member: ManagedProjectMember, threads: [ProjectRemovalThread], unloadedThreadCount: ProjectUnloadedThreadCount = .known(0)) {
        guard !removalPending, let group = projects.first(where: { $0.id == groupID }), group.members.contains(member) else { return }
        guard group.canOperate else {
            alert = UserVisibleAlert(title: ProjectCopy.failedToRemove, message: ProjectCopy.cannotChangeProjects(in: member.environmentLabel ?? ProjectCopy.thisEnvironment))
            return
        }
        let plan = planProjectRemoval(members: [member], groupMemberCount: group.groupMemberCount, hasOtherMembers: group.hasOtherMembers, displayName: group.displayName, threads: threads, unloadedThreadCount: unloadedThreadCount)
        let title = projectRemovalConfirmTitle(plan.targetKind)
        removalMembers = [member]
        removalPending = true
        removalConfirmation = ProjectRemovalConfirmation(groupID: groupID, title: title, message: plan.confirmationMessage, confirmButton: title)
        removalPresentationCount += 1
    }

    public func confirmRemoval() async {
        guard removalPending, let confirmation = removalConfirmation else { return }
        guard let group = projects.first(where: { $0.id == confirmation.groupID }), group.canOperate else {
            let name = projects.first(where: { $0.id == confirmation.groupID }).map(environmentName) ?? ProjectCopy.thisEnvironment
            alert = UserVisibleAlert(title: ProjectCopy.failedToRemove, message: ProjectCopy.cannotChangeProjects(in: name))
            finishRemoval()
            return
        }
        do {
            if let members = removalMembers {
                try await client.removeMembers(groupID: confirmation.groupID, members: members)
                if let index = projects.firstIndex(where: { $0.id == confirmation.groupID }) {
                    let ids = Set(members.map(\.id))
                    projects[index].members.removeAll { ids.contains($0.id) }
                    projects[index].groupMemberCount -= members.count
                    if projects[index].members.isEmpty { projects.remove(at: index) }
                }
            } else {
                try await client.remove(groupID: confirmation.groupID)
                projects.removeAll { $0.id == confirmation.groupID }
            }
        } catch {
            alert = UserVisibleAlert(title: ProjectCopy.failedToRemoveTitle(group.displayName), message: visible(error))
        }
        finishRemoval()
    }

    public func setPinned(groupID: String, pinned: Bool) async {
        guard let group = projects.first(where: { $0.id == groupID }) else { return }
        if !group.canOrganize || group.isOrganizeOffline { return }
        if !group.canOperate {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdate, message: ProjectCopy.cannotChangeIt)
            return
        }
        do {
            try await client.setPinned(groupID: groupID, pinned: pinned)
            if let index = projects.firstIndex(where: { $0.id == groupID }) {
                projects[index].isPinned = pinned
            }
        } catch {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdateTitle(group.displayName), message: visible(error))
        }
    }

    public func setArchived(groupID: String, archived: Bool) async {
        guard let group = projects.first(where: { $0.id == groupID }) else { return }
        if !group.canOrganize || group.isOrganizeOffline { return }
        if !group.canOperate {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdate, message: ProjectCopy.cannotChangeIt)
            return
        }
        do {
            try await client.setArchived(groupID: groupID, archived: archived)
            if let index = projects.firstIndex(where: { $0.id == groupID }) {
                projects[index].isArchived = archived
            }
        } catch {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdateTitle(group.displayName), message: visible(error))
        }
    }

    public func rename(groupID: String, title: String) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let group = projects.first(where: { $0.id == groupID }), !trimmed.isEmpty, trimmed != group.displayName else { return }
        guard group.canOperate else {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdate, message: ProjectCopy.cannotChangeIt)
            return
        }
        do {
            try await client.rename(groupID: groupID, title: trimmed)
            if let index = projects.firstIndex(where: { $0.id == groupID }) {
                projects[index].displayName = trimmed
            }
        } catch {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdateTitle(group.displayName), message: visible(error))
        }
    }

    public func setThreadEnvMode(groupID: String, mode: ProjectThreadEnvMode) async {
        guard let group = projects.first(where: { $0.id == groupID }), group.canOperate else { return }
        let effective = effectiveProjectThreadEnvMode(mode, isScratch: group.isScratch)
        do {
            try await client.setThreadEnvMode(groupID: groupID, mode: effective)
            if let index = projects.firstIndex(where: { $0.id == groupID }) {
                projects[index].threadEnvMode = effective
            }
        } catch {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdate, message: visible(error))
        }
    }

    public func setSubmoduleMode(groupID: String, mode: ProjectWorktreeSubmoduleMode) async {
        guard let group = projects.first(where: { $0.id == groupID }), group.canOperate else { return }
        do {
            try await client.setSubmoduleMode(groupID: groupID, mode: mode)
            if let index = projects.firstIndex(where: { $0.id == groupID }) {
                projects[index].submoduleMode = mode
            }
        } catch {
            alert = UserVisibleAlert(title: ProjectCopy.failedToUpdate, message: visible(error))
        }
    }

    public func addLocalProject(environmentID: String, rawPath: String) async {
        guard let environment = environments.first(where: { $0.id == environmentID }) else {
            alert = UserVisibleAlert(title: ProjectCopy.projectNotAdded, message: ProjectCopy.notAddedBody(workspaceRoot: rawPath))
            return
        }
        switch resolveAddProjectPath(rawPath, isWindowsHost: environment.isWindows, activeProjectRoot: environment.activeProjectRoot) {
        case .invalid(let message):
            pathError = message
            return
        case .valid(let path):
            pathError = nil
            if !environment.isConnected || !environment.canOperate {
                alert = UserVisibleAlert(title: ProjectCopy.projectNotAdded, message: ProjectCopy.notAddedBody(workspaceRoot: path))
                return
            }
            if await openExisting(environmentID: environmentID, path: path, cloneCanonicalKey: nil) { return }
            do {
                let created = try await client.addLocalProject(environmentID: environmentID, path: path)
                projects.insert(created, at: 0)
            } catch {
                alert = UserVisibleAlert(title: ProjectCopy.projectNotAdded, message: visible(error))
            }
        }
    }

    public func createNewProject(environmentID: String, name: String) async {
        guard let environment = environments.first(where: { $0.id == environmentID }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = environment.newProjectsRoot ?? ""
        let workspace = root.isEmpty ? trimmed : root + "/" + trimmed
        if !environment.isConnected || !environment.canOperate {
            alert = UserVisibleAlert(title: ProjectCopy.projectNotAdded, message: ProjectCopy.notAddedBody(workspaceRoot: workspace))
            return
        }
        do {
            let created = try await client.createNewProject(environmentID: environmentID, name: trimmed)
            projects.insert(created, at: 0)
        } catch {
            alert = UserVisibleAlert(title: ProjectCopy.projectNotAdded, message: visible(error))
        }
    }

    public func cloneRepository(environmentID: String, remoteURL: String, destinationPath: String, repositoryCanonicalKey: String?) async {
        guard let environment = environments.first(where: { $0.id == environmentID }) else { return }
        let canClone = environment.isConnected && !environment.isPenSocket && environment.canWriteSourceControl && environment.canOperate
        guard canClone else { return }
        switch resolveAddProjectPath(destinationPath, isWindowsHost: environment.isWindows, activeProjectRoot: nil) {
        case .invalid(let message):
            pathError = message
            return
        case .valid(let path):
            pathError = nil
            if await openExisting(environmentID: environmentID, path: path, cloneCanonicalKey: repositoryCanonicalKey) { return }
            do {
                // RN: apps/mobile/src/features/projects/AddProjectScreen.tsx:1148-1153
                let created = try await client.cloneRepository(environmentID: environmentID, remoteURL: remoteURL, destinationPath: path)
                projects.insert(created, at: 0)
            } catch {
                alert = UserVisibleAlert(title: ProjectCopy.projectNotAdded, message: visible(error))
            }
        }
    }

    private func openExisting(environmentID: String, path: String, cloneCanonicalKey: String?) async -> Bool {
        let needle = normalizeProjectPathForComparison(path)
        guard let match = projects.compactMap({ group -> (ManagedProjectGroup, ManagedProjectMember)? in
            guard let member = group.members.first(where: {
                $0.environmentId == environmentID && normalizeProjectPathForComparison($0.workspaceRoot) == needle
            }) else { return nil }
            return (group, member)
        }).first else { return false }
        if let cloneCanonicalKey, match.1.repositoryCanonicalKey != cloneCanonicalKey {
            return false
        }
        var unarchived = !match.0.isArchived
        if match.0.isArchived {
            do {
                try await client.setArchived(groupID: match.0.id, archived: false)
                if let index = projects.firstIndex(where: { $0.id == match.0.id }) {
                    projects[index].isArchived = false
                }
                unarchived = true
            } catch {
                unarchived = false
            }
        }
        let body = unarchived ? match.1.title : ProjectCopy.stillArchived(match.1.title)
        alert = UserVisibleAlert(title: ProjectCopy.projectAlreadyExists, message: body)
        return true
    }

    private func finishRemoval() {
        removalMembers = nil
        removalPending = false
        removalConfirmation = nil
    }

    private func environmentName(for group: ManagedProjectGroup) -> String {
        group.members.first?.environmentLabel ?? ProjectCopy.thisEnvironment
    }

    private func visible(_ error: any Error) -> String {
        if let localized = error as? any LocalizedError, let text = localized.errorDescription, !text.isEmpty {
            return text
        }
        let text = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? ProjectCopy.genericError : text
    }
}
