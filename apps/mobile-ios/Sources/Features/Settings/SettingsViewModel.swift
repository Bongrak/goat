import Foundation
import Observation

/// Single-use confirmation ticket claimed synchronously when the user taps Confirm,
/// distinguishing confirmed actions from genuine cancellation (`cancelConfirmation()`).
public struct ClaimedSettingsConfirmation: Sendable, Equatable {
    internal let token: UUID
    public let confirmation: PendingSettingsConfirmation
}

/// Presentation ViewModel for the M4-C Settings surface managing appearance, notification
/// preferences, privacy/security toggles (`showAgentCursor`, biometric lock, biometric-gated
/// protected apps), and sign-out confirmation with sign-back-in reverse state.
@Observable
@MainActor
public final class SettingsViewModel {
    public let service: any SettingsServiceProtocol
    public let biometricAuthorizer: any BiometricApprovalAuthorizer

    public private(set) var loadState: SettingsLoadState = .idle
    public var pendingConfirmation: PendingSettingsConfirmation?
    public private(set) var isMutating: Bool = false
    public private(set) var statusBannerMessage: String?
    public private(set) var actionErrorMessage: String?

    /// Snapshot-wide monotonic revision preventing delayed responses from overwriting newer state.
    private var stateRevision: UInt64 = 0
    private var appearanceGeneration: UInt64 = 0
    private var privacyGeneration: UInt64 = 0
    private var pushGeneration: UInt64 = 0
    private var quietHoursGeneration: UInt64 = 0
    private var cursorGeneration: UInt64 = 0

    /// Active single-use token for `pendingConfirmation`; cleared immediately on cancel or claim.
    private var armedConfirmationToken: UUID?
    /// Single-use execution token owned by this ViewModel; consumed immediately when execution begins.
    private var claimedExecutionToken: UUID?
    /// Retains the most recent loaded snapshot so pull-to-refresh never drops concurrent mutations.
    private var lastLoadedSnapshot: SettingsSnapshot?

    public init(
        service: any SettingsServiceProtocol,
        biometricAuthorizer: any BiometricApprovalAuthorizer = FailClosedBiometricAuthorizer()
    ) {
        self.service = service
        self.biometricAuthorizer = biometricAuthorizer
    }

    public var snapshot: SettingsSnapshot? {
        if case .loaded(let snap) = loadState { return snap }
        return nil
    }

    public func load(preserveBanner: Bool = false) async {
        stateRevision &+= 1
        let rev = stateRevision
        if lastLoadedSnapshot == nil {
            loadState = .loading
        }
        actionErrorMessage = nil
        if !preserveBanner {
            statusBannerMessage = nil
        }
        do {
            let loaded = try await service.loadSettings()
            guard rev == stateRevision else { return }
            lastLoadedSnapshot = loaded
            loadState = .loaded(loaded)
        } catch {
            guard rev == stateRevision else { return }
            if lastLoadedSnapshot == nil {
                loadState = .failed(error.localizedDescription)
            } else {
                actionErrorMessage = error.localizedDescription
            }
        }
    }

