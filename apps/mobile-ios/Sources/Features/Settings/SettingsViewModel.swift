import Foundation
import Observation

/// Presentation ViewModel for the M4-C Settings surface managing appearance, notification
/// preferences, privacy/security toggles (`showAgentCursor`, biometric lock, protected apps),
/// and sign-out confirmation with sign-back-in reverse state.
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

    private var loadGeneration: UInt64 = 0
    private var appearanceGeneration: UInt64 = 0
    private var privacyGeneration: UInt64 = 0
    private var pushGeneration: UInt64 = 0
    private var quietHoursGeneration: UInt64 = 0
    private var cursorGeneration: UInt64 = 0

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
        loadGeneration &+= 1
        let gen = loadGeneration
        loadState = .loading
        actionErrorMessage = nil
        if !preserveBanner {
            statusBannerMessage = nil
        }
        do {
            let loaded = try await service.loadSettings()
            guard gen == loadGeneration else { return }
            loadState = .loaded(loaded)
        } catch {
            guard gen == loadGeneration else { return }
            loadState = .failed(error.localizedDescription)
        }
    }

    /// Returns the persisted appearance preference only if this request was NOT superseded
    /// by a newer appearance update, preventing stale callbacks on rapid taps.
    @discardableResult
    public func updateAppearance(_ preference: AppearancePreference) async -> AppearancePreference? {
        appearanceGeneration &+= 1
        let gen = appearanceGeneration
        loadGeneration &+= 1
        actionErrorMessage = nil
        do {
            let updated = try await service.updateAppearance(preference)
            guard gen == appearanceGeneration else { return nil }
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = "Appearance set to \(preference.rawValue)."
            return updated.appearance
        } catch {
            guard gen == appearanceGeneration else { return nil }
            actionErrorMessage = error.localizedDescription
            return nil
        }
    }

    public func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async {
        privacyGeneration &+= 1
        let gen = privacyGeneration
        loadGeneration &+= 1
        actionErrorMessage = nil
        do {
            let updated = try await service.updateNotificationPrivacy(mode)
            guard gen == privacyGeneration else { return }
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = "Lock-screen privacy set to \(mode.displayTitle)."
        } catch {
            guard gen == privacyGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    public func setPushNotificationsEnabled(_ enabled: Bool) async {
        pushGeneration &+= 1
        let gen = pushGeneration
        loadGeneration &+= 1
        actionErrorMessage = nil
        do {
            let updated = try await service.setPushNotificationsEnabled(enabled)
            guard gen == pushGeneration else { return }
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = enabled ? "Push notifications enabled." : "Push notifications paused."
        } catch {
            guard gen == pushGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    public func setQuietHoursEnabled(_ enabled: Bool) async {
        quietHoursGeneration &+= 1
        let gen = quietHoursGeneration
        loadGeneration &+= 1
        actionErrorMessage = nil
        do {
            let updated = try await service.setQuietHoursEnabled(enabled)
            guard gen == quietHoursGeneration else { return }
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = enabled ? "Quiet hours enabled." : "Quiet hours disabled."
        } catch {
            guard gen == quietHoursGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    public func setShowAgentCursor(_ enabled: Bool) async {
        cursorGeneration &+= 1
        let gen = cursorGeneration
        loadGeneration &+= 1
        actionErrorMessage = nil
        do {
            let updated = try await service.setShowAgentCursor(enabled)
            guard gen == cursorGeneration else { return }
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = enabled
                ? "Agent cursor overlay enabled."
                : "Agent cursor overlay hidden."
        } catch {
            guard gen == cursorGeneration else { return }
            actionErrorMessage = error.localizedDescription
        }
    }

    /// Changing biometric lock status fails closed unless biometric authentication succeeds.
    public func setRequireBiometricLock(_ enabled: Bool) async {
        guard !isMutating else { return }
        actionErrorMessage = nil
        isMutating = true
        loadGeneration &+= 1
        defer { isMutating = false }

        let reason = enabled
            ? "Authenticate to require biometrics for GOAT approvals and lock."
            : "Authenticate to disable biometric lock on this device."
        let outcome = await biometricAuthorizer.authorizeApproval(reason: reason)
        switch outcome {
        case .authorized:
            do {
                let updated = try await service.setRequireBiometricLock(enabled)
                loadGeneration &+= 1
                loadState = .loaded(updated)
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
        loadGeneration &+= 1
        actionErrorMessage = nil
        defer { isMutating = false }
        do {
            let updated = try await service.setProtectedAppEnabled(appID: appID, isProtected: true)
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = "\(current.name) shielded from agent access."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    /// Explicitly requests confirmation before unshielding a Protected App.
    public func requestUnshieldProtectedAppConfirmation(appID: String) {
        guard let current = snapshot?.protectedApps.first(where: { $0.id == appID }),
              current.isProtected else { return }
        actionErrorMessage = nil
        pendingConfirmation = .unshieldProtectedApp(
            appID: current.id,
            name: current.name,
            categoryLabel: current.categoryLabel
        )
    }

    public func requestSignOutConfirmation() {
        guard case .signedIn(_, let email, _, _) = snapshot?.account else { return }
        actionErrorMessage = nil
        pendingConfirmation = .signOut(email: email)
    }

    public func cancelConfirmation() {
        pendingConfirmation = nil
    }

    /// Unified confirmation executor handling both Sign Out and biometric-gated Protected App unshielding.
    /// Accepts an explicitly captured confirmation so SwiftUI `.confirmationDialog` dismissal
    /// clearing `pendingConfirmation` never races or drops the action.
    public func confirmPendingAction(_ confirmation: PendingSettingsConfirmation? = nil) async {
        guard let pending = confirmation ?? pendingConfirmation, !isMutating else { return }
        pendingConfirmation = nil
        switch pending {
        case .signOut:
            await executeSignOut()
        case .unshieldProtectedApp(let appID, let name, _):
            await executeBiometricGatedUnshield(appID: appID, name: name)
        }
    }

    /// Backward-compatible wrapper executing a confirmed sign-out action.
    public func confirmSignOut(_ confirmation: PendingSettingsConfirmation? = nil) async {
        guard let pending = confirmation ?? pendingConfirmation, !isMutating else { return }
        pendingConfirmation = nil
        guard case .signOut = pending else { return }
        await executeSignOut()
    }

    private func executeSignOut() async {
        isMutating = true
        actionErrorMessage = nil
        loadGeneration &+= 1
        defer { isMutating = false }

        do {
            let updated = try await service.signOut()
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = "Signed out of this device."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    private func executeBiometricGatedUnshield(appID: String, name: String) async {
        isMutating = true
        actionErrorMessage = nil
        loadGeneration &+= 1
        defer { isMutating = false }

        let outcome = await biometricAuthorizer.authorizeApproval(
            reason: "Authenticate to allow agent access to \(name)."
        )
        switch outcome {
        case .authorized:
            do {
                let updated = try await service.setProtectedAppEnabled(appID: appID, isProtected: false)
                loadGeneration &+= 1
                loadState = .loaded(updated)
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
        loadGeneration &+= 1
        defer { isMutating = false }

        do {
            let updated = try await service.signBackIn()
            loadGeneration &+= 1
            loadState = .loaded(updated)
            statusBannerMessage = "Signed back in."
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }
}
