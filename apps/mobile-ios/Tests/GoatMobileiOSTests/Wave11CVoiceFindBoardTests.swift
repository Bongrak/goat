import Foundation
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
import ImageIO
import UniformTypeIdentifiers
#endif

// MARK: - Test Doubles

private struct StubVoicePermissionAuthorizer: VoicePermissionAuthorizing {
    let status: VoicePermissionStatus

    func requestMicrophonePermission() async -> VoicePermissionStatus {
        status
    }
}

private actor StubVoiceRecorder: VoiceAudioRecording {
    var shouldFailPrepare: Bool = false
    var shouldFailStart: Bool = false
    var stopReturnsNil: Bool = false
    var nextDecibels: Double? = -18.0
    private(set) var cancelCount: Int = 0
    private(set) var startCount: Int = 0

    func configure(
        shouldFailPrepare: Bool = false,
        shouldFailStart: Bool = false,
        stopReturnsNil: Bool = false,
        nextDecibels: Double? = -18.0
    ) {
        self.shouldFailPrepare = shouldFailPrepare
        self.shouldFailStart = shouldFailStart
        self.stopReturnsNil = stopReturnsNil
        self.nextDecibels = nextDecibels
    }

    func prepareToRecord() async throws {
        if shouldFailPrepare {
            throw VoiceInputError.recorderUnavailable
        }
    }

    func startRecording(maxDurationSeconds: Int) async throws {
        _ = maxDurationSeconds
        if shouldFailStart {
            throw VoiceInputError.recorderUnavailable
        }
        startCount += 1
    }

    func stopRecording() async throws -> URL? {
        if stopReturnsNil {
            return nil
        }
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("goat-wave11c-test-\(UUID().uuidString).wav")
        try Data([0x52, 0x49, 0x46, 0x46]).write(to: tempURL)
        return tempURL
    }

    func cancelRecording() async {
        cancelCount += 1
    }

    func sampleDecibels() async -> Double? {
        nextDecibels
    }
}

private actor ControlledVoiceTranscriber: VoiceAudioTranscribing {
    let location: VoiceTranscriptionLocation
    let locale: String
    private var result: Result<String, any Error>
    private var gateContinuation: CheckedContinuation<Void, Never>?
    private var shouldSuspendTranscribe: Bool = false
    private var suspendStartedContinuation: CheckedContinuation<Void, Never>?

    init(
        location: VoiceTranscriptionLocation = .thisDevice,
        locale: String = "en-US",
        result: Result<String, any Error> = .success("Ship native iOS voice input")
    ) {
        self.location = location
        self.locale = locale
        self.result = result
    }

    func setResult(_ next: Result<String, any Error>) {
        result = next
    }

    func enableSuspendOnTranscribe() {
        shouldSuspendTranscribe = true
    }

    func waitUntilTranscribeStarts() async {
        if gateContinuation != nil { return }
        await withCheckedContinuation { continuation in
            suspendStartedContinuation = continuation
        }
    }

    func resumeTranscribe() {
        shouldSuspendTranscribe = false
        gateContinuation?.resume()
        gateContinuation = nil
    }

    func prepare() async throws {}

    func transcribe(audioURL: URL) async throws -> String {
        _ = audioURL
        if shouldSuspendTranscribe {
            await withCheckedContinuation { continuation in
                gateContinuation = continuation
                suspendStartedContinuation?.resume()
                suspendStartedContinuation = nil
            }
        }
        return try result.get()
    }
}

