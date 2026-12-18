import Foundation
import Observation

/// `@Observable` state-machine coordinator for native iOS composer voice dictation.
///
/// Mirrors `VoiceInputController` (`packages/client-runtime/src/voice-input/controller.ts`) and
/// `useVoiceInputController.ts`: monotonic operation tokens prevent cancelled or stale async
/// callbacks from corrupting active sessions, microphone denial surfaces explicit Settings recovery,
/// and dBFS metering updates a fixed 64-sample monochrome waveform buffer.
@Observable
@MainActor
public final class VoiceInputViewModel {
    private let permissionAuthorizer: any VoicePermissionAuthorizing
    private let recorder: any VoiceAudioRecording
    private let transcriber: (any VoiceAudioTranscribing)?
    private let maxDurationSeconds: Int

    public private(set) var state: VoiceInputState
    public private(set) var audioLevels: [Double]
    public private(set) var elapsedSeconds: Int
    public private(set) var isAvailable: Bool

    private var operationToken: UInt64 = 0
    private var capturedDraft: VoiceDraftSnapshot?
    private var isFinishing: Bool = false

    public init(
        permissionAuthorizer: any VoicePermissionAuthorizing = SystemVoicePermissionAuthorizer(),
        recorder: any VoiceAudioRecording = AVFoundationVoiceRecorder(),
        transcriber: (any VoiceAudioTranscribing)? = nil,
        maxDurationSeconds: Int = VoiceInputMetering.recordingLimitSeconds,
        isAvailable: Bool = true,
        initialState: VoiceInputState = .idle,
        initialAudioLevels: [Double]? = nil,
        initialElapsedSeconds: Int = 0
    ) {
        self.permissionAuthorizer = permissionAuthorizer
        self.recorder = recorder
        self.transcriber = transcriber
        self.maxDurationSeconds = max(1, maxDurationSeconds)
        self.isAvailable = isAvailable
        self.state = initialState
        if let initialAudioLevels {
            var padded = Array(initialAudioLevels.suffix(VoiceInputMetering.waveformSampleCount))
            if padded.count < VoiceInputMetering.waveformSampleCount {
                padded = Array(repeating: 0.0, count: VoiceInputMetering.waveformSampleCount - padded.count) + padded
            }
            self.audioLevels = padded
        } else {
            self.audioLevels = Array(repeating: 0.0, count: VoiceInputMetering.waveformSampleCount)
        }
        self.elapsedSeconds = max(0, initialElapsedSeconds)
    }

    public var presentation: VoiceComposerPresentation {
        VoiceComposerPresentation.resolve(state: state, elapsedSeconds: elapsedSeconds)
    }

    public var blocksSubmission: Bool {
        state.blocksSubmission
    }

    // MARK: - Lifecycle Actions

    /// Begins a voice dictation session: checks availability, requests microphone permission,
    /// prepares transcriber and audio recorder, and transitions to `.recording`.
    public func start(draftSnapshot: VoiceDraftSnapshot? = nil) async {
        guard canStartFromCurrentPhase else { return }
        guard isAvailable, let transcriber else {
            state = VoiceInputState(
                phase: .error,
                errorMessage: VoiceInputError.transcriberUnavailable.localizedDescription,
                errorAction: nil
            )
            return
        }

        operationToken &+= 1
        let token = operationToken
        isFinishing = false
        capturedDraft = draftSnapshot
        elapsedSeconds = 0
        audioLevels = Array(repeating: 0.0, count: VoiceInputMetering.waveformSampleCount)
        state = VoiceInputState(phase: .preparing)

        let permission = await permissionAuthorizer.requestMicrophonePermission()
        guard isCurrent(token) else { return }
        guard permission.granted else {
            capturedDraft = nil
            state = VoiceInputState(
                phase: .permissionDenied,
                errorMessage: "Microphone access is required for voice input.",
                errorAction: permission.canAskAgain ? .retry : .openSettings
            )
            return
        }

        do {
            try await transcriber.prepare()
            guard isCurrent(token) else { return }

            try await recorder.prepareToRecord()
            guard isCurrent(token) else {
                await recorder.cancelRecording()
                return
            }

            try await recorder.startRecording(maxDurationSeconds: maxDurationSeconds)
            guard isCurrent(token) else {
                await recorder.cancelRecording()
                return
            }

            state = VoiceInputState(
                phase: .recording,
                location: transcriber.location
            )
        } catch let voiceError as VoiceInputError {
            await recorder.cancelRecording()
            guard isCurrent(token) else { return }
            capturedDraft = nil
            state = VoiceInputState(
                phase: .error,
                errorMessage: voiceError.localizedDescription,
                errorAction: voiceError == .transcriberUnavailable ? nil : .retry
            )
        } catch {
            await recorder.cancelRecording()
            guard isCurrent(token) else { return }
            capturedDraft = nil
            state = VoiceInputState(
                phase: .error,
                errorMessage: "Could not start voice recording.",
                errorAction: .retry
            )
        }
    }

