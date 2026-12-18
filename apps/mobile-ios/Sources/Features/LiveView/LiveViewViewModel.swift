import Foundation
import Observation

/// Observable MainActor ViewModel for the GOAT 2 Native iOS Live View surface.
/// Enforces fail-closed privacy curtain visibility, lease gating, and zero-retention keystroke redaction.
@Observable
@MainActor
public final class LiveViewViewModel {
    public let client: any LiveViewClientProtocol
    private let nowProvider: @Sendable () -> UInt64

    public private(set) var loadState: LiveViewLoadState = .idle
    public private(set) var sessions: [LiveViewSession] = []
    public private(set) var selectedSessionId: String?

    /// Ephemeral secure input buffer. Wiped immediately on send, emergency stop, or curtain engage.
    public var pendingSecureText: String = ""
    public private(set) var keystrokeState: RedactedKeystrokeState = RedactedKeystrokeState()
    public private(set) var lastValidatedInput: ValidatedLiveViewInput?
    public private(set) var feedback: LiveViewActionFeedback?
    public private(set) var lastError: LiveViewDomainError?
    /// Non-sensitive last clamped viewport interaction point for visual reticle feedback (never stores text/keys).
    public private(set) var lastViewportInteractionPoint: (x: Double, y: Double)?
    /// Currently held remote keys tracked locally so key-down always pairs with key-up on release or stop.
    public private(set) var activePressedKeys: Set<String> = []

    /// Monotonic fence incremented synchronously by `emergencyStop()` so in-flight async calls can never overwrite it.
    private var emergencyStopGeneration: UInt64 = 0
    /// Per-session mutation epoch incremented on emergency stop and explicit local control transitions.
    private var sessionMutationEpoch: [String: UInt64] = [:]
    /// Sessions currently locked by an explicit local emergency stop until a post-stop explicit re-enable succeeds.
    private var emergencyStoppedSessionIds: Set<String> = []
    /// Sessions whose `emergencyStop` RPC is currently in flight.
    private var inFlightEmergencyStopSessionIds: Set<String> = []
    private var loadGeneration: UInt64 = 0

