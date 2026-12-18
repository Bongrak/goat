import Foundation
import Observation

/// Load phase for the RN-parity Settings Suite.
public enum SettingsSuiteLoadState: Sendable, Equatable {
    case idle
    case loading
    case loaded(SettingsSuiteSnapshot)
    case failed(String)
}

/// One-time synchronous authorization token bound to a specific ViewModel instance and single-use nonce,
/// minted exclusively when the user confirms the active `pendingConfirmation` (immune to same-turn
/// SwiftUI dialog dismissal and mathematically non-replayable across calls or ViewModels).
public struct AuthorizedSettingsSuiteConfirmation: Sendable, Equatable {
    public let confirmation: PendingSettingsSuiteConfirmation
    internal let viewModelID: UUID
    internal let nonce: UUID

    internal init(confirmation: PendingSettingsSuiteConfirmation, viewModelID: UUID, nonce: UUID) {
        self.confirmation = confirmation
        self.viewModelID = viewModelID
        self.nonce = nonce
    }
}

/// Protocol-backed `@Observable` ViewModel for the Wave 10G Settings Suite.
/// Guarantees fail-closed error banners that preserve the current snapshot,
/// strict destructive confirmations (including typed account deletion), and
/// deterministic route search across all RN Settings categories.
@Observable
@MainActor
public final class SettingsSuiteViewModel {
    public let service: any SettingsSuiteServiceProtocol

    public private(set) var loadState: SettingsSuiteLoadState = .idle
    public var navigationPath: [SettingsSuiteRoute] = []
    public var searchQuery: String = ""
    public var pendingConfirmation: PendingSettingsSuiteConfirmation?
    public var deletionForm = AccountDeletionFormState()
    public var revealAccountID: Bool = false
    public var activeLegalDocument: SettingsLegalDocumentKind?
    public var showsOpenSourceLicenses: Bool = false

    public private(set) var isMutating: Bool = false
    public private(set) var actionErrorMessage: String?
    public private(set) var statusBannerMessage: String?

    private let instanceID = UUID()
    private var pendingAuthorizedNonce: UUID?
    private var loadGeneration: UInt64 = 0
    private var mutationGeneration: UInt64 = 0
    private var activeMutationCount: Int = 0

    public init(service: any SettingsSuiteServiceProtocol = UnconfiguredSettingsSuiteService()) {
        self.service = service
    }

    public var snapshot: SettingsSuiteSnapshot? {
        if case .loaded(let value) = loadState { return value }
        return nil
    }

    public var filteredSections: [SettingsSuiteFilteredSection] {
        SettingsSuiteSearchEngine.filterSections(query: searchQuery)
    }

    public func dismissBanners() {
        actionErrorMessage = nil
        statusBannerMessage = nil
    }

    // MARK: - Loading