    /// Returns the persisted appearance preference only if this request was NOT superseded
    /// by a newer appearance update, merging cleanly without clobbering concurrent mutations.
    @discardableResult
    public func updateAppearance(_ preference: AppearancePreference) async -> AppearancePreference? {
        appearanceGeneration &+= 1
        let fieldGen = appearanceGeneration
        stateRevision &+= 1
        let rev = stateRevision
        actionErrorMessage = nil
        do {
            let updated = try await service.updateAppearance(preference)
            guard fieldGen == appearanceGeneration else { return nil }
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                current.updating(appearance: updated.appearance)
            }
            statusBannerMessage = "Appearance set to \(preference.rawValue)."
            return updated.appearance
        } catch {
            guard fieldGen == appearanceGeneration else { return nil }
            actionErrorMessage = error.localizedDescription
            return nil
        }
    }

    public func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async {
        privacyGeneration &+= 1
        let fieldGen = privacyGeneration
        stateRevision &+= 1
        let rev = stateRevision
        actionErrorMessage = nil
        do {
            let updated = try await service.updateNotificationPrivacy(mode)
            guard fieldGen == privacyGeneration else { return }
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                current.updating(notificationPrivacy: updated.notificationPrivacy)
            }
            statusBannerMessage = "Lock-screen privacy set to \(mode.displayTitle)."
        } catch {
            guard fieldGen == privacyGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    public func setPushNotificationsEnabled(_ enabled: Bool) async {
        pushGeneration &+= 1
        let fieldGen = pushGeneration
        stateRevision &+= 1
        let rev = stateRevision
        actionErrorMessage = nil
        do {
            let updated = try await service.setPushNotificationsEnabled(enabled)
            guard fieldGen == pushGeneration else { return }
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                current.updating(pushNotificationsEnabled: updated.pushNotificationsEnabled)
            }
            statusBannerMessage = enabled ? "Push notifications enabled." : "Push notifications paused."
        } catch {
            guard fieldGen == pushGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    public func setQuietHoursEnabled(_ enabled: Bool) async {
        quietHoursGeneration &+= 1
        let fieldGen = quietHoursGeneration
        stateRevision &+= 1
        let rev = stateRevision
        actionErrorMessage = nil
        do {
            let updated = try await service.setQuietHoursEnabled(enabled)
            guard fieldGen == quietHoursGeneration else { return }
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                current.updating(quietHoursEnabled: updated.quietHoursEnabled)
            }
            statusBannerMessage = enabled ? "Quiet hours enabled." : "Quiet hours disabled."
        } catch {
            guard fieldGen == quietHoursGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    public func setShowAgentCursor(_ enabled: Bool) async {
        cursorGeneration &+= 1
        let fieldGen = cursorGeneration
        stateRevision &+= 1
        let rev = stateRevision
        actionErrorMessage = nil
        do {
            let updated = try await service.setShowAgentCursor(enabled)
            guard fieldGen == cursorGeneration else { return }
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                current.updating(showAgentCursor: updated.showAgentCursor)
            }
            statusBannerMessage = enabled
                ? "Agent cursor overlay enabled."
                : "Agent cursor overlay hidden."
        } catch {
            guard fieldGen == cursorGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    /// Changing biometric lock status fails closed unless biometric authentication succeeds.
    public func setRequireBiometricLock(_ enabled: Bool) async {
        guard !isMutating else { return }
        actionErrorMessage = nil
        isMutating = true
        stateRevision &+= 1
        let rev = stateRevision
        defer { isMutating = false }

        let reason = enabled
            ? "Authenticate to require biometrics for GOAT approvals and lock."
            : "Authenticate to disable biometric lock on this device."
        let outcome = await biometricAuthorizer.authorizeApproval(reason: reason)
        switch outcome {
        case .authorized:
            do {
                let updated = try await service.setRequireBiometricLock(enabled)
                applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                    current.updating(requireBiometricLock: updated.requireBiometricLock)
                }
                statusBannerMessage = enabled
                    ? "Biometric lock enabled."
                    : "Biometric lock disabled."
            } catch {
                actionErrorMessage = error.localizedDescription
            }
        case .cancelled:
            actionErrorMessage = "Biometric verification cancelled; lock setting unchanged."
        case .denied(let detail):
            actionErrorMessage = "Biometric verification denied: \(detail)"
        case .unavailable(let detail):
            actionErrorMessage = "Biometric lock change blocked: \(detail)"
        }
    }

    /// Shielding an app applies immediately (safe protective action). Unshielding a protected app
    /// MUST go through explicit confirmation + biometric verification (fail-closed).
    public func toggleProtectedApp(appID: String) async {
        guard !isMutating,
              let current = snapshot?.protectedApps.first(where: { $0.id == appID }) else { return }

        if current.isProtected {
            requestUnshieldProtectedAppConfirmation(appID: appID)
            return
        }

        isMutating = true
        stateRevision &+= 1
        let rev = stateRevision
        actionErrorMessage = nil
        defer { isMutating = false }
        do {
            let updated = try await service.setProtectedAppEnabled(appID: appID, isProtected: true)
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { existing in
                existing.updating(protectedApps: updated.protectedApps)
            }
            statusBannerMessage = "\(current.name) shielded from agent access."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    /// Explicitly requests single-use confirmation before unshielding a Protected App.
    public func requestUnshieldProtectedAppConfirmation(appID: String) {
        guard let current = snapshot?.protectedApps.first(where: { $0.id == appID }),
              current.isProtected else { return }
        actionErrorMessage = nil
        claimedExecutionToken = nil
        armedConfirmationToken = UUID()
        pendingConfirmation = .unshieldProtectedApp(
            appID: current.id,
            name: current.name,
            categoryLabel: current.categoryLabel
        )
    }

    public func requestSignOutConfirmation() {
        guard case .signedIn(_, let email, _, _) = snapshot?.account else { return }
        actionErrorMessage = nil
        claimedExecutionToken = nil
        armedConfirmationToken = UUID()
        pendingConfirmation = .signOut(email: email)
    }

    /// Cancels and invalidates the active confirmation so any previously captured value cannot be executed.
    public func cancelConfirmation() {
        pendingConfirmation = nil
        armedConfirmationToken = nil
    }

    /// Synchronously claims the active confirmation for single-use execution (used by SwiftUI Confirm buttons
    /// so dialog dismissal cannot race with async execution, while genuine cancellation invalidates it).
    public func claimPendingConfirmation(
        matching expected: PendingSettingsConfirmation? = nil
    ) -> ClaimedSettingsConfirmation? {
        guard let active = pendingConfirmation,
              let token = armedConfirmationToken,
              !isMutating else {
            return nil
        }
        if let expected, expected != active {
            return nil
        }
        pendingConfirmation = nil
        armedConfirmationToken = nil
        claimedExecutionToken = token
        return ClaimedSettingsConfirmation(token: token, confirmation: active)
    }

    /// Executes a synchronously claimed single-use confirmation ticket.
    /// Consumes the ViewModel-owned `claimedExecutionToken` immediately so a ticket can NEVER execute twice.
    public func executeClaimedConfirmation(_ claimed: ClaimedSettingsConfirmation) async {
        guard !isMutating, claimedExecutionToken == claimed.token else { return }
        claimedExecutionToken = nil
        switch claimed.confirmation {
        case .signOut:
            guard snapshot?.account.isSignedIn == true else { return }
            await executeSignOut()
        case .unshieldProtectedApp(let appID, let name, _):
            guard let target = snapshot?.protectedApps.first(where: { $0.id == appID }),
                  target.isProtected else { return }
            await executeBiometricGatedUnshield(appID: appID, name: name)
        }
    }

    /// Claims and executes the currently active confirmation. Fails closed (no-op) if the
    /// confirmation was cancelled or does not match the active pending confirmation.
    public func confirmPendingAction(_ confirmation: PendingSettingsConfirmation? = nil) async {
        guard let claimed = claimPendingConfirmation(matching: confirmation) else { return }
        await executeClaimedConfirmation(claimed)
    }

    /// Backward-compatible wrapper claiming and executing an active sign-out confirmation.
    public func confirmSignOut(_ confirmation: PendingSettingsConfirmation? = nil) async {
        guard case .signOut = (confirmation ?? pendingConfirmation) else { return }
        guard let claimed = claimPendingConfirmation(matching: confirmation) else { return }
        await executeClaimedConfirmation(claimed)
    }

    private func executeSignOut() async {
        isMutating = true
        actionErrorMessage = nil
        stateRevision &+= 1
        let rev = stateRevision
        defer { isMutating = false }

        do {
            let updated = try await service.signOut()
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                current.updating(account: updated.account)
            }
            statusBannerMessage = "Signed out of this device."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    private func executeBiometricGatedUnshield(appID: String, name: String) async {
        isMutating = true
        actionErrorMessage = nil
        stateRevision &+= 1
        let rev = stateRevision
        defer { isMutating = false }

        let outcome = await biometricAuthorizer.authorizeApproval(
            reason: "Authenticate to allow agent access to \(name)."
        )
        switch outcome {
        case .authorized:
            do {
                let updated = try await service.setProtectedAppEnabled(appID: appID, isProtected: false)
                applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                    current.updating(protectedApps: updated.protectedApps)
                }
                statusBannerMessage = "\(name) unshielded. Re-shield anytime under Protected Apps."
            } catch {
                actionErrorMessage = error.localizedDescription
            }
        case .cancelled:
            actionErrorMessage = "Biometric verification cancelled; \(name) remains shielded."
        case .denied(let detail):
            actionErrorMessage = "Biometric verification denied; \(name) remains shielded (\(detail))."
        case .unavailable(let detail):
            actionErrorMessage = "Unshielding \(name) blocked: \(detail)"
        }
    }

    /// Reverse state for sign-out so the user is never stranded on a dead-end surface.
    public func signBackIn() async {
        guard !isMutating else { return }
        isMutating = true
        actionErrorMessage = nil
        stateRevision &+= 1
        let rev = stateRevision
        defer { isMutating = false }

        do {
            let updated = try await service.signBackIn()
            applyFieldScopedSnapshot(updated, startedAtRevision: rev) { current in
                current.updating(account: updated.account)
            }
            statusBannerMessage = "Signed back in."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    /// Applies the full snapshot if no newer mutation landed in between; otherwise merges only
    /// the updated field onto the newer snapshot (falling back to `lastLoadedSnapshot` or `updated`
    /// so an overlapping refresh can NEVER drop a successful mutation).
    private func applyFieldScopedSnapshot(
        _ updated: SettingsSnapshot,
        startedAtRevision rev: UInt64,
        merge: (SettingsSnapshot) -> SettingsSnapshot
    ) {
        stateRevision &+= 1
        if rev == stateRevision - 1 {
            lastLoadedSnapshot = updated
            loadState = .loaded(updated)
        } else if case .loaded(let current) = loadState {
            let merged = merge(current)
            lastLoadedSnapshot = merged
            loadState = .loaded(merged)
        } else if let cached = lastLoadedSnapshot {
            let merged = merge(cached)
            lastLoadedSnapshot = merged
            loadState = .loaded(merged)
        } else {
            lastLoadedSnapshot = updated
            loadState = .loaded(updated)
        }
    }
}