    public init(
        client: any LiveViewClientProtocol,
        nowProvider: @escaping @Sendable () -> UInt64 = { UInt64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.client = client
        self.nowProvider = nowProvider
    }

    public var selectedSession: LiveViewSession? {
        if let selectedSessionId, let match = sessions.first(where: { $0.sessionId == selectedSessionId }) {
            return match
        }
        return sessions.first
    }

    /// Fail-closed overlay visibility: true whenever session is missing, curtain is not `.clear`,
    /// frame is redacted, or session is not actively `.streaming`.
    public var isCurtainOverlayVisible: Bool {
        guard let session = selectedSession else { return true }
        return !session.privacyCurtain.isClear
            || session.telemetry.frameRedacted
            || session.status != .streaming
    }

    public var activeCurtainReason: PrivacyCurtainReason {
        guard let session = selectedSession else { return .awaitingVerification }
        if let reason = session.privacyCurtain.engagedReason {
            return reason
        }
        if session.accessMode == .off {
            return .accessOff
        }
        return .awaitingVerification
    }

    public var hasActiveLocalControlLease: Bool {
        guard let session = selectedSession, !isCurtainOverlayVisible else { return false }
        return session.accessMode == .control
            && session.controlLease.holder == .localOperator
            && session.controlLease.isActive(at: nowProvider())
    }

    public var leaseRemainingSeconds: Int {
        selectedSession?.controlLease.remainingSeconds(at: nowProvider()) ?? 0
    }

    public func load() async {
        guard !Task.isCancelled else { return }
        loadGeneration &+= 1
        let expectedLoadGen = loadGeneration
        let previousLoadState = loadState
        loadState = .loading
        lastError = nil
        do {
            let loaded = try await client.listSessions()
            guard !Task.isCancelled, expectedLoadGen == loadGeneration else {
                if expectedLoadGen == loadGeneration {
                    loadState = previousLoadState
                }
                return
            }
            // Always preserve fail-closed Emergency Stop locks regardless of when refresh started.
            let merged = loaded.map { remote -> LiveViewSession in
                let isLocallyStopped = emergencyStoppedSessionIds.contains(remote.sessionId)
                    || inFlightEmergencyStopSessionIds.contains(remote.sessionId)
                guard isLocallyStopped else { return remote }
                if var locked = sessions.first(where: { $0.sessionId == remote.sessionId }) {
                    locked.controlLease = .none
                    locked.accessMode = .off
                    locked.privacyCurtain = .engaged(reason: .accessOff)
                    locked.telemetry.frameRedacted = true
                    return locked
                }
                var enforced = remote
                enforced.controlLease = .none
                enforced.accessMode = .off
                enforced.privacyCurtain = .engaged(reason: .accessOff)
                enforced.telemetry.frameRedacted = true
                return enforced
            }
            sessions = merged
            if let currentId = selectedSessionId, sessions.contains(where: { $0.sessionId == currentId }) {
                selectedSessionId = currentId
            } else {
                selectedSessionId = sessions.first?.sessionId
            }
            if isCurtainOverlayVisible {
                wipePendingSecureText()
            }
            loadState = .loaded
        } catch is CancellationError {
            if expectedLoadGen == loadGeneration {
                loadState = previousLoadState
            }
            return
        } catch let error as LiveViewDomainError {
            guard !Task.isCancelled, expectedLoadGen == loadGeneration else {
                if expectedLoadGen == loadGeneration {
                    loadState = previousLoadState
                }
                return
            }
            handleDomainError(error, updateLoadState: true)
        } catch {
            guard !Task.isCancelled, expectedLoadGen == loadGeneration else {
                if expectedLoadGen == loadGeneration {
                    loadState = previousLoadState
                }
                return
            }
            loadState = .failed(error.localizedDescription)
        }
    }

    public func selectSession(_ sessionId: String) {
        guard sessions.contains(where: { $0.sessionId == sessionId }) else { return }
        if selectedSessionId != sessionId {
            // Always wipe ephemeral secure text on session switch so input can never cross sessions.
            wipePendingSecureText()
            activePressedKeys.removeAll()
            lastViewportInteractionPoint = nil
        }
        selectedSessionId = sessionId
        lastValidatedInput = nil
        lastError = nil
        if isCurtainOverlayVisible {
            wipePendingSecureText()
        }
    }

    public func takeControl(ttlMs: UInt64 = 60_000) async {
        guard let sessionId = selectedSession?.sessionId else { return }
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil
        do {
            let updated = try await client.acquireControl(
                sessionId: sessionId,
                nowMs: nowProvider(),
                ttlMs: ttlMs
            )
            guard !Task.isCancelled,
                  emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            replaceLocalSession(updated)
            feedback = LiveViewActionFeedback(message: "Control lease granted.", tone: .success)
        } catch is CancellationError {
            return
        } catch let error as LiveViewDomainError {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            handleDomainError(error, updateLoadState: isOfflineError(error))
        } catch {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
        }
    }

    public func releaseControl() async {
        guard let sessionId = selectedSession?.sessionId else { return }
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil

        // Release any locally tracked held keys before releasing the control lease so remote keys never stick.
        await releaseHeldKeysIfNeeded(sessionId: sessionId)
        guard emergencyStopGeneration == startStopGen,
              sessionMutationEpoch[sessionId, default: 0] == startEpoch
        else { return }

        do {
            let updated = try await client.releaseControl(sessionId: sessionId)
            guard !Task.isCancelled,
                  emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            replaceLocalSession(updated)
            lastViewportInteractionPoint = nil
            feedback = LiveViewActionFeedback(message: "Control lease released.", tone: .neutral)
        } catch is CancellationError {
            return
        } catch let error as LiveViewDomainError {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            handleDomainError(error, updateLoadState: isOfflineError(error))
        } catch {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
        }
    }

    /// Immediately wipes ephemeral input, revokes control, disables live access, and engages `.accessOff` curtain.
    /// Increments monotonic emergency-stop epochs synchronously so any in-flight async response is deterministically dropped.
    public func emergencyStop() async {
        wipePendingSecureText()
        lastValidatedInput = nil
        lastViewportInteractionPoint = nil
        activePressedKeys.removeAll()
        guard let sessionId = selectedSession?.sessionId else { return }
        lastError = nil

        emergencyStopGeneration &+= 1
        sessionMutationEpoch[sessionId, default: 0] &+= 1
        let stopEpoch = sessionMutationEpoch[sessionId, default: 0]
        emergencyStoppedSessionIds.insert(sessionId)
        inFlightEmergencyStopSessionIds.insert(sessionId)
        defer { inFlightEmergencyStopSessionIds.remove(sessionId) }

        // Fail closed locally first so UI blocks immediately even if transport fails or races.
        if var local = selectedSession {
            local.controlLease = .none
            local.accessMode = .off
            local.privacyCurtain = .engaged(reason: .accessOff)
            local.telemetry.frameRedacted = true
            replaceLocalSession(local)
        }
        feedback = LiveViewActionFeedback(
            message: "Emergency Stop engaged. Control revoked and live access turned off.",
            tone: .danger
        )

        do {
            let updated = try await client.emergencyStop(sessionId: sessionId)
            guard sessionMutationEpoch[sessionId, default: 0] == stopEpoch else { return }
            var enforced = updated
            enforced.controlLease = .none
            enforced.accessMode = .off
            enforced.privacyCurtain = .engaged(reason: .accessOff)
            enforced.telemetry.frameRedacted = true
            replaceLocalSession(enforced)
        } catch is CancellationError {
            return
        } catch let error as LiveViewDomainError {
            handleDomainError(error, updateLoadState: false)
        } catch {
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
        }
    }

    @discardableResult
    public func dispatchTap(x: Double, y: Double) async -> ValidatedLiveViewInput? {
        let validated = await dispatchAction(.tap(x: x, y: y), successLabel: "Dispatched tap.")
        if case .tap(let cx, let cy)? = validated?.clampedAction {
            lastViewportInteractionPoint = (cx, cy)
        }
        return validated
    }

    @discardableResult
    public func dispatchScroll(x: Double, y: Double, deltaX: Double, deltaY: Double) async -> ValidatedLiveViewInput? {
        let validated = await dispatchAction(
            .scroll(x: x, y: y, deltaX: deltaX, deltaY: deltaY),
            successLabel: "Dispatched scroll."
        )
        if case .scroll(let cx, let cy, _, _)? = validated?.clampedAction {
            lastViewportInteractionPoint = (cx, cy)
        }
        return validated
    }

    @discardableResult
    public func sendRedactedTextInput() async -> ValidatedLiveViewInput? {
        let payload = pendingSecureText
        wipePendingSecureText()
        let byteCount = payload.utf8.count
        let validated = await dispatchAction(
            .textInput(text: payload),
            successLabel: "Sent \(byteCount) bytes redacted"
        )
        if validated != nil {
            keystrokeState.dispatchedCount += 1
            keystrokeState.lastPayloadByteCount = byteCount
            keystrokeState.lastDispatchedAtMs = nowProvider()
            keystrokeState.isMasked = true
        }
        return validated
    }

    /// Sends a paired key-down followed by a guaranteed key-up so remote modifier/action keys can never stick,
    /// including if the caller task is cancelled while key-down is in flight.
    @discardableResult
    public func sendRedactedKeyTap(key: String) async -> ValidatedLiveViewInput? {
        guard let sessionId = selectedSession?.sessionId else { return nil }
        guard validateLocalDispatchPreconditions(for: selectedSession) != nil else { return nil }

        // Track pressed key BEFORE awaiting key-down so concurrent releaseControl/cancellation never misses it.
        activePressedKeys.insert(key)
        let downOutcome = await dispatchActionOutcome(
            .keyPress(key: key, down: true),
            successLabel: "Sent \(key.utf8.count) bytes redacted"
        )

        switch downOutcome {
        case .rejected:
            activePressedKeys.remove(key)
            return nil
        case .cancelledAfterDispatch:
            // Remote host may have accepted key-down before cancellation: always dispatch uncancelled key-up.
            scheduleBestEffortKeyUp(sessionId: sessionId, key: key)
            return nil
        case .dispatched(let downResult):
            keystrokeState.dispatchedCount += 1
            keystrokeState.lastPayloadByteCount = key.utf8.count
            keystrokeState.lastDispatchedAtMs = nowProvider()
            keystrokeState.isMasked = true

            if Task.isCancelled {
                scheduleBestEffortKeyUp(sessionId: sessionId, key: key)
                return downResult
            }
            let upOutcome = await dispatchActionOutcome(
                .keyPress(key: key, down: false),
                successLabel: "Sent \(key.utf8.count) bytes redacted"
            )
            activePressedKeys.remove(key)
            if case .dispatched(let upResult) = upOutcome {
                keystrokeState.dispatchedCount += 1
                keystrokeState.lastPayloadByteCount = key.utf8.count
                keystrokeState.lastDispatchedAtMs = nowProvider()
                keystrokeState.isMasked = true
                return upResult
            }
            if case .cancelledAfterDispatch = upOutcome {
                scheduleBestEffortKeyUp(sessionId: sessionId, key: key)
            }
            return downResult
        }
    }

    @discardableResult
    public func sendRedactedKeyPress(key: String, down: Bool = true) async -> ValidatedLiveViewInput? {
        guard let sessionId = selectedSession?.sessionId else { return nil }
        guard validateLocalDispatchPreconditions(for: selectedSession) != nil else { return nil }

        let byteCount = key.utf8.count
        if down {
            // Track synchronously BEFORE await so concurrent releaseControl() always releases it.
            activePressedKeys.insert(key)
        }
        let outcome = await dispatchActionOutcome(
            .keyPress(key: key, down: down),
            successLabel: "Sent \(byteCount) bytes redacted"
        )
        switch outcome {
        case .dispatched(let validated):
            if !down {
                activePressedKeys.remove(key)
            }
            keystrokeState.dispatchedCount += 1
            keystrokeState.lastPayloadByteCount = byteCount
            keystrokeState.lastDispatchedAtMs = nowProvider()
            keystrokeState.isMasked = true
            return validated
        case .cancelledAfterDispatch:
            if down {
                scheduleBestEffortKeyUp(sessionId: sessionId, key: key)
            } else {
                activePressedKeys.remove(key)
            }
            return nil
        case .rejected:
            if down {
                activePressedKeys.remove(key)
            }
            return nil
        }
    }

    @discardableResult
    public func navigateHistory(back: Bool) async -> ValidatedLiveViewInput? {
        await dispatchAction(
            .historyNavigate(back: back),
            successLabel: back ? "Navigated back." : "Navigated forward."
        )
    }

    public func updatePrivacyCurtain(_ state: PrivacyCurtainState) async {
        if !state.isClear {
            wipePendingSecureText()
            lastValidatedInput = nil
            activePressedKeys.removeAll()
        }
        guard let sessionId = selectedSession?.sessionId else { return }
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil
        do {
            let updated = try await client.setPrivacyCurtain(sessionId: sessionId, state: state)
            guard !Task.isCancelled,
                  emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            replaceLocalSession(updated)
            if !updated.privacyCurtain.isClear || updated.telemetry.frameRedacted {
                wipePendingSecureText()
            }
        } catch is CancellationError {
            return
        } catch let error as LiveViewDomainError {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            handleDomainError(error, updateLoadState: isOfflineError(error))
        } catch {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
        }
    }

    public func updateAccessMode(_ mode: LiveViewAccessMode) async {
        if mode == .off {
            wipePendingSecureText()
            lastValidatedInput = nil
            activePressedKeys.removeAll()
        }
        guard let sessionId = selectedSession?.sessionId else { return }
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil
        do {
            let updated = try await client.setAccessMode(sessionId: sessionId, mode: mode)
            guard !Task.isCancelled,
                  emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            if updated.accessMode != .off {
                emergencyStoppedSessionIds.remove(sessionId)
            }
            replaceLocalSession(updated)
            if !updated.privacyCurtain.isClear || updated.telemetry.frameRedacted {
                wipePendingSecureText()
            }
        } catch is CancellationError {
            return
        } catch let error as LiveViewDomainError {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            handleDomainError(error, updateLoadState: isOfflineError(error))
        } catch {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
        }
    }

    public func ingestTelemetry(_ frame: LiveViewFrameTelemetryInput) async {
        guard let sessionId = selectedSession?.sessionId else { return }
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil
        do {
            let updated = try await client.ingestFrameTelemetry(sessionId: sessionId, frame: frame)
            guard !Task.isCancelled,
                  emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            replaceLocalSession(updated)
            if !updated.privacyCurtain.isClear || updated.telemetry.frameRedacted {
                wipePendingSecureText()
                activePressedKeys.removeAll()
            }
        } catch is CancellationError {
            return
        } catch let error as LiveViewDomainError {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            handleDomainError(error, updateLoadState: isOfflineError(error))
        } catch {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return }
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
        }
    }

