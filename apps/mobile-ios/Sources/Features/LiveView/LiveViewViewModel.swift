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
    /// Currently held remote keys tracked per session so key-down/key-up can never cross sessions.
    private var pressedKeysBySession: [String: Set<String>] = [:]
    public var activePressedKeys: Set<String> {
        guard let id = selectedSession?.sessionId else { return [] }
        return pressedKeysBySession[id] ?? []
    }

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
            let previousSelectedId = selectedSessionId
            // Always preserve fail-closed Emergency Stop locks regardless of when refresh started.
            let merged = loaded.map { enforcedSessionIfEmergencyStopped($0) }
            sessions = merged
            if let currentId = selectedSessionId, sessions.contains(where: { $0.sessionId == currentId }) {
                selectedSessionId = currentId
            } else {
                selectedSessionId = sessions.first?.sessionId
            }
            if selectedSessionId != previousSelectedId {
                // Automatic fallback to another session MUST wipe buffered secure text so it never crosses sessions.
                wipePendingSecureText()
                lastViewportInteractionPoint = nil
                if let previousSelectedId {
                    releaseSessionKeysBestEffort(sessionId: previousSelectedId)
                }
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
        let previousSelectedId = selectedSessionId
        if previousSelectedId != sessionId {
            // Always wipe ephemeral secure text on session switch so input can never cross sessions.
            wipePendingSecureText()
            lastViewportInteractionPoint = nil
            if let previousSelectedId {
                releaseSessionKeysBestEffort(sessionId: previousSelectedId)
            }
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
        guard let sessionId = selectedSession?.sessionId else { return }
        pressedKeysBySession[sessionId]?.removeAll()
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

    /// Sends a paired key-down followed by a guaranteed key-up pinned to the original session ID so remote
    /// modifier/action keys can never stick or leak across sessions on cancellation or session switch.
    @discardableResult
    public func sendRedactedKeyTap(key: String) async -> ValidatedLiveViewInput? {
        guard let targetSessionId = selectedSession?.sessionId else { return nil }
        guard validateLocalDispatchPreconditions(forSessionId: targetSessionId) != nil else { return nil }

        // Track pressed key BEFORE awaiting key-down so concurrent releaseControl/cancellation never misses it.
        pressedKeysBySession[targetSessionId, default: []].insert(key)
        let downOutcome = await dispatchActionOutcome(
            .keyPress(key: key, down: true),
            sessionId: targetSessionId,
            successLabel: "Sent \(key.utf8.count) bytes redacted"
        )

        switch downOutcome {
        case .rejected:
            pressedKeysBySession[targetSessionId]?.remove(key)
            return nil
        case .cancelledAfterDispatch:
            // Remote host may have accepted key-down before cancellation: always dispatch uncancelled key-up to targetSessionId.
            scheduleBestEffortKeyUp(sessionId: targetSessionId, key: key)
            return nil
        case .dispatched(let downResult):
            keystrokeState.dispatchedCount += 1
            keystrokeState.lastPayloadByteCount = key.utf8.count
            keystrokeState.lastDispatchedAtMs = nowProvider()
            keystrokeState.isMasked = true

            if Task.isCancelled || selectedSession?.sessionId != targetSessionId {
                scheduleBestEffortKeyUp(sessionId: targetSessionId, key: key)
                return downResult
            }
            let upOutcome = await dispatchActionOutcome(
                .keyPress(key: key, down: false),
                sessionId: targetSessionId,
                successLabel: "Sent \(key.utf8.count) bytes redacted"
            )
            switch upOutcome {
            case .dispatched(let upResult):
                pressedKeysBySession[targetSessionId]?.remove(key)
                keystrokeState.dispatchedCount += 1
                keystrokeState.lastPayloadByteCount = key.utf8.count
                keystrokeState.lastDispatchedAtMs = nowProvider()
                keystrokeState.isMasked = true
                return upResult
            case .cancelledAfterDispatch:
                // Keep tracked key present until scheduleBestEffortKeyUp consumes it and sends uncancelled key-up.
                scheduleBestEffortKeyUp(sessionId: targetSessionId, key: key)
                return downResult
            case .rejected:
                pressedKeysBySession[targetSessionId]?.remove(key)
                return downResult
            }
        }
    }

    @discardableResult
    public func sendRedactedKeyPress(key: String, down: Bool = true) async -> ValidatedLiveViewInput? {
        guard let targetSessionId = selectedSession?.sessionId else { return nil }
        guard validateLocalDispatchPreconditions(forSessionId: targetSessionId) != nil else { return nil }

        let byteCount = key.utf8.count
        if down {
            // Track synchronously BEFORE await so concurrent releaseControl() always releases it.
            pressedKeysBySession[targetSessionId, default: []].insert(key)
        }
        let outcome = await dispatchActionOutcome(
            .keyPress(key: key, down: down),
            sessionId: targetSessionId,
            successLabel: "Sent \(byteCount) bytes redacted"
        )
        switch outcome {
        case .dispatched(let validated):
            if !down {
                pressedKeysBySession[targetSessionId]?.remove(key)
            }
            keystrokeState.dispatchedCount += 1
            keystrokeState.lastPayloadByteCount = byteCount
            keystrokeState.lastDispatchedAtMs = nowProvider()
            keystrokeState.isMasked = true
            return validated
        case .cancelledAfterDispatch:
            if down {
                scheduleBestEffortKeyUp(sessionId: targetSessionId, key: key)
            } else {
                scheduleBestEffortKeyUp(sessionId: targetSessionId, key: key)
            }
            return nil
        case .rejected:
            if down {
                pressedKeysBySession[targetSessionId]?.remove(key)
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
        guard let sessionId = selectedSession?.sessionId else { return }
        if !state.isClear {
            wipePendingSecureText()
            lastValidatedInput = nil
            pressedKeysBySession[sessionId]?.removeAll()
        }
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
        guard let sessionId = selectedSession?.sessionId else { return }
        if mode == .off {
            wipePendingSecureText()
            lastValidatedInput = nil
            pressedKeysBySession[sessionId]?.removeAll()
        }
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil
        do {
            let updated = try await client.setAccessMode(sessionId: sessionId, mode: mode)
            guard !Task.isCancelled,
                  emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch,
                  !inFlightEmergencyStopSessionIds.contains(sessionId)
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
        guard !emergencyStoppedSessionIds.contains(sessionId),
              !inFlightEmergencyStopSessionIds.contains(sessionId)
        else { return }
        let startStopGen = emergencyStopGeneration
        let startEpoch = sessionMutationEpoch[sessionId, default: 0]
        lastError = nil
        do {
            let updated = try await client.ingestFrameTelemetry(sessionId: sessionId, frame: frame)
            guard !Task.isCancelled,
                  emergencyStopGeneration == startStopGen,
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch,
                  !emergencyStoppedSessionIds.contains(sessionId),
                  !inFlightEmergencyStopSessionIds.contains(sessionId)
            else { return }
            replaceLocalSession(updated)
            if !updated.privacyCurtain.isClear || updated.telemetry.frameRedacted {
                wipePendingSecureText()
                pressedKeysBySession[sessionId]?.removeAll()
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
        guard pressedKeysBySession[sessionId]?.remove(key) != nil else { return }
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

    private func releaseSessionKeysBestEffort(sessionId: String) {
        guard let held = pressedKeysBySession.removeValue(forKey: sessionId), !held.isEmpty else { return }
        let client = self.client
        let nowMs = self.nowProvider()
        let sortedKeys = held.sorted()
        Task { @MainActor in
            for key in sortedKeys {
                _ = try? await client.dispatchInput(
                    sessionId: sessionId,
                    action: .keyPress(key: key, down: false),
                    nowMs: nowMs
                )
            }
        }
    }

    private func releaseHeldKeysIfNeeded(sessionId: String) async {
        guard let heldSet = pressedKeysBySession.removeValue(forKey: sessionId), !heldSet.isEmpty else { return }
        let held = heldSet.sorted()
        guard !emergencyStoppedSessionIds.contains(sessionId),
              !inFlightEmergencyStopSessionIds.contains(sessionId)
        else { return }
        for key in held {
            _ = try? await client.dispatchInput(
                sessionId: sessionId,
                action: .keyPress(key: key, down: false),
                nowMs: nowProvider()
            )
        }
    }

    private func validateLocalDispatchPreconditions(forSessionId sessionId: String?) -> (session: LiveViewSession, nowMs: UInt64)? {
        guard let sessionId, let session = sessions.first(where: { $0.sessionId == sessionId }) else { return nil }
        let nowMs = nowProvider()

        if emergencyStoppedSessionIds.contains(sessionId) || inFlightEmergencyStopSessionIds.contains(sessionId) {
            handleDomainError(.accessModeDenied(sessionId: sessionId, mode: .off), updateLoadState: false)
            return nil
        }
        if session.status != .streaming {
            handleDomainError(.sessionInactive(sessionId: sessionId), updateLoadState: false)
            return nil
        }
        if session.accessMode != .control {
            handleDomainError(.accessModeDenied(sessionId: sessionId, mode: session.accessMode), updateLoadState: false)
            return nil
        }
        let sessionCurtainVisible = !session.privacyCurtain.isClear || session.telemetry.frameRedacted || session.status != .streaming
        if sessionCurtainVisible {
            let reason = session.privacyCurtain.engagedReason ?? (session.accessMode == .off ? .accessOff : .awaitingVerification)
            handleDomainError(.privacyCurtainActive(sessionId: sessionId, reason: reason), updateLoadState: false)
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
            pressedKeysBySession[sessionId]?.removeAll()
            handleDomainError(.leaseExpired(sessionId: sessionId), updateLoadState: false)
            return nil
        }
        return (session, nowMs)
    }

    private func dispatchAction(
        _ action: LiveViewInputAction,
        successLabel: String
    ) async -> ValidatedLiveViewInput? {
        if case .dispatched(let validated) = await dispatchActionOutcome(
            action,
            sessionId: selectedSession?.sessionId,
            successLabel: successLabel
        ) {
            return validated
        }
        return nil
    }

    private func dispatchActionOutcome(
        _ action: LiveViewInputAction,
        sessionId explicitSessionId: String?,
        successLabel: String
    ) async -> DispatchOutcome {
        guard let checked = validateLocalDispatchPreconditions(forSessionId: explicitSessionId) else {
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
                  sessionMutationEpoch[sessionId, default: 0] == startEpoch,
                  !emergencyStoppedSessionIds.contains(sessionId),
                  !inFlightEmergencyStopSessionIds.contains(sessionId)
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
            if case .leaseExpired = error, var local = sessions.first(where: { $0.sessionId == sessionId }) {
                local.controlLease = .none
                replaceLocalSession(local)
                pressedKeysBySession[sessionId]?.removeAll()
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

    private func enforcedSessionIfEmergencyStopped(_ session: LiveViewSession) -> LiveViewSession {
        guard emergencyStoppedSessionIds.contains(session.sessionId)
            || inFlightEmergencyStopSessionIds.contains(session.sessionId)
        else {
            return session
        }
        var enforced = session
        enforced.controlLease = .none
        enforced.accessMode = .off
        enforced.privacyCurtain = .engaged(reason: .accessOff)
        enforced.telemetry.frameRedacted = true
        return enforced
    }

    private func replaceLocalSession(_ session: LiveViewSession) {
        let enforced = enforcedSessionIfEmergencyStopped(session)
        if let index = sessions.firstIndex(where: { $0.sessionId == enforced.sessionId }) {
            sessions[index] = enforced
        } else {
            sessions.append(enforced)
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