    public func load(preserveStatus: Bool = false) async {
        guard !Task.isCancelled else { return }
        loadGeneration &+= 1
        let gen = loadGeneration
        let startedFromUnloaded = snapshot == nil
        if startedFromUnloaded {
            loadState = .loading
        }
        actionErrorMessage = nil
        if !preserveStatus {
            statusBannerMessage = nil
        }

        do {
            let loaded = try await service.loadSnapshot()
            guard !Task.isCancelled, gen == loadGeneration else {
                if startedFromUnloaded, gen == loadGeneration, case .loading = loadState {
                    loadState = .idle
                }
                return
            }
            loadState = .loaded(loaded)
        } catch is CancellationError {
            if startedFromUnloaded, gen == loadGeneration, case .loading = loadState {
                loadState = .idle
            }
            return
        } catch {
            guard !Task.isCancelled, gen == loadGeneration else {
                if startedFromUnloaded, gen == loadGeneration, case .loading = loadState {
                    loadState = .idle
                }
                return
            }
            if snapshot != nil {
                // Fail-closed: preserve currently displayed settings snapshot on refresh error.
                actionErrorMessage = error.localizedDescription
            } else {
                loadState = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: - Appearance & Language

    public func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async {
        await performMutation(status: "Appearance updated to \(mode.rawValue) · \(palette.displayName).") {
            try await self.service.updateAppearance(mode: mode, palette: palette)
        }
    }

    public func setSyncComputerTheme(_ enabled: Bool) async {
        await performMutation(status: enabled ? "Syncing computer theme." : "Using device theme only.") {
            try await self.service.setSyncComputerTheme(enabled)
        }
    }

    public func setFontScale(_ scale: SettingsFontScalePreset) async {
        await performMutation(status: "Text scale set to \(scale.rawValue).") {
            try await self.service.setFontScale(scale)
        }
    }

    public func setLocale(_ locale: SettingsLocaleOption) async {
        await performMutation(status: "Language set to \(locale.nativeDisplayName).") {
            try await self.service.setLocale(locale)
        }
    }

    // MARK: - Navigation, Grouping, Keyboard, Voice, Decision Inbox & Follow-ups

    public func moveNavigationTab(id: String, direction: Int) async {
        await performMutation(status: "Tab order updated.") {
            try await self.service.moveNavigationTab(id: id, direction: direction)
        }
    }

    public func toggleNavigationTabVisibility(id: String) async {
        await performMutation(status: "Tab visibility updated.") {
            try await self.service.toggleNavigationTabVisibility(id: id)
        }
    }

    public func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async {
        await performMutation(status: "Project grouping set to \(mode.rawValue).") {
            try await self.service.setProjectGrouping(mode)
        }
    }

    public func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async {
        await performMutation(status: "Return key set to \(behavior.rawValue).") {
            try await self.service.setReturnKeyBehavior(behavior)
        }
    }

    public func setHostPromptSuggestions(_ enabled: Bool) async {
        await performMutation(status: enabled ? "Prompt suggestions enabled." : "Prompt suggestions hidden.") {
            try await self.service.setHostPromptSuggestions(enabled)
        }
    }

    public func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async {
        await performMutation(status: "Voice & microphone settings updated.") {
            try await self.service.setVoiceSettings(mode: mode, bluetoothHandsFree: bluetoothHandsFree)
        }
    }

    public func setDecisionAndFollowUp(
        privacy: NotificationPrivacyMode,
        decisionPush: Bool,
        followUp: SettingsFollowUpBehavior,
        autoSettle: Bool,
        toolVisibility: SettingsToolCallVisibility
    ) async {
        await performMutation(status: "Decision inbox & follow-up preferences saved.") {
            try await self.service.setDecisionAndFollowUp(
                privacy: privacy,
                decisionPush: decisionPush,
                followUp: followUp,
                autoSettle: autoSettle,
                toolVisibility: toolVisibility
            )
        }
    }

    // MARK: - Agents & Integrations

    public func signInProvider(_ provider: SettingsProviderKind) async {
        await performMutation(status: "\(provider.displayName) connected.") {
            try await self.service.signInProvider(provider)
        }
    }

    public func moveBackupModel(id: String, direction: Int) async {
        await performMutation(status: "Backup model order updated.") {
            try await self.service.moveBackupModel(id: id, direction: direction)
        }
    }

    public func updateGoatBot(
        homeHostID: String,
        proactiveCadence: SettingsBotProactiveCadence,
        alertLevel: SettingsBotAlertLevel
    ) async {
        await performMutation(status: "GOAT Bot preferences saved.") {
            try await self.service.updateGoatBot(
                homeHostID: homeHostID,
                proactiveCadence: proactiveCadence,
                alertLevel: alertLevel
            )
        }
    }

    public func connectChannel(_ platform: SettingsChannelPlatform) async {
        await performMutation(status: "\(platform.displayName) connected.") {
            try await self.service.connectChannel(platform)
        }
    }

    public func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async {
        await performMutation(status: "Connector access updated to \(level.rawValue).") {
            try await self.service.setConnectorAccess(connectorID: connectorID, level: level)
        }
    }

    public func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async {
        let trimmedHash = approvalHash.trimmingCharacters(in: .whitespacesAndNewlines)
        if approved {
            guard !trimmedHash.isEmpty else {
                actionErrorMessage = "Missing approval hash. Refresh pending approvals before approving."
                return
            }
            guard let existing = snapshot?.pendingToolApprovals.first(where: { $0.id == approvalID }) else {
                actionErrorMessage = "Approval preview is not loaded. Refresh pending approvals before approving."
                return
            }
            guard existing.canApprove, existing.approvalHash == trimmedHash else {
                actionErrorMessage = "Cannot approve: draft preview is incomplete or approval hash changed."
                return
            }
        }
        await performMutation(status: approved ? "Tool action approved." : "Tool action denied.") {
            try await self.service.resolveToolApproval(
                approvalID: approvalID,
                approvalHash: trimmedHash,
                approved: approved
            )
        }
    }

    public func setScheduledTaskEnabled(taskID: String, enabled: Bool) async {
        await performMutation(status: enabled ? "Scheduled task enabled." : "Scheduled task disabled.") {
            try await self.service.setScheduledTaskEnabled(taskID: taskID, enabled: enabled)
        }
    }

    public func setScheduledTaskPaused(taskID: String, paused: Bool) async {
        await performMutation(status: paused ? "Scheduled task paused." : "Scheduled task resumed.") {
            try await self.service.setScheduledTaskPaused(taskID: taskID, paused: paused)
        }
    }

    public func runScheduledTaskNow(taskID: String) async {
        await performMutation(status: "Scheduled task triggered.") {
            try await self.service.runScheduledTaskNow(taskID: taskID)
        }
    }

    public func updateMemoryV2(
        retention: SettingsMemoryRetentionPolicy,
        captureScope: SettingsMemoryCaptureScope,
        model: SettingsMemoryModelOption,
        conflictStrategy: SettingsMemoryConflictStrategy
    ) async {
        await performMutation(status: "Memory V2 settings saved.") {
            try await self.service.updateMemoryV2(
                retention: retention,
                captureScope: captureScope,
                model: model,
                conflictStrategy: conflictStrategy
            )
        }
    }

    // MARK: - Machines & System

    public func setDefaultExecutionHost(hostID: String) async {
        await performMutation(status: "Default execution machine updated.") {
            try await self.service.setDefaultExecutionHost(hostID: hostID)
        }
    }

    public func restoreMeshDevice(deviceID: String) async {
        await performMutation(status: "Device trust restored.") {
            try await self.service.restoreMeshDevice(deviceID: deviceID)
        }
    }

    public func updateServerControls(
        workspaceMode: SettingsWorkspaceEnvMode,
        runtimeMode: SettingsDefaultRuntimeMode,
        autoPull: Bool,
        includeCoAuthors: Bool,
        streamingMode: SettingsResponseStreamingMode
    ) async {
        await performMutation(status: "Server controls saved.") {
            try await self.service.updateServerControls(
                workspaceMode: workspaceMode,
                runtimeMode: runtimeMode,
                autoPull: autoPull,
                includeCoAuthors: includeCoAuthors,
                streamingMode: streamingMode
            )
        }
    }

    public func checkForAppUpdate() async {
        await performMutation(status: "Checked for updates.") {
            try await self.service.checkForAppUpdate()
        }
    }

    public func signBackInAccount() async {
        await performMutation(status: "Signed back in.") {
            try await self.service.signBackInAccount()
        }
    }

    // MARK: - Strict Destructive Confirmations

    public func requestConfirmation(_ confirmation: PendingSettingsSuiteConfirmation) {
        pendingAuthorizedNonce = nil
        pendingConfirmation = confirmation
    }

    public func cancelConfirmation() {
        pendingConfirmation = nil
    }

    /// Synchronously validates and consumes `pendingConfirmation` on the UI tap turn before
    /// SwiftUI's `.confirmationDialog` dismissal binding clears it, minting a single-use
    /// ViewModel-bound token that cannot be replayed or transferred.
    public func authorizeConfirmation(
        _ confirmation: PendingSettingsSuiteConfirmation
    ) -> AuthorizedSettingsSuiteConfirmation? {
        guard pendingConfirmation == confirmation else { return nil }
        pendingConfirmation = nil
        let nonce = UUID()
        pendingAuthorizedNonce = nonce
        return AuthorizedSettingsSuiteConfirmation(
            confirmation: confirmation,
            viewModelID: instanceID,
            nonce: nonce
        )
    }

    public func executeConfirmedAction(_ confirmation: PendingSettingsSuiteConfirmation) async {
        guard let authorized = authorizeConfirmation(confirmation) else { return }
        await runAuthorizedConfirmation(authorized)
    }

    public func runAuthorizedConfirmation(_ authorized: AuthorizedSettingsSuiteConfirmation) async {
        // Fail-closed: consume single-use nonce bound to this ViewModel instance.
        guard authorized.viewModelID == instanceID,
              pendingAuthorizedNonce == authorized.nonce else {
            return
        }
        pendingAuthorizedNonce = nil
        switch authorized.confirmation {
        case .signOut:
            await performMutation(status: "Signed out of this device.") {
                try await self.service.signOutAccount()
            }
        case .unbindMesh:
            await performMutation(status: "Mesh unbound from account.") {
                try await self.service.unbindMesh()
            }
        case .revokeWebSession(let sessionID, let label):
            await performMutation(status: "Revoked session for \(label).") {
                try await self.service.revokeWebSession(sessionID: sessionID)
            }
        case .revokeMeshDevice(let deviceID, let name):
            await performMutation(status: "Revoked \(name). You can restore it anytime.") {
                try await self.service.revokeMeshDevice(deviceID: deviceID)
            }
        case .clearEnvironmentCache(let environmentID, let label):
            await performMutation(status: "Cleared cache for \(label).") {
                try await self.service.clearEnvironmentCache(environmentID: environmentID)
            }
        case .clearAllClientCaches:
            await performMutation(status: "Cleared all client caches. Saved credentials preserved.") {
                try await self.service.clearAllClientCaches()
            }
        case .disconnectChannel(let platform, _):
            await performMutation(status: "Disconnected \(platform.displayName).") {
                try await self.service.disconnectChannel(platform)
            }
        case .resetBotMemory:
            await performMutation(status: "GOAT Bot working memory reset.") {
                try await self.service.resetBotMemory()
            }
        case .resetMemoryV2:
            await performMutation(status: "Memory V2 entries cleared.") {
                try await self.service.clearMemoryV2()
            }
        }
    }

    /// Executes typed-confirmation Account Deletion. Refuses submission unless acknowledgment,
    /// matching email (when required), and `"DELETE ACCOUNT"` all pass, and verifies the returned
    /// account status is actually de-authenticated and no longer pending before claiming completion.
    @discardableResult
    public func submitAccountDeletion() async -> Bool {
        guard !Task.isCancelled else { return false }
        guard let current = snapshot else {
            actionErrorMessage = "Account state is not loaded."
            return false
        }
        guard deletionForm.canSubmit(profile: current.account) else {
            actionErrorMessage = "Complete all confirmation checks before deleting your account."
            return false
        }

        mutationGeneration &+= 1
        let gen = mutationGeneration
        loadGeneration &+= 1
        activeMutationCount += 1
        isMutating = true
        deletionForm.isSubmitting = true
        actionErrorMessage = nil
        defer {
            deletionForm.isSubmitting = false
            activeMutationCount = max(0, activeMutationCount - 1)
            isMutating = activeMutationCount > 0
        }

        do {
            let updated = try await service.deleteAccount(
                confirmEmail: deletionForm.typedEmail,
                confirmPhrase: deletionForm.typedPhrase
            )
            guard !Task.isCancelled, gen == mutationGeneration else { return false }
            loadGeneration &+= 1
            loadState = .loaded(updated)

            if updated.account.deletionPending {
                statusBannerMessage = nil
                actionErrorMessage = "Account deletion is still pending completion. Review the steps and retry."
                return false
            }
            if updated.account.isSignedIn {
                statusBannerMessage = nil
                actionErrorMessage = "Account is still signed in. Deletion did not complete."
                return false
            }

            deletionForm = AccountDeletionFormState()
            statusBannerMessage = "Account deletion completed."
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard !Task.isCancelled, gen == mutationGeneration else { return false }
            // Fail-closed: preserve current snapshot and form state on failure.
            actionErrorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: - Internal Fail-Closed Mutation Helper

    private func performMutation(
        status: String,
        operation: () async throws -> SettingsSuiteSnapshot
    ) async {
        guard !Task.isCancelled else { return }
        mutationGeneration &+= 1
        let gen = mutationGeneration
        loadGeneration &+= 1
        activeMutationCount += 1
        isMutating = true
        actionErrorMessage = nil
        defer {
            activeMutationCount = max(0, activeMutationCount - 1)
            isMutating = activeMutationCount > 0
        }

        do {
            let updated = try await operation()
            guard !Task.isCancelled, gen == mutationGeneration else { return }
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = status
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, gen == mutationGeneration else { return }
            // Fail-closed: keep existing `loadState` snapshot intact and surface recoverable error banner.
            actionErrorMessage = error.localizedDescription
        }
    }
}