    /// Stops recording, transcribes audio, validates draft revision if a draft snapshot was captured,
    /// and delivers the committed text and caret position via `onCommit`.
    @discardableResult
    public func stopAndTranscribe(
        currentDraft: VoiceDraftSnapshot? = nil,
        onCommit: ((String, Int) -> Void)? = nil
    ) async -> String? {
        guard state.phase == .recording, !isFinishing else { return nil }
        guard let transcriber else {
            await recorder.cancelRecording()
            state = VoiceInputState(
                phase: .error,
                errorMessage: VoiceInputError.transcriberUnavailable.localizedDescription,
                errorAction: nil
            )
            return nil
        }

        isFinishing = true
        defer { isFinishing = false }

        let token = operationToken
        state = VoiceInputState(
            phase: .transcribing,
            location: transcriber.location
        )

        do {
            guard let audioURL = try await recorder.stopRecording() else {
                guard isCurrent(token) else { return nil }
                capturedDraft = nil
                state = VoiceInputState(
                    phase: .error,
                    errorMessage: "Could not finish voice recording.",
                    errorAction: .retry
                )
                return nil
            }
            defer {
                try? FileManager.default.removeItem(at: audioURL)
            }
            guard isCurrent(token) else { return nil }

            let rawTranscript = try await transcriber.transcribe(audioURL: audioURL)
            guard isCurrent(token) else { return nil }

            let trimmedTranscript = rawTranscript.trimmingCharacters(in: .whitespacesAndNewlines)

            if let captured = capturedDraft {
                let commitResult = VoiceTranscriptInserter.resolveCommit(
                    captured: captured,
                    current: currentDraft ?? captured,
                    transcript: rawTranscript,
                    locale: transcriber.locale
                )
                capturedDraft = nil
                switch commitResult {
                case .stale:
                    state = VoiceInputState(
                        phase: .error,
                        errorMessage: "The draft changed while voice input was running. The transcript was not added.",
                        errorAction: .retry
                    )
                    return nil
                case .empty:
                    state = VoiceInputState(
                        phase: .error,
                        errorMessage: "No speech was detected.",
                        errorAction: .retry
                    )
                    return nil
                case .commit(let mergedText, let cursor):
                    onCommit?(mergedText, cursor)
                    resetMetering()
                    state = VoiceInputState(
                        phase: .idle,
                        lastTranscript: trimmedTranscript
                    )
                    return trimmedTranscript
                }
            }

            guard !trimmedTranscript.isEmpty else {
                state = VoiceInputState(
                    phase: .error,
                    errorMessage: "No speech was detected.",
                    errorAction: .retry
                )
                return nil
            }

            onCommit?(trimmedTranscript, trimmedTranscript.count)
            resetMetering()
            state = VoiceInputState(
                phase: .idle,
                lastTranscript: trimmedTranscript
            )
            return trimmedTranscript
        } catch let voiceError as VoiceInputError {
            guard isCurrent(token) else { return nil }
            capturedDraft = nil
            state = VoiceInputState(
                phase: .error,
                errorMessage: voiceError.localizedDescription,
                errorAction: .retry
            )
            return nil
        } catch {
            guard isCurrent(token) else { return nil }
            capturedDraft = nil
            state = VoiceInputState(
                phase: .error,
                errorMessage: "Could not transcribe this recording.",
                errorAction: .retry
            )
            return nil
        }
    }