private actor ControlledThreadBoardService: ThreadBoardServiceProtocol {
    private var snapshots: [String: ThreadBoardSnapshot]
    private var gatedThreads: Set<String> = []
    private var fetchContinuations: [String: CheckedContinuation<Void, Never>] = [:]
    private var fetchStartedContinuations: [String: CheckedContinuation<Void, Never>] = [:]
    private var failNextPost: Bool = false
    private(set) var recordedClientRequestIDs: [String] = []

    init(snapshots: [ThreadBoardSnapshot]) {
        var map: [String: ThreadBoardSnapshot] = [:]
        for snapshot in snapshots {
            map[snapshot.threadID] = snapshot
        }
        self.snapshots = map
    }

    func gateFetch(for threadID: String) {
        gatedThreads.insert(threadID)
    }

    func waitUntilFetchStarts(for threadID: String) async {
        if fetchContinuations[threadID] != nil { return }
        await withCheckedContinuation { continuation in
            fetchStartedContinuations[threadID] = continuation
        }
    }

    func releaseFetch(for threadID: String) {
        gatedThreads.remove(threadID)
        fetchContinuations.removeValue(forKey: threadID)?.resume()
    }

    func setFailNextPost(_ fail: Bool) {
        failNextPost = fail
    }

    func fetchBoard(threadID: String) async throws -> ThreadBoardSnapshot {
        if gatedThreads.contains(threadID) {
            await withCheckedContinuation { continuation in
                fetchContinuations[threadID] = continuation
                fetchStartedContinuations.removeValue(forKey: threadID)?.resume()
            }
        }
        try Task.checkCancellation()
        guard let snapshot = snapshots[threadID] else {
            throw ThreadBoardError.boardUnavailable
        }
        return snapshot
    }

    func postMessage(
        boardID: String,
        draft: ThreadBoardPostDraft,
        clientRequestID: String
    ) async throws -> ThreadBoardPost {
        recordedClientRequestIDs.append(clientRequestID)
        if failNextPost {
            failNextPost = false
            throw ThreadBoardError.transport("Temporary network interruption")
        }
        guard let (threadID, snapshot) = snapshots.first(where: { $0.value.boardID == boardID }) else {
            throw ThreadBoardError.boardUnavailable
        }
        let nextSeq = max(snapshot.highWaterSeq, snapshot.posts.map(\.seq).max() ?? 0) + 1
        let post = ThreadBoardPost(
            id: "evt_\(nextSeq)",
            seq: nextSeq,
            authorID: "owner",
            authorName: "@owner",
            kind: draft.isUrgent ? .urgent : draft.kind,
            body: draft.body,
            channel: draft.channel,
            timestampLabel: "Just now",
            isUrgent: draft.isUrgent,
            isResolved: false,
            replyToSeq: draft.replyToSeq
        )
        snapshots[threadID] = ThreadBoardSnapshot(
            boardID: snapshot.boardID,
            threadID: snapshot.threadID,
            title: snapshot.title,
            goal: snapshot.goal,
            outcomes: snapshot.outcomes,
            members: snapshot.members,
            posts: snapshot.posts + [post],
            channels: snapshot.channels,
            isReadOnly: snapshot.isReadOnly,
            canResolve: snapshot.canResolve,
            highWaterSeq: nextSeq
        )
        return post
    }

    func resolvePost(boardID: String, postID: String) async throws -> ThreadBoardPost {
        guard let (threadID, snapshot) = snapshots.first(where: { $0.value.boardID == boardID }) else {
            throw ThreadBoardError.boardUnavailable
        }
        guard !snapshot.isReadOnly, snapshot.canResolve else {
            throw ThreadBoardError.forbidden
        }
        guard let idx = snapshot.posts.firstIndex(where: { $0.id == postID }) else {
            throw ThreadBoardError.postNotFound
        }
        var updated = snapshot.posts
        let resolved = updated[idx].resolving()
        updated[idx] = resolved
        snapshots[threadID] = ThreadBoardSnapshot(
            boardID: snapshot.boardID,
            threadID: snapshot.threadID,
            title: snapshot.title,
            goal: snapshot.goal,
            outcomes: snapshot.outcomes,
            members: snapshot.members,
            posts: updated,
            channels: snapshot.channels,
            isReadOnly: snapshot.isReadOnly,
            canResolve: snapshot.canResolve,
            highWaterSeq: snapshot.highWaterSeq
        )
        return resolved
    }
}

// MARK: - Wave 11C Tests

@MainActor
final class Wave11CVoiceFindBoardTests: XCTestCase {

    // MARK: - 1. VoiceInput State Machine & Audio Normalization