    private enum DispatchOutcome {
        case dispatched(ValidatedLiveViewInput)
        case cancelledAfterDispatch
        case rejected
    }

    private func scheduleBestEffortKeyUp(sessionId: String, key: String) {
        guard activePressedKeys.remove(key) != nil else { return }
        let client = self.client
        let nowMs = self.nowProvider()
        Task { @MainActor in
            _ = try? await client.dispatchInput(
                sessionId: sessionId,
                action: .keyPress(key: key, down: false),
                nowMs: nowMs
            )
        }
    }

    private func releaseHeldKeysIfNeeded(sessionId: String) async {
        guard !activePressedKeys.isEmpty else { return }
        let held = Array(activePressedKeys).sorted()
        activePressedKeys.removeAll()
        guard hasActiveLocalControlLease else { return }
        for key in held {
            _ = try? await client.dispatchInput(
                sessionId: sessionId,
                action: .keyPress(key: key, down: false),
                nowMs: nowProvider()
            )
        }
    }

    private func validateLocalDispatchPreconditions(for session: LiveViewSession?) -> (session: LiveViewSession, nowMs: UInt64)? {
        guard let session else { return nil }
        let sessionId = session.sessionId
        let nowMs = nowProvider()

        if session.status != .streaming {
            handleDomainError(.sessionInactive(sessionId: sessionId), updateLoadState: false)
            return nil
        }
        if session.accessMode != .control {
            handleDomainError(.accessModeDenied(sessionId: sessionId, mode: session.accessMode), updateLoadState: false)
            return nil
        }
        if isCurtainOverlayVisible {
            handleDomainError(.privacyCurtainActive(sessionId: sessionId, reason: activeCurtainReason), updateLoadState: false)
            return nil
        }
        guard session.controlLease.holder == .localOperator else {
            handleDomainError(.controlLeaseRequired(sessionId: sessionId, holder: session.controlLease.holder), updateLoadState: false)
            return nil
        }
        guard let leaseId = session.controlLease.leaseId,
              !leaseId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            handleDomainError(.controlLeaseRequired(sessionId: sessionId, holder: .none), updateLoadState: false)
            return nil
        }
        if !session.controlLease.isActive(at: nowMs) {
            var expiredSession = session
            expiredSession.controlLease = .none
            replaceLocalSession(expiredSession)
            activePressedKeys.removeAll()
            handleDomainError(.leaseExpired(sessionId: sessionId), updateLoadState: false)
            return nil
        }
        return (session, nowMs)
    }

    private func dispatchAction(
        _ action: LiveViewInputAction,
        successLabel: String
    ) async -> ValidatedLiveViewInput? {
        if case .dispatched(let validated) = await dispatchActionOutcome(action, successLabel: successLabel) {
            return validated
        }
        return nil
    }

    private func dispatchActionOutcome(
        _ action: LiveViewInputAction,
        successLabel: String
    ) async -> DispatchOutcome {
        guard let checked = validateLocalDispatchPreconditions(for: selectedSession) else {
            return .rejected
        }
        let sessionId = checked.session.sessionId
        let nowMs = checked.nowMs
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil
        do {
            let validated = try await client.dispatchInput(
                sessionId: sessionId,
                action: action,
                nowMs: nowMs
            )
            if Task.isCancelled {
                return .cancelledAfterDispatch
            }
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return .rejected }
            lastValidatedInput = isSensitiveInput(action) ? nil : validated
            feedback = LiveViewActionFeedback(message: successLabel, tone: .success)
            return .dispatched(validated)
        } catch is CancellationError {
            return .cancelledAfterDispatch
        } catch let error as LiveViewDomainError {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return .rejected }
            if case .leaseExpired = error, var local = selectedSession {
                local.controlLease = .none
                replaceLocalSession(local)
                activePressedKeys.removeAll()
            }
            handleDomainError(error, updateLoadState: isOfflineError(error))
            return .rejected
        } catch {
            guard emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch
            else { return .rejected }
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
            return .rejected
        }
    }

    private func isSensitiveInput(_ action: LiveViewInputAction) -> Bool {
        switch action {
        case .textInput, .keyPress:
            return true
        case .tap, .pointerMove, .pointerDown, .pointerUp, .scroll, .swipe, .historyNavigate:
            return false
        }
    }

    private func wipePendingSecureText() {
        if !pendingSecureText.isEmpty {
            pendingSecureText = ""
        }
    }

    private func replaceLocalSession(_ session: LiveViewSession) {
        if let index = sessions.firstIndex(where: { $0.sessionId == session.sessionId }) {
            sessions[index] = session
        } else {
            sessions.append(session)
        }
    }

    private func isOfflineError(_ error: LiveViewDomainError) -> Bool {
        if case .offline = error { return true }
        return false
    }

    private func handleDomainError(_ error: LiveViewDomainError, updateLoadState: Bool) {
        lastError = error
        if case .offline(let reason) = error {
            if updateLoadState { loadState = .offline(reason) }
            feedback = LiveViewActionFeedback(message: reason, tone: .warning)
        } else {
            if updateLoadState { loadState = .failed(error.localizedDescription) }
            feedback = LiveViewActionFeedback(message: error.localizedDescription, tone: .danger)
        }
    }
}