    /// Explicitly inserts the last recorded transcript into the provided draft snapshot.
    @discardableResult
    public func insertLastTranscript(
        into draft: VoiceDraftSnapshot,
        onCommit: (String, Int) -> Void
    ) -> Bool {
        guard let transcript = state.lastTranscript, !transcript.isEmpty else { return false }
        let result = VoiceTranscriptInserter.resolveCommit(
            captured: draft,
            current: draft,
            transcript: transcript,
            locale: transcriber?.locale ?? "en-US"
        )
        guard case .commit(let mergedText, let cursor) = result else {
            return false
        }
        onCommit(mergedText, cursor)
        state = .idle
        return true
    }

    /// Cancels an active dictation session (setting `.cancelled`) or dismisses a resting error state.
    public func cancel() async {
        switch state.phase {
        case .idle:
            return
        case .cancelled, .error, .permissionDenied:
            capturedDraft = nil
            state = .idle
        case .preparing, .recording, .transcribing:
            let wasRecording = state.phase == .recording
            operationToken &+= 1
            capturedDraft = nil
            resetMetering()
            state = VoiceInputState(phase: .cancelled)
            if wasRecording {
                await recorder.cancelRecording()
            }
        }
    }

    /// Dismisses any visible error, permission-denied, or cancelled banner back to `.idle`.
    public func dismissError() {
        switch state.phase {
        case .error, .permissionDenied, .cancelled:
            state = .idle
        case .idle, .preparing, .recording, .transcribing:
            break
        }
    }

    /// Resets any non-active state cleanly back to `.idle`.
    public func resetToIdle() {
        if !state.blocksSubmission {
            state = .idle
        }
    }

    /// Handles app moving to background: stops active capture and surfaces a recoverable retry error.
    public func handleBackgroundTransition() async {
        switch state.phase {
        case .preparing:
            operationToken &+= 1
            capturedDraft = nil
            resetMetering()
            state = VoiceInputState(
                phase: .error,
                errorMessage: "Voice input stopped when the app moved to the background.",
                errorAction: .retry
            )
        case .recording:
            operationToken &+= 1
            capturedDraft = nil
            resetMetering()
            state = VoiceInputState(
                phase: .error,
                errorMessage: "Voice recording was interrupted.",
                errorAction: .retry
            )
            await recorder.cancelRecording()
        case .idle, .transcribing, .cancelled, .permissionDenied, .error:
            break
        }
    }

    // MARK: - Live Metering & Timer

    /// Polls the audio recorder once and appends the normalized level to `audioLevels`.
    public func pollMeterSample() async {
        guard state.phase == .recording else { return }
        let decibels = await recorder.sampleDecibels()
        recordMeterSample(decibels: decibels)
    }

    /// Normalizes a raw dBFS reading and shifts it into the 64-sample monochrome waveform buffer.
    public func recordMeterSample(decibels: Double?) {
        let normalized = VoiceInputMetering.normalizeDecibels(decibels)
        audioLevels = VoiceInputMetering.appendNormalizedLevel(normalized, to: audioLevels)
    }

    /// Advances the recording timer; automatically triggers transcription at `maxDurationSeconds`.
    public func advanceElapsedSeconds(
        by delta: Int = 1,
        currentDraft: VoiceDraftSnapshot? = nil,
        onCommit: ((String, Int) -> Void)? = nil
    ) async {
        guard state.phase == .recording, delta > 0 else { return }
        elapsedSeconds += delta
        if elapsedSeconds >= maxDurationSeconds {
            _ = await stopAndTranscribe(currentDraft: currentDraft, onCommit: onCommit)
        }
    }

    // MARK: - Helpers

    private var canStartFromCurrentPhase: Bool {
        switch state.phase {
        case .idle, .cancelled, .error, .permissionDenied:
            return true
        case .preparing, .recording, .transcribing:
            return false
        }
    }

    private func isCurrent(_ token: UInt64) -> Bool {
        token == operationToken
    }

    private func resetMetering() {
        elapsedSeconds = 0
        audioLevels = Array(repeating: 0.0, count: VoiceInputMetering.waveformSampleCount)
    }
}