    func testVoiceInputAudioLevelNormalizationAndRollingBuffer() {
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(nil), 0)
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(.nan), 0)
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(-.infinity), 0)
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(.infinity), 0)
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(-80), 0)
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(-60), 0)
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(0), 1)
        XCTAssertEqual(VoiceInputMetering.normalizeDecibels(6), 1)

        let quiet = VoiceInputMetering.normalizeDecibels(-40)
        let mid = VoiceInputMetering.normalizeDecibels(-20)
        let loud = VoiceInputMetering.normalizeDecibels(-6)
        XCTAssertGreaterThan(quiet, 0)
        XCTAssertGreaterThan(mid, quiet)
        XCTAssertGreaterThan(loud, mid)
        XCTAssertLessThan(loud, 1)

        // Exact RN voiceInputMetering.ts formula parity at -20 dB:
        // sqrt((0.1 - 0.001) / (1 - 0.001)) ~= 0.31480009...
        XCTAssertEqual(mid, sqrt((0.1 - 0.001) / (1.0 - 0.001)), accuracy: 1e-6)

        var buffer = Array(repeating: 0.0, count: VoiceInputMetering.waveformSampleCount)
        buffer = VoiceInputMetering.appendNormalizedLevel(1.5, to: buffer)
        buffer = VoiceInputMetering.appendNormalizedLevel(-0.2, to: buffer)
        buffer = VoiceInputMetering.appendNormalizedLevel(0.65, to: buffer)
        XCTAssertEqual(buffer.count, VoiceInputMetering.waveformSampleCount)
        XCTAssertEqual(buffer[buffer.count - 3], 1.0)
        XCTAssertEqual(buffer[buffer.count - 2], 0.0)
        XCTAssertEqual(buffer[buffer.count - 1], 0.65)
    }

    func testVoiceInputHappyPathIdleRecordingTranscribingAndDraftInsert() async {
        let recorder = StubVoiceRecorder()
        let transcriber = ControlledVoiceTranscriber(
            location: .remote(label: "Mac Studio"),
            locale: "en-US",
            result: .success("run xcode tests")
        )
        let vm = VoiceInputViewModel(
            permissionAuthorizer: StubVoicePermissionAuthorizer(status: .granted),
            recorder: recorder,
            transcriber: transcriber
        )

        XCTAssertEqual(vm.state.phase, .idle)
        XCTAssertFalse(vm.blocksSubmission)

        let draft = VoiceDraftSnapshot(
            ownerKey: "thr_1",
            text: "Please",
            selectionStart: 6,
            selectionEnd: 6,
            revision: 1
        )
        await vm.start(draftSnapshot: draft)

        XCTAssertEqual(vm.state.phase, .recording)
        XCTAssertTrue(vm.blocksSubmission)
        XCTAssertEqual(vm.presentation.statusLabel, "Recording 0:00 · on Mac Studio")
        XCTAssertTrue(vm.presentation.confirmationEnabled)

        await vm.pollMeterSample()
        XCTAssertGreaterThan(vm.audioLevels.last ?? 0, 0.3)

        await vm.advanceElapsedSeconds(by: 7)
        XCTAssertEqual(vm.elapsedSeconds, 7)
        XCTAssertEqual(vm.presentation.statusLabel, "Recording 0:07 · on Mac Studio")

        var committedText: String?
        var committedCursor: Int?
        let transcript = await vm.stopAndTranscribe(currentDraft: draft) { text, cursor in
            committedText = text
            committedCursor = cursor
        }

        XCTAssertEqual(transcript, "run xcode tests")
        XCTAssertEqual(committedText, "Please run xcode tests")
        XCTAssertEqual(committedCursor, "Please run xcode tests".count)
        XCTAssertEqual(vm.state.phase, .idle)
        XCTAssertEqual(vm.state.lastTranscript, "run xcode tests")
        XCTAssertEqual(vm.elapsedSeconds, 0)
    }

    func testVoiceInputPermissionDeniedRecoveryStates() async {
        let permanentVM = VoiceInputViewModel(
            permissionAuthorizer: StubVoicePermissionAuthorizer(status: .deniedPermanently),
            recorder: StubVoiceRecorder(),
            transcriber: ControlledVoiceTranscriber()
        )
        await permanentVM.start()
        XCTAssertEqual(permanentVM.state.phase, .permissionDenied)
        XCTAssertEqual(permanentVM.state.errorAction, .openSettings)
        XCTAssertEqual(permanentVM.presentation.trailingAction, .openSettings)
        XCTAssertEqual(permanentVM.presentation.statusKind, .permissionDenied)

        permanentVM.dismissError()
        XCTAssertEqual(permanentVM.state.phase, .idle)

        let retryableVM = VoiceInputViewModel(
            permissionAuthorizer: StubVoicePermissionAuthorizer(status: .deniedCanRetry),
            recorder: StubVoiceRecorder(),
            transcriber: ControlledVoiceTranscriber()
        )
        await retryableVM.start()
        XCTAssertEqual(retryableVM.state.phase, .permissionDenied)
        XCTAssertEqual(retryableVM.state.errorAction, .retry)
        XCTAssertEqual(retryableVM.presentation.trailingAction, .mic)
    }

    func testVoiceInputCancellationDuringTranscribingDiscardsLateTranscript() async {
        let recorder = StubVoiceRecorder()
        let transcriber = ControlledVoiceTranscriber(result: .success("Should not commit"))
        await transcriber.enableSuspendOnTranscribe()

        let vm = VoiceInputViewModel(
            permissionAuthorizer: StubVoicePermissionAuthorizer(status: .granted),
            recorder: recorder,
            transcriber: transcriber
        )
        await vm.start()
        XCTAssertEqual(vm.state.phase, .recording)

        var commitCalled = false
        let stopTask = Task {
            await vm.stopAndTranscribe { _, _ in
                commitCalled = true
            }
        }
        await transcriber.waitUntilTranscribeStarts()
        XCTAssertEqual(vm.state.phase, .transcribing)
        XCTAssertFalse(vm.presentation.confirmationEnabled)

        await vm.cancel()
        XCTAssertEqual(vm.state.phase, .cancelled)

        await transcriber.resumeTranscribe()
        let result = await stopTask.value
        XCTAssertNil(result)
        XCTAssertFalse(commitCalled)
        XCTAssertEqual(vm.state.phase, .cancelled)
    }

    func testVoiceInputErrorPathsEmptySpeechStaleDraftAndRecorderFailure() async {
        let emptyTranscriber = ControlledVoiceTranscriber(result: .success("   \n  "))
        let emptyVM = VoiceInputViewModel(
            permissionAuthorizer: StubVoicePermissionAuthorizer(status: .granted),
            recorder: StubVoiceRecorder(),
            transcriber: emptyTranscriber
        )
        await emptyVM.start()
        let emptyResult = await emptyVM.stopAndTranscribe()
        XCTAssertNil(emptyResult)
        XCTAssertEqual(emptyVM.state.phase, .error)
        XCTAssertEqual(emptyVM.state.errorMessage, "No speech was detected.")
        XCTAssertEqual(emptyVM.state.errorAction, .retry)

        let staleVM = VoiceInputViewModel(
            permissionAuthorizer: StubVoicePermissionAuthorizer(status: .granted),
            recorder: StubVoiceRecorder(),
            transcriber: ControlledVoiceTranscriber(result: .success("new words"))
        )
        let originalDraft = VoiceDraftSnapshot(ownerKey: "t1", text: "Hello", selectionStart: 5, selectionEnd: 5, revision: 1)
        let mutatedDraft = VoiceDraftSnapshot(ownerKey: "t1", text: "Hello edited", selectionStart: 12, selectionEnd: 12, revision: 2)
        await staleVM.start(draftSnapshot: originalDraft)
        let staleResult = await staleVM.stopAndTranscribe(currentDraft: mutatedDraft)
        XCTAssertNil(staleResult)
        XCTAssertEqual(staleVM.state.phase, .error)
        XCTAssertTrue(staleVM.state.errorMessage?.contains("draft changed") == true)

        let failingRecorder = StubVoiceRecorder()
        await failingRecorder.configure(shouldFailStart: true)
        let failVM = VoiceInputViewModel(
            permissionAuthorizer: StubVoicePermissionAuthorizer(status: .granted),
            recorder: failingRecorder,
            transcriber: ControlledVoiceTranscriber()
        )
        await failVM.start()
        XCTAssertEqual(failVM.state.phase, .error)
        let cancelCount = await failingRecorder.cancelCount
        XCTAssertGreaterThanOrEqual(cancelCount, 1)

        // Spaceless language insertion omits added boundary spaces.
        let jpDraft = VoiceDraftSnapshot(ownerKey: "jp", text: "確認", selectionStart: 2, selectionEnd: 2, revision: 0)
        let jpCommit = VoiceTranscriptInserter.resolveCommit(
            captured: jpDraft,
            current: jpDraft,
            transcript: "完了",
            locale: "ja-JP"
        )
        XCTAssertEqual(jpCommit, .commit(text: "確認完了", cursor: 4))
    }

    // MARK: - 2. ConversationFind Matching, Wrap-Around & Unicode / Hangul

    func testConversationFindCaseInsensitiveMatchingAndWrapAroundNavigation() {
        let entries = [
            ConversationFindEntry(id: "m1", text: "Deploy the **Deployment** pipeline first."),
            ConversationFindEntry(id: "m2", text: "Second check without keyword."),
            ConversationFindEntry(id: "m3", text: "Final DEPLOY sign-off."),
        ]
        let vm = ConversationFindViewModel(entries: entries)

        // Empty query returns zero matches and blank counter.
        XCTAssertEqual(vm.matches.count, 0)
        XCTAssertEqual(vm.counterLabel, "")
        XCTAssertNil(vm.activeMatch)

        // Whitespace-only query stays empty.
        vm.updateQuery("   \t ")
        XCTAssertEqual(vm.matches.count, 0)
        XCTAssertEqual(vm.counterLabel, "")

        // Case-insensitive matches across markdown-stripped plain text; defaults to newest match (3 of 3).
        vm.updateQuery("deploy")
        XCTAssertEqual(vm.matches.count, 3)
        XCTAssertEqual(vm.activeIndex, 2)
        XCTAssertEqual(vm.counterLabel, "3 of 3")
        XCTAssertEqual(vm.activeMatch?.entryId, "m3")

        // Next wraps from 3 of 3 -> 1 of 3.
        let wrappedForward = vm.stepNext()
        XCTAssertEqual(wrappedForward?.entryId, "m1")
        XCTAssertEqual(wrappedForward?.occurrence, 0)
        XCTAssertEqual(vm.counterLabel, "1 of 3")

        // Previous wraps from 1 of 3 -> 3 of 3.
        let wrappedBackward = vm.stepPrevious()
        XCTAssertEqual(wrappedBackward?.entryId, "m3")
        XCTAssertEqual(vm.counterLabel, "3 of 3")

        // Previous steps 3 -> 2 -> 1.
        _ = vm.stepPrevious()
        XCTAssertEqual(vm.counterLabel, "2 of 3")
        XCTAssertEqual(vm.activeMatch?.entryId, "m1")
        XCTAssertEqual(vm.activeMatch?.occurrence, 1)

        // Zero matches reports "0 of 0" and proper status string.
        vm.updateQuery("nonexistent-token")
        XCTAssertEqual(vm.matches.count, 0)
        XCTAssertEqual(vm.counterLabel, "0 of 0")
        XCTAssertEqual(vm.statusMessage(hasOlderHistory: false), "No results")
        XCTAssertEqual(vm.statusMessage(hasOlderHistory: true), "No results in loaded messages")

        // Clear resets query and matches.
        vm.clearQuery()
        XCTAssertEqual(vm.query, "")
        XCTAssertEqual(vm.counterLabel, "")
    }

    func testConversationFindUnicodeHangulApostropheSigmaAndTurkishDotSafety() {
        // Hangul precomposed (NFC) + decomposed (NFD) + mixed Korean/English.
        let nfc = "배포 확인 후 테스트를 실행하세요. 배포 완료!"
        let nfdQuery = "배포".decomposedStringWithCanonicalMapping
        let hangulEntries = [
            ConversationFindEntry(id: "ko1", text: nfc),
            ConversationFindEntry(id: "ko2", text: "GOAT 2 모바일 음성 입력 배포 점검"),
        ]
        let hangulMatches = ConversationFindEngine.findMatches(in: hangulEntries, query: nfdQuery)
        XCTAssertEqual(hangulMatches.count, 3)
        XCTAssertEqual(hangulMatches.map(\.entryId), ["ko1", "ko1", "ko2"])

        let excerpt = ConversationFindEngine.excerpt(for: hangulMatches[2], radius: 8)
        XCTAssertEqual(excerpt.match, "배포")
        XCTAssertTrue(excerpt.before.contains("입력 "))
        XCTAssertTrue(excerpt.after.contains(" 점검"))

        // Non-overlapping repeated substring ("aaaa" with "aa" -> 2 matches at 0 and 2).
        let overlap = ConversationFindEngine.findOccurrences(in: "aaaa", query: "aa")
        XCTAssertEqual(overlap.map(\.offset), [0, 2])

        // Curly apostrophe folding (`don’t` / `don‘t` == `don't`).
        let apostrophes = ConversationFindEngine.findOccurrences(in: "don't don’t don‘t", query: "don’t")
        XCTAssertEqual(apostrophes.map(\.offset), [0, 6, 12])

        // Greek final sigma folding (`ΟΣ ος οσ` with `Σ` -> 3 matches).
        let sigma = ConversationFindEngine.findOccurrences(in: "ΟΣ ος οσ", query: "Σ")
        XCTAssertEqual(sigma.map(\.offset), [1, 4, 7])

        // Turkish dotted İ + emoji prefix preserves character offsets cleanly.
        let turkish = ConversationFindEngine.findOccurrences(in: "📍 İstanbul ıstanbul i\u{0307}stanbul", query: "istanbul")
        XCTAssertEqual(turkish.map(\.offset), [2, 20])
    }

    // MARK: - 3. ThreadBoard Post, Resolve, Urgent Filter & Stale-Load Cancellation

    func testThreadBoardPostResolveUrgentFilterAndIdempotentRetry() async {
        final class RequestCounter: @unchecked Sendable {
            private let lock = NSLock()
            private var value = 0

            func nextID() -> String {
                lock.lock()
                defer { lock.unlock() }
                value += 1
                return "req-\(value)"
            }
        }

        let snapshot = PreviewThreadBoardService.sampleSnapshot(threadID: "thr_board_1")
        let service = ControlledThreadBoardService(snapshots: [snapshot])
        let counter = RequestCounter()
        let vm = ThreadBoardViewModel(
            threadID: "thr_board_1",
            service: service,
            idGenerator: { counter.nextID() }
        )

        await vm.load()
        XCTAssertEqual(vm.snapshot?.boardID, "brd_thr_board_1")
        XCTAssertEqual(vm.urgentEscalations.count, 1)
        XCTAssertEqual(vm.actionableAttentionCount, 2) // evt_14 (urgent) + evt_15 (question)

        // Urgent filter isolates urgent posts only.
        vm.selectedFilter = .urgent
        XCTAssertEqual(vm.filteredPosts.map(\.id), ["evt_14"])

        // Post fails first, preserves draft, then retries with the SAME clientRequestID!
        await service.setFailNextPost(true)
        vm.draft.body = "Escalate signing certificate renewal"
        vm.draft.isUrgent = true
        let firstAttempt = await vm.submitDraft()
        XCTAssertFalse(firstAttempt)
        XCTAssertNotNil(vm.actionErrorMessage)
        XCTAssertEqual(vm.draft.body, "Escalate signing certificate renewal")

        let secondAttempt = await vm.submitDraft()
        XCTAssertTrue(secondAttempt)
        XCTAssertNil(vm.actionErrorMessage)
        XCTAssertEqual(vm.draft.body, "")
        let requestIDs = await service.recordedClientRequestIDs
        XCTAssertEqual(requestIDs, ["req-1", "req-1"])
        XCTAssertEqual(vm.urgentEscalations.count, 2)

        // Resolve original urgent post updates urgentEscalations & Resolved filter.
        let resolved = await vm.resolvePost(id: "evt_14")
        XCTAssertTrue(resolved)
        XCTAssertEqual(vm.urgentEscalations.count, 1)
        vm.selectedFilter = .resolved
        XCTAssertTrue(vm.filteredPosts.contains(where: { $0.id == "evt_14" && $0.isResolved }))

        // Resolve remaining urgent posts via resolveAllUrgent.
        let clearedCount = await vm.resolveAllUrgent()
        XCTAssertEqual(clearedCount, 1)
        XCTAssertTrue(vm.urgentEscalations.isEmpty)
    }

    func testThreadBoardStaleLoadCancellationDiscardsEarlierThreadResponse() async {
        let slowSnapshot = PreviewThreadBoardService.sampleSnapshot(threadID: "thr_slow")
        let fastSnapshot = ThreadBoardSnapshot(
            boardID: "brd_thr_fast",
            threadID: "thr_fast",
            title: "Fast Target Board",
            posts: [
                ThreadBoardPost(
                    id: "evt_fast_1",
                    seq: 1,
                    authorID: "bmb_fast",
                    authorName: "@fast-lane",
                    kind: .update,
                    body: "Fast board loaded cleanly",
                    isUrgent: false,
                    isResolved: false
                ),
            ]
        )

        let service = ControlledThreadBoardService(snapshots: [slowSnapshot, fastSnapshot])
        await service.gateFetch(for: "thr_slow")

        let vm = ThreadBoardViewModel(threadID: "thr_slow", service: service)
        let slowLoadTask = Task { await vm.load() }
        await service.waitUntilFetchStarts(for: "thr_slow")

        // Switch thread while the slow load is still suspended in flight.
        await vm.switchThread(to: "thr_fast")
        XCTAssertEqual(vm.snapshot?.threadID, "thr_fast")
        XCTAssertEqual(vm.snapshot?.title, "Fast Target Board")

        // Now release the stale slow fetch; it must NOT clobber thr_fast.
        await service.releaseFetch(for: "thr_slow")
        await slowLoadTask.value

        XCTAssertEqual(vm.threadID, "thr_fast")
        XCTAssertEqual(vm.snapshot?.threadID, "thr_fast")
        XCTAssertEqual(vm.snapshot?.title, "Fast Target Board")
    }

    func testThreadBoardStaleDepartedNonUrgentAskExcludedFromActionableCount() async {
        let snapshot = ThreadBoardSnapshot(
            boardID: "brd_stale_test",
            threadID: "thr_stale_test",
            title: "Stale Attention Check",
            posts: [
                ThreadBoardPost(
                    id: "evt_stale_ask",
                    seq: 1,
                    authorID: "bmb_gone",
                    authorName: "@departed-worker",
                    kind: .question,
                    body: "Old question after worker left",
                    isUrgent: false,
                    isResolved: false,
                    isAuthorDepartedOrDone: true
                ),
                ThreadBoardPost(
                    id: "evt_urgent_departed",
                    seq: 2,
                    authorID: "bmb_gone",
                    authorName: "@departed-worker",
                    kind: .urgent,
                    body: "Emergency escalation never goes stale",
                    isUrgent: true,
                    isResolved: false,
                    isAuthorDepartedOrDone: true
                ),
            ]
        )
        let vm = ThreadBoardViewModel(
            threadID: "thr_stale_test",
            service: ControlledThreadBoardService(snapshots: [snapshot])
        )
        await vm.load()

        XCTAssertEqual(vm.actionableAttentionCount, 1)
        vm.selectedFilter = .unresolved
        XCTAssertEqual(vm.filteredPosts.map(\.id), ["evt_urgent_departed"])
    }

    // MARK: - 4. NativeDesignGateTests Compliance on Wave 11C Files

    func testWave11CSourcesPassNativeDesignGateWithZeroViolations() throws {
        let root = NativeDesignGateTests.sourcesDirectory
        let wave11CFiles = [
            "Features/VoiceInput/VoiceInputModels.swift",
            "Features/VoiceInput/VoiceInputViewModel.swift",
            "Features/VoiceInput/VoiceInputBarView.swift",
            "Features/ConversationFind/ConversationFindModels.swift",
            "Features/ConversationFind/ConversationFindBarView.swift",
            "Features/ThreadBoard/ThreadBoardModels.swift",
            "Features/ThreadBoard/ThreadBoardViewModel.swift",
            "Features/ThreadBoard/ThreadBoardScreenView.swift",
        ]
        var allViolations: [String] = []
        for relative in wave11CFiles {
            let fileURL = root.appendingPathComponent(relative)
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            allViolations += try NativeDesignGateTests.violations(in: content, path: "Sources/\(relative)")
        }
        XCTAssertEqual(allViolations, [], "Wave 11C design gate violations:\n" + allViolations.joined(separator: "\n"))
    }

    // MARK: - 5. Opt-in 2x Light & Dark ImageRenderer Visual Proof

    func testRenderWave11CLightAndDarkImageRendererProof() async throws {
        guard let outputPath = ProcessInfo.processInfo.environment["GOAT_WAVE11C_SNAPSHOT_DIR"],
              !outputPath.isEmpty
        else {
            throw XCTSkip("Set GOAT_WAVE11C_SNAPSHOT_DIR to emit 2x Light/Dark ImageRenderer PNGs")
        }

        let directory = URL(fileURLWithPath: outputPath, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let voiceRecordingVM = VoiceInputViewModel(
            initialState: VoiceInputState(phase: .recording, location: .remote(label: "Mac Studio")),
            initialAudioLevels: [
                0.15, 0.28, 0.45, 0.62, 0.85, 0.72, 0.40, 0.30, 0.55, 0.90,
                0.76, 0.48, 0.25, 0.60, 0.82, 0.95, 0.70, 0.44, 0.32, 0.50,
                0.78, 0.64, 0.38, 0.22, 0.48, 0.74, 0.58, 0.35,
            ],
            initialElapsedSeconds: 14
        )
        let voiceDeniedVM = VoiceInputViewModel(
            initialState: VoiceInputState(
                phase: .permissionDenied,
                errorMessage: "Microphone access is required for voice input.",
                errorAction: .openSettings
            )
        )
        let voiceIdleVM = VoiceInputViewModel(
            initialState: VoiceInputState(
                phase: .idle,
                lastTranscript: "Deploy Wave 11C stacked PR after Xcode gate passes."
            )
        )

        let findEntries = (1...12).map { index in
            ConversationFindEntry(
                id: "msg_\(index)",
                text: "Build step \(index): Deploy verification passed on iOS 18 simulator (배포 확인 #\(index))."
            )
        }
        let findVM = ConversationFindViewModel(entries: findEntries, initialQuery: "Deploy")
        _ = findVM.selectMatch(at: 2) // "3 of 12"

        let boardVM = ThreadBoardViewModel(
            threadID: "thr_wave11c_ios",
            service: PreviewThreadBoardService()
        )
        await boardVM.load()

        var writtenCount = 0
        for (themeName, palette, scheme) in [
            ("light", GoatColorPalette.light, ColorScheme.light),
            ("dark", GoatColorPalette.dark, ColorScheme.dark),
        ] {
            let voiceShowcase = VStack(spacing: 12) {
                VoiceInputBarView(viewModel: voiceRecordingVM)
                VoiceInputBarView(viewModel: voiceDeniedVM)
                VoiceInputBarView(viewModel: voiceIdleVM, onInsertLastTranscript: { _ in })
            }
            .padding(16)
            .frame(width: 390)
            .background(palette.screen.color)
            .environment(\.goatPalette, palette)
            .environment(\.colorScheme, scheme)

            try writeImageRendererPNG(
                voiceShowcase,
                to: directory.appendingPathComponent("wave11c-voice-input-\(themeName)@2x.png")
            )
            writtenCount += 1

            let findShowcase = VStack(spacing: 12) {
                ConversationFindBarView(
                    viewModel: findVM,
                    olderHistory: ConversationFindOlderHistory(hasMore: true, isLoading: false),
                    onLoadOlder: {},
                    onSearchHistory: { _ in }
                )
            }
            .padding(16)
            .frame(width: 390, height: 124)
            .background(palette.screen.color)
            .environment(\.goatPalette, palette)
            .environment(\.colorScheme, scheme)

            try writeHostedSnapshotPNG(
                findShowcase,
                size: CGSize(width: 390, height: 124),
                scheme: scheme,
                to: directory.appendingPathComponent("wave11c-conversation-find-\(themeName)@2x.png")
            )
            writtenCount += 1

            let boardShowcase = ThreadBoardScreenView(viewModel: boardVM, onClose: {})
                .frame(width: 390, height: 1120)
                .environment(\.goatPalette, palette)
                .environment(\.colorScheme, scheme)

            try writeHostedSnapshotPNG(
                boardShowcase,
                size: CGSize(width: 390, height: 1120),
                scheme: scheme,
                to: directory.appendingPathComponent("wave11c-thread-board-\(themeName)@2x.png")
            )
            writtenCount += 1
        }

        XCTAssertEqual(writtenCount, 6)
    }

    private func writeImageRendererPNG<V: View>(_ view: V, to url: URL) throws {
        #if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else {
            XCTFail("ImageRenderer produced nil CGImage for \(url.lastPathComponent)")
            return
        }
        try writeCGImage(cgImage, to: url)
        #else
        _ = view
        _ = url
        throw XCTSkip("ImageIO unavailable on this platform")
        #endif
    }

    private func writeHostedSnapshotPNG<V: View>(_ view: V, size: CGSize, scheme: ColorScheme, to url: URL) throws {
        #if canImport(UIKit)
        let controller = UIHostingController(rootView: view)
        controller.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        controller.safeAreaRegions = []
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = controller.overrideUserInterfaceStyle
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.frame = window.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            controller.view.layer.render(in: ctx.cgContext)
        }
        let data = try XCTUnwrap(image.pngData())
        try data.write(to: url)
        window.isHidden = true
        #elseif canImport(AppKit)
        _ = NSApplication.shared
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = hosting.appearance
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25))
        hosting.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width * 2),
                pixelsHigh: Int(size.height * 2),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )
        )
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let cgImage = try XCTUnwrap(rep.cgImage)
        try writeCGImage(cgImage, to: url)
        window.orderOut(nil)
        #else
        try writeImageRendererPNG(view, to: url)
        #endif
    }

    #if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
    private func writeCGImage(_ cgImage: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            XCTFail("Failed to create PNG destination at \(url.path)")
            return
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination), "Failed to finalize PNG at \(url.path)")
    }
    #endif
}
