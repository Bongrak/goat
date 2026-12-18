import Foundation
import Observation

/// Presentation ViewModel for the M4-C Bot & Fleet Control surface supporting pause/resume
/// toggles on bots & scheduled routines, explicit confirmations for high-impact Run Now and
/// active-agent drain actions, and the "Only my agents" fleet filter.
@Observable
@MainActor
public final class FleetControlViewModel {
    public let service: any FleetControlServiceProtocol

    public var onlyMyAgents: Bool = false
    public var statusFilter: FleetStatusFilterOption = .all
    public var searchQuery: String = ""
    public var pendingConfirmation: PendingFleetConfirmation?

    public private(set) var loadState: FleetControlLoadState = .idle
    public private(set) var busyItemID: String?
    public private(set) var statusBannerMessage: String?
    public private(set) var actionErrorMessage: String?

    private var loadGeneration: UInt64 = 0

    public init(service: any FleetControlServiceProtocol) {
        self.service = service
    }

    public var snapshot: FleetControlSnapshot? {
        if case .loaded(let snap) = loadState { return snap }
        return nil
    }

    public var filteredAgents: [FleetAgentItem] {
        guard let agents = snapshot?.agents else { return [] }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return agents.filter { agent in
            if onlyMyAgents && !agent.isMyAgent { return false }
            let matchesStatus: Bool
            switch statusFilter {
            case .all:
                matchesStatus = true
            case .running:
                matchesStatus = agent.status == .running
            case .paused:
                matchesStatus = agent.status == .paused
            case .attention:
                matchesStatus = agent.status == .needsAttention
            }
            guard matchesStatus else { return false }
            guard !query.isEmpty else { return true }
            return agent.name.lowercased().contains(query)
                || agent.roleSummary.lowercased().contains(query)
                || agent.machineName.lowercased().contains(query)
        }
    }

    public var filteredRoutines: [ScheduledRoutineItem] {
        guard let routines = snapshot?.routines else { return [] }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return routines.filter { routine in
            if onlyMyAgents && !routine.isMyAgent { return false }
            let matchesStatus: Bool
            switch statusFilter {
            case .all:
                matchesStatus = true
            case .running:
                matchesStatus = routine.status == .active
            case .paused:
                matchesStatus = routine.status == .paused
            case .attention:
                matchesStatus = routine.status == .failed
            }
            guard matchesStatus else { return false }
            guard !query.isEmpty else { return true }
            return routine.name.lowercased().contains(query)
                || routine.botName.lowercased().contains(query)
                || routine.machineName.lowercased().contains(query)
        }
    }

    public func load(preserveBanner: Bool = false) async {
        loadGeneration &+= 1
        let gen = loadGeneration
        loadState = .loading
        actionErrorMessage = nil
        if !preserveBanner {
            statusBannerMessage = nil
        }
        do {
            let loaded = try await service.loadFleetSnapshot()
            guard gen == loadGeneration else { return }
            loadState = .loaded(loaded)
        } catch {
            guard gen == loadGeneration else { return }
            loadState = .failed(error.localizedDescription)
        }
    }

    public func toggleOnlyMyAgents() {
        onlyMyAgents.toggle()
    }

    public func resetFilters() {
        onlyMyAgents = false
        statusFilter = .all
        searchQuery = ""
    }

    public func cancelConfirmation() {
        pendingConfirmation = nil
    }

    /// Stages explicit confirmation before draining an active running agent.
    public func requestDrainAgentConfirmation(agentID: String) {
        guard busyItemID == nil,
              let agent = snapshot?.agents.first(where: { $0.id == agentID }),
              !agent.isPaused else { return }
        actionErrorMessage = nil
        pendingConfirmation = .drainAgent(
            agentID: agent.id,
            name: agent.name,
            machineName: agent.machineName,
            activeRunsCount: agent.activeRunsCount
        )
    }

    /// Toggles agent pause/resume state (used directly for one-tap Resume reverse state and idle agents).
    public func toggleAgentPaused(agentID: String) async {
        guard busyItemID == nil,
              let agent = snapshot?.agents.first(where: { $0.id == agentID }) else { return }
        await setAgentPaused(agentID: agentID, name: agent.name, paused: !agent.isPaused)
    }

    private func setAgentPaused(agentID: String, name: String, paused: Bool) async {
        guard busyItemID == nil else { return }
        busyItemID = agentID
        actionErrorMessage = nil
        loadGeneration &+= 1
        defer { busyItemID = nil }
        do {
            let updated = try await service.setAgentPaused(agentID: agentID, paused: paused)
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = paused
                ? "Paused \(name). Resume anytime."
                : "Resumed \(name)."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    public func toggleRoutinePaused(routineID: String) async {
        guard busyItemID == nil,
              let routine = snapshot?.routines.first(where: { $0.id == routineID }) else { return }
        busyItemID = routineID
        actionErrorMessage = nil
        loadGeneration &+= 1
        defer { busyItemID = nil }
        let nextPaused = !routine.isPaused
        do {
            let updated = try await service.setRoutinePaused(routineID: routineID, paused: nextPaused)
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = nextPaused
                ? "Paused schedule \(routine.name)."
                : "Resumed schedule \(routine.name)."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    /// Stages explicit confirmation before triggering an immediate routine run.
    /// Fails closed immediately if the routine is paused rather than showing a misleading dialog.
    public func requestTriggerRoutineNowConfirmation(routineID: String) {
        guard busyItemID == nil,
              let routine = snapshot?.routines.first(where: { $0.id == routineID }) else { return }
        if routine.isPaused {
            pendingConfirmation = nil
            actionErrorMessage = "Resume \(routine.name) before triggering an immediate run."
            return
        }
        actionErrorMessage = nil
        pendingConfirmation = .triggerRoutineNow(
            routineID: routine.id,
            name: routine.name,
            botName: routine.botName,
            machineName: routine.machineName
        )
    }

    /// High-impact immediate run now requires confirmation; calling this stages confirmation
    /// rather than firing unconfirmed.
    public func triggerRoutineNow(routineID: String) async {
        requestTriggerRoutineNowConfirmation(routineID: routineID)
    }

    /// Executes a confirmed high-impact Fleet action (`Run Now` or `Drain`), surviving SwiftUI
    /// `.confirmationDialog` dismissal races via the explicitly captured confirmation value.
    public func confirmPendingAction(_ confirmation: PendingFleetConfirmation? = nil) async {
        guard let pending = confirmation ?? pendingConfirmation, busyItemID == nil else { return }
        pendingConfirmation = nil
        switch pending {
        case .triggerRoutineNow(let routineID, let name, _, _):
            await executeTriggerRoutineNow(routineID: routineID, name: name)
        case .drainAgent(let agentID, let name, _, _):
            await setAgentPaused(agentID: agentID, name: name, paused: true)
        }
    }

    /// Executes a confirmed routine Run Now action.
    public func confirmTriggerRoutineNow(_ confirmation: PendingFleetConfirmation? = nil) async {
        guard let pending = confirmation ?? pendingConfirmation, busyItemID == nil else { return }
        pendingConfirmation = nil
        guard case .triggerRoutineNow(let routineID, let name, _, _) = pending else { return }
        await executeTriggerRoutineNow(routineID: routineID, name: name)
    }

    private func executeTriggerRoutineNow(routineID: String, name: String) async {
        busyItemID = routineID
        actionErrorMessage = nil
        loadGeneration &+= 1
        defer { busyItemID = nil }
        do {
            let updated = try await service.triggerRoutineNow(routineID: routineID)
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = "Triggered \(name) now."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }
}
