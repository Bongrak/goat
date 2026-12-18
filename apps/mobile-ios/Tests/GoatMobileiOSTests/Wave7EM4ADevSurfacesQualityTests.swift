import Foundation
import XCTest
@testable import GoatMobileiOSCore

final class Wave7EM4ADevSurfacesQualityTests: XCTestCase {
    // MARK: - P0-1 & P0-2: Terminal Palette Tokens & Tab Status WCAG Contrast

    func testTerminalPaletteExtensionTokensAndCanvasContrastMeetWCAGAA() {
        for palette in [GoatColorPalette.light, GoatColorPalette.dark] {
            XCTAssertEqual(palette.terminalBorder.hexString, "#2F2F2F")

            let ansiTokens = [
                palette.terminalAnsiRed,
                palette.terminalAnsiGreen,
                palette.terminalAnsiYellow,
                palette.terminalAnsiBlue,
                palette.terminalAnsiMagenta,
                palette.terminalAnsiCyan,
            ]
            for token in ansiTokens {
                XCTAssertGreaterThanOrEqual(
                    token.contrastRatio(against: palette.terminalCanvas),
                    4.5,
                    "ANSI token \(token.hexString) must meet WCAG AA >= 4.5:1 on terminalCanvas \(palette.terminalCanvas.hexString)"
                )
            }
        }
    }

    func testTerminalTabStatusIndicatorFollowsPhil02SilenceAndWCAGAAContrast() {
        let palettes: [(String, GoatColorPalette)] = [
            ("Light", .light),
            ("Dark", .dark),
        ]

        for (label, palette) in palettes {
            // PHIL-02: Healthy default states (.running, .starting) show NO status dot.
            XCTAssertNil(palette.terminalTabStatusIndicatorColor(for: .running, isSelected: true))
            XCTAssertNil(palette.terminalTabStatusIndicatorColor(for: .running, isSelected: false))
            XCTAssertNil(palette.terminalTabStatusIndicatorColor(for: .starting, isSelected: true))
            XCTAssertNil(palette.terminalTabStatusIndicatorColor(for: .starting, isSelected: false))

            // Abnormal states surface with WCAG AA >= 4.5:1 contrast on both selected (primary) and unselected (groupedCard) tabs.
            let abnormal: [TerminalStatus] = [.reconnecting, .error, .closed, .exited]
            for status in abnormal {
                let selectedColor = palette.terminalTabStatusIndicatorColor(for: status, isSelected: true)
                XCTAssertNotNil(selectedColor, "\(label) selected tab should show indicator for \(status)")
                if let selectedColor {
                    XCTAssertGreaterThanOrEqual(
                        selectedColor.contrastRatio(against: palette.primary),
                        4.5,
                        "\(label) selected tab indicator for \(status) (\(selectedColor.hexString)) fails AA against \(palette.primary.hexString)"
                    )
                }

                let unselectedColor = palette.terminalTabStatusIndicatorColor(for: status, isSelected: false)
                XCTAssertNotNil(unselectedColor, "\(label) unselected tab should show indicator for \(status)")
                if let unselectedColor {
                    XCTAssertGreaterThanOrEqual(
                        unselectedColor.contrastRatio(against: palette.groupedCard),
                        4.5,
                        "\(label) unselected tab indicator for \(status) (\(unselectedColor.hexString)) fails AA against \(palette.groupedCard.hexString)"
                    )
                }
            }
        }
    }

    // MARK: - P0-3: ANSI SGR Index Cursor (256-color, Truecolor, Bold Off, 30/37/97, \r Overwrite)

    func testAnsiParserConsumes256ColorAndTruecolorWithoutMisinterpretingArguments() {
        // 38;5;196 (256-color bright red) followed by 48;2;0;1;32 (background RGB containing 0=reset, 1=bold, 32=green!)
        // Previously, iterating blindly caused `0` to reset color, `1` to enable bold, and `32` to turn foreground green.
        let spans = TerminalAnsiParser.parse("\u{1B}[38;5;196;48;2;0;1;32mALERT\u{1B}[0m")
        XCTAssertEqual(spans.count, 1)
        XCTAssertEqual(spans[0], TerminalStyledSpan(text: "ALERT", color: .red, isBold: false))

        // 38;2;0;220;120 (truecolor green) contains `0` as R — must NOT reset color, and must map to green!
        let truecolor = TerminalAnsiParser.parse("\u{1B}[1;38;2;0;220;120mOK\u{1B}[0m")
        XCTAssertEqual(truecolor, [TerminalStyledSpan(text: "OK", color: .green, isBold: true)])

        // 48;5;31 (256-color background with index 31) must NOT turn foreground red!
        let bg256 = TerminalAnsiParser.parse("\u{1B}[36;48;5;31mCYAN\u{1B}[0m")
        XCTAssertEqual(bg256, [TerminalStyledSpan(text: "CYAN", color: .cyan, isBold: false)])

        // Colon subparameter syntax (38:5:196, 48:2::0:1:32) also parses safely
        let colonExtended = TerminalAnsiParser.parse("\u{1B}[38:5:196;48:2::0:1:32mCOLON\u{1B}[0m")
        XCTAssertEqual(colonExtended, [TerminalStyledSpan(text: "COLON", color: .red, isBold: false)])
    }

    func testAnsiParserSupportsSGR22BoldOffAnd30_37_97AndCarriageReturnOverwrite() {
        // SGR 22 disables bold while preserving active foreground color
        let boldOff = TerminalAnsiParser.parse("\u{1B}[1;33mWARN\u{1B}[22m plain-yellow\u{1B}[0m")
        XCTAssertEqual(boldOff.count, 2)
        XCTAssertEqual(boldOff[0], TerminalStyledSpan(text: "WARN", color: .yellow, isBold: true))
        XCTAssertEqual(boldOff[1], TerminalStyledSpan(text: " plain-yellow", color: .yellow, isBold: false))

        // SGR 30 -> muted, SGR 37 / 97 -> standard
        let blacksAndWhites = TerminalAnsiParser.parse("\u{1B}[30mdim\u{1B}[37mwhite\u{1B}[97mbright")
        XCTAssertEqual(blacksAndWhites.count, 3)
        XCTAssertEqual(blacksAndWhites[0], TerminalStyledSpan(text: "dim", color: .muted, isBold: false))
        XCTAssertEqual(blacksAndWhites[1], TerminalStyledSpan(text: "white", color: .standard, isBold: false))
        XCTAssertEqual(blacksAndWhites[2], TerminalStyledSpan(text: "bright", color: .standard, isBold: false))

        // Carriage return (\r) normalizes progress-bar overwrites while preserving trailing CRLF lines
        let overwrite = TerminalAnsiParser.parse("Downloading 10%\rDownloading 50%\r\u{1B}[32mDone\u{1B}[0m")
        XCTAssertEqual(overwrite, [TerminalStyledSpan(text: "Done", color: .green, isBold: false)])

        let trailingCR = TerminalAnsiParser.parse("hello world\r")
        XCTAssertEqual(trailingCR, [TerminalStyledSpan(text: "hello world", color: .standard, isBold: false)])
    }

    // MARK: - P0-4 & P1-5: Empty Enter, FIFO Quick Key Serialization, Ctrl Modifier, Memoized Cache, Auto-Scroll

    @MainActor
    func testTerminalAllowsEmptyEnterAndSerializesRapidQuickKeysInFIFOOrder() async {
        let client = Wave7EControlledDevClient()
        let vm = TerminalViewModel(threadID: "thr-ios-scaffold", client: client)
        await vm.load()

        // Empty Enter submits "\r" to interactive PTY prompts
        vm.commandInput = ""
        await vm.submitCommand()
        XCTAssertEqual(client.recordedTerminalInputs, ["\r"])

        // Pause first quick key, fire 3 rapid quick keys while first is in-flight -> zero dropped, strict FIFO order
        client.pauseNextTerminalInput()
        let t1 = Task { await vm.sendQuickKey(.arrowUp) }
        await client.waitUntilTerminalInputPaused()
        XCTAssertTrue(vm.isSendingInput)

        let t2 = Task { await vm.sendQuickKey(.arrowDown) }
        while vm.pendingInputCount < 1 {
            await Task.yield()
        }
        let t3 = Task { await vm.sendQuickKey(.ctrlC) }
        while vm.pendingInputCount < 2 {
            await Task.yield()
        }

        client.resumePausedTerminalInput()
        _ = await (t1.value, t2.value, t3.value)

        XCTAssertEqual(
            client.recordedTerminalInputs,
            [
                "\r",
                TerminalQuickKey.arrowUp.sequence,
                TerminalQuickKey.arrowDown.sequence,
                TerminalQuickKey.ctrlC.sequence,
            ]
        )
        XCTAssertFalse(vm.isSendingInput)

        // All quick keys expose spoken VoiceOver labels instead of raw glyph arrows
        for key in TerminalQuickKey.allCases {
            XCTAssertFalse(key.accessibilityLabel.isEmpty)
        }
        XCTAssertEqual(TerminalQuickKey.arrowUp.accessibilityLabel, "Arrow up")
        XCTAssertEqual(TerminalQuickKey.ctrlC.accessibilityLabel, "Control C")
    }

    @MainActor
    func testTerminalCtrlModifierMemoizedAnsiCacheCopyAndAutoScrollState() async {
        let client = Wave7EControlledDevClient()
        let vm = TerminalViewModel(threadID: "thr-ios-scaffold", client: client)
        await vm.load()

        // One-shot Ctrl modifier transforms single ASCII letter into control byte and resets itself
        XCTAssertEqual(TerminalCtrlModifier.controlSequence(for: "d"), "\u{04}")
        XCTAssertEqual(TerminalCtrlModifier.controlSequence(for: "L"), "\u{0C}")
        XCTAssertEqual(TerminalCtrlModifier.controlSequence(for: "z"), "\u{1A}")
        XCTAssertNil(TerminalCtrlModifier.controlSequence(for: "ls -la"))

        vm.isCtrlModifierActive = true
        vm.commandInput = "l"
        await vm.submitCommand()
        XCTAssertEqual(client.recordedTerminalInputs, ["\u{0C}"])
        XCTAssertFalse(vm.isCtrlModifierActive)

        // Memoized ANSI cache parses each (id, text) once
        let cache = TerminalAnsiParseCache(maxEntries: 16)
        let line = TerminalOutputLine(id: "ln-1", text: "\u{1B}[32mhello\u{1B}[0m")
        _ = cache.spans(for: line)
        _ = cache.spans(for: line)
        XCTAssertEqual(cache.parseCount, 1)

        // Copy strips ANSI escapes cleanly
        let copied = vm.copyScrollback()
        XCTAssertNotNil(copied)
        XCTAssertFalse(copied?.contains("\u{1B}") ?? true)
        XCTAssertEqual(vm.lastCopiedText, copied)

        // Auto-scroll state stops hijacking when user scrolled up, resumes on bottom or user input
        var autoScroll = TerminalAutoScrollState()
        XCTAssertTrue(autoScroll.didReceiveNewOutput())
        autoScroll.userScrolledAway()
        XCTAssertFalse(autoScroll.isFollowingBottom)
        XCTAssertFalse(autoScroll.didReceiveNewOutput())
        XCTAssertTrue(autoScroll.didSendUserInput())
        XCTAssertTrue(autoScroll.isFollowingBottom)
        autoScroll.userScrolledAway()
        autoScroll.reachedBottom()
        XCTAssertTrue(autoScroll.didReceiveNewOutput())
    }

    // MARK: - P0-8: Bidirectional File Preview Pagination & Stale-Response Guards

    @MainActor
    func testFilesBrowserBidirectionalPaginationAndStaleResponseGuards() async {
        let client = Wave7EControlledDevClient()
        client.installMultiPageFile(path: "docs/long.txt", totalLines: 450)
        let vm = FilesBrowserViewModel(threadID: "thr-ios-scaffold", client: client)

        await vm.load()
        await vm.openFilePreview(path: "docs/long.txt")
        if case .loaded(let page1) = vm.previewState {
            XCTAssertEqual(page1.slice?.startLine, 1)
            XCTAssertEqual(page1.slice?.endLine, 200)
            XCTAssertFalse(vm.canLoadPreviousPreviewPage)
            XCTAssertTrue(vm.canLoadNextPreviewPage)
        } else {
            return XCTFail("Expected page 1 loaded")
        }

        // Advance to page 2 (201..400), then go BACK to page 1 (1..200) — never trapped!
        await vm.loadNextPreviewPage()
        if case .loaded(let page2) = vm.previewState {
            XCTAssertEqual(page2.slice?.startLine, 201)
            XCTAssertEqual(page2.slice?.endLine, 400)
            XCTAssertTrue(vm.canLoadPreviousPreviewPage)
            XCTAssertTrue(vm.canLoadNextPreviewPage)
        } else {
            return XCTFail("Expected page 2 loaded")
        }

        await vm.loadPreviousPreviewPage()
        if case .loaded(let backToPage1) = vm.previewState {
            XCTAssertEqual(backToPage1.slice?.startLine, 1)
            XCTAssertEqual(backToPage1.slice?.endLine, 200)
            XCTAssertFalse(vm.canLoadPreviousPreviewPage)
            XCTAssertTrue(vm.canLoadNextPreviewPage)
        } else {
            return XCTFail("Expected return to page 1")
        }

        // Stale-response guard: closing preview while a preview request is in-flight must NOT reopen it
        client.pauseNextFilePreview()
        let stalePreviewTask = Task { await vm.openFilePreview(path: "README.md") }
        await client.waitUntilFilePreviewPaused()
        vm.closePreview()
        XCTAssertEqual(vm.previewState, .idle)
        XCTAssertNil(vm.selectedFilePath)
        client.resumePausedFilePreview()
        await stalePreviewTask.value
        XCTAssertEqual(vm.previewState, .idle)
        XCTAssertNil(vm.selectedFilePath)

        // Stale-response guard: clearing search while searchFiles is in-flight must NOT repopulate results
        client.pauseNextFileSearch()
        vm.searchQuery = "GoatTokens"
        let staleSearchTask = Task { await vm.executeSearch(for: "GoatTokens") }
        await client.waitUntilFileSearchPaused()
        vm.searchQuery = ""
        vm.clearSearchResults()
        client.resumePausedFileSearch()
        await staleSearchTask.value
        XCTAssertTrue(vm.searchResults.isEmpty)
        XCTAssertFalse(vm.isSearching)
    }

    // MARK: - P0-8: Diff Comment-Fetch Isolation & Stale-Response Guard

    @MainActor
    func testDiffViewerIsolatesReviewCommentsFailureAndGuardsStaleScopeResponses() async {
        let client = Wave7EControlledDevClient()
        client.failDiffReviewComments = true
        let vm = DiffViewerViewModel(threadID: "thr-ios-scaffold", client: client)

        await vm.load()
        // Diff file MUST still load even though review comments RPC threw!
        if case .loaded(let detail) = vm.fileState {
            XCTAssertEqual(detail.summary.path, "apps/mobile-ios/Sources/DesignSystem/GoatTokens.swift")
            XCTAssertFalse(detail.hunks.isEmpty)
        } else {
            XCTFail("Review comments failure must not fail diff file load; got \(vm.fileState)")
        }
        XCTAssertTrue(vm.reviewComments.isEmpty)
        XCTAssertNotNil(vm.commentsWarningMessage)

        // Stale-response guard: switching scope while an older file diff is in-flight drops the stale file
        client.failDiffReviewComments = false
        client.pauseNextDiffFileLoad()
        let staleFileTask = Task { await vm.loadFile(path: "apps/mobile-ios/Sources/Features/Terminal/TerminalViewModel.swift") }
        await client.waitUntilDiffFileLoadPaused()

        await vm.selectScope(.staged)
        XCTAssertEqual(vm.selectedScope, .staged)
        XCTAssertEqual(vm.selectedFilePath, "apps/mobile-ios/Sources/DesignSystem/GoatTokens.swift")

        client.resumePausedDiffFileLoad()
        await staleFileTask.value
        XCTAssertEqual(vm.selectedScope, .staged)
        XCTAssertEqual(vm.selectedFilePath, "apps/mobile-ios/Sources/DesignSystem/GoatTokens.swift")
    }

    // MARK: - P0-9: PR Action Feedback Tone & Human-Readable Check Conclusion Labels

    @MainActor
    func testPullRequestsHumanReadableConclusionLabelsActionToneAndCloseDetailStaleGuard() async {
        // Human-readable labels (never "Timedout" or "Actionrequired")
        XCTAssertEqual(PrCheckConclusion.timedOut.displayLabel, "Timed out")
        XCTAssertEqual(PrCheckConclusion.actionRequired.displayLabel, "Action required")
        XCTAssertEqual(PrCheckConclusion.success.displayLabel, "Passed")
        XCTAssertEqual(PrCheckConclusion.failure.displayLabel, "Failed")
        XCTAssertEqual(PrCheckConclusion.pending.displayLabel, "Pending")
        XCTAssertEqual(PrCheckConclusion.cancelled.displayLabel, "Cancelled")
        XCTAssertEqual(PrCheckConclusion.skipped.displayLabel, "Skipped")
        XCTAssertEqual(PrCheckConclusion.neutral.displayLabel, "Neutral")

        let client = Wave7EControlledDevClient()
        let vm = PullRequestsViewModel(client: client)
        await vm.load()
        await vm.openDetail(prID: "pr-6436")

        // Watch / merge success uses .success tone (NEVER amber .warning!)
        await vm.toggleWatch(prID: "pr-6436", currentlyWatched: true)
        XCTAssertEqual(vm.actionMessageTone, .success)

        // Client-side validation failure uses .warning tone
        vm.reviewFeedbackDraft = "   "
        vm.requestChangesConfirmation()
        XCTAssertEqual(vm.actionMessageTone, .warning)

        // Merge success uses .success tone
        vm.selectedMergeMethod = .squash
        vm.requestMergeConfirmation()
        await vm.confirmPendingAction()
        XCTAssertEqual(vm.actionMessageTone, .success)

        // Stale-response guard: closing detail while openDetail is in-flight must NOT reopen detailState
        client.pauseNextPrDetailLoad()
        let staleDetailTask = Task { await vm.openDetail(prID: "pr-6437") }
        await client.waitUntilPrDetailLoadPaused()
        vm.closeDetail()
        XCTAssertEqual(vm.detailState, .idle)
        XCTAssertNil(vm.selectedPrID)
        client.resumePausedPrDetailLoad()
        await staleDetailTask.value
        XCTAssertEqual(vm.detailState, .idle)
        XCTAssertNil(vm.selectedPrID)
    }
}

// MARK: - Deterministic Async Gate Client for Concurrency & Fault-Injection Tests

private final class AsyncPauseGate: @unchecked Sendable {
    private let lock = NSLock()
    private var shouldPause = false
    private var isPaused = false
    private var resumeEarly = false
    private var pauseContinuation: CheckedContinuation<Void, Never>?
    private var pausedWaiter: CheckedContinuation<Void, Never>?

    func arm() {
        lock.withLock {
            shouldPause = true
            isPaused = false
            resumeEarly = false
        }
    }

    func pauseIfArmed() async {
        let active = lock.withLock { () -> Bool in
            if shouldPause {
                shouldPause = false
                return true
            }
            return false
        }
        guard active else { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            let (resumeNow, waiter) = lock.withLock { () -> (Bool, CheckedContinuation<Void, Never>?) in
                let w = pausedWaiter
                pausedWaiter = nil
                if resumeEarly {
                    resumeEarly = false
                    isPaused = false
                    return (true, w)
                }
                isPaused = true
                pauseContinuation = cont
                return (false, w)
            }
            waiter?.resume()
            if resumeNow {
                cont.resume()
            }
        }
    }

    func waitUntilPaused() async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            let already = lock.withLock { () -> Bool in
                if isPaused { return true }
                pausedWaiter = cont
                return false
            }
            if already {
                cont.resume()
            }
        }
    }

    func resume() {
        let cont = lock.withLock { () -> CheckedContinuation<Void, Never>? in
            if let current = pauseContinuation {
                pauseContinuation = nil
                isPaused = false
                return current
            }
            resumeEarly = true
            return nil
        }
        cont?.resume()
    }
}

private final class Wave7EControlledDevClient: GoatCoreClientProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private let inner = PreviewGoatCoreClient()
    private let terminalInputGate = AsyncPauseGate()
    private let filePreviewGate = AsyncPauseGate()
    private let fileSearchGate = AsyncPauseGate()
    private let diffFileGate = AsyncPauseGate()
    private let prDetailGate = AsyncPauseGate()

    private var _recordedTerminalInputs: [String] = []
    private var _failDiffReviewComments = false

    var recordedTerminalInputs: [String] {
        lock.withLock { _recordedTerminalInputs }
    }

    var failDiffReviewComments: Bool {
        get { lock.withLock { _failDiffReviewComments } }
        set { lock.withLock { _failDiffReviewComments = newValue } }
    }

    func pauseNextTerminalInput() { terminalInputGate.arm() }
    func waitUntilTerminalInputPaused() async { await terminalInputGate.waitUntilPaused() }
    func resumePausedTerminalInput() { terminalInputGate.resume() }

    func pauseNextFilePreview() { filePreviewGate.arm() }
    func waitUntilFilePreviewPaused() async { await filePreviewGate.waitUntilPaused() }
    func resumePausedFilePreview() { filePreviewGate.resume() }

    func pauseNextFileSearch() { fileSearchGate.arm() }
    func waitUntilFileSearchPaused() async { await fileSearchGate.waitUntilPaused() }
    func resumePausedFileSearch() { fileSearchGate.resume() }

    func pauseNextDiffFileLoad() { diffFileGate.arm() }
    func waitUntilDiffFileLoadPaused() async { await diffFileGate.waitUntilPaused() }
    func resumePausedDiffFileLoad() { diffFileGate.resume() }

    func pauseNextPrDetailLoad() { prDetailGate.arm() }
    func waitUntilPrDetailLoadPaused() async { await prDetailGate.waitUntilPaused() }
    func resumePausedPrDetailLoad() { prDetailGate.resume() }

    func installMultiPageFile(path: String, totalLines: Int) {
        let lines = (1...totalLines).map { FileLineItem(lineNumber: $0, text: "line \($0)") }
        let meta = FilePreviewMetaItem(
            path: path,
            totalBytes: UInt64(totalLines * 12),
            totalLines: totalLines,
            isBinary: false,
            truncated: totalLines > 200
        )
        let slice = FileLineSliceItem(
            path: path,
            startLine: 1,
            endLine: totalLines,
            totalLines: totalLines,
            isBinary: false,
            hasMore: false,
            lines: lines
        )
        inner.lock.withLock {
            inner.devSurfaces.filePreviews[path] = FilePreviewResult(meta: meta, slice: slice, syntaxHint: "text")
        }
    }

    // MARK: - Forwarding + Gated Overrides

    func loadWorkspaceSnapshot() async throws -> WorkspaceSnapshot { try await inner.loadWorkspaceSnapshot() }
    func selectMachine(id: String) async throws -> WorkspaceSnapshot { try await inner.selectMachine(id: id) }
    func reconnectMachine(id: String) async throws -> MachineSummary { try await inner.reconnectMachine(id: id) }
    func removeMachine(id: String) async throws -> WorkspaceSnapshot { try await inner.removeMachine(id: id) }
    func pairMachine(input: PairingMethodInput) async throws -> MachineSummary { try await inner.pairMachine(input: input) }
    func launchBotPrompt(botID: String, prompt: String, modelID: String?) async throws -> ThreadSummary {
        try await inner.launchBotPrompt(botID: botID, prompt: prompt, modelID: modelID)
    }
    func searchThreads(query: ThreadSearchQuery) async throws -> ThreadPageResult { try await inner.searchThreads(query: query) }
    func setThreadPinned(threadID: String, isPinned: Bool) async throws -> ThreadSummary {
        try await inner.setThreadPinned(threadID: threadID, isPinned: isPinned)
    }
    func setThreadArchived(threadID: String, isArchived: Bool) async throws -> ThreadSummary {
        try await inner.setThreadArchived(threadID: threadID, isArchived: isArchived)
    }
    func resolveDecision(decisionID: String, action: InboxDecisionAction) async throws {
        try await inner.resolveDecision(decisionID: decisionID, action: action)
    }
    func answerDecision(decisionID: String, answer: String) async throws {
        try await inner.answerDecision(decisionID: decisionID, answer: answer)
    }
    func snoozeInboxItem(itemID: String, durationLabel: String) async throws {
        try await inner.snoozeInboxItem(itemID: itemID, durationLabel: durationLabel)
    }
    func unsnoozeInboxItem(itemID: String) async throws { try await inner.unsnoozeInboxItem(itemID: itemID) }
    func markInboxItemRead(itemID: String) async throws { try await inner.markInboxItemRead(itemID: itemID) }
    func markAllInboxRead() async throws { try await inner.markAllInboxRead() }
    func loadThreadDetail(threadID: String, machineID: String?) async throws -> ThreadDetailSnapshot {
        try await inner.loadThreadDetail(threadID: threadID, machineID: machineID)
    }
    func sendMessage(
        threadID: String,
        text: String,
        attachments: [ComposerAttachmentItem],
        configuration: ComposerConfiguration?
    ) async throws -> ThreadMessageItem {
        try await inner.sendMessage(threadID: threadID, text: text, attachments: attachments, configuration: configuration)
    }
    func stopThreadRun(threadID: String) async throws -> ThreadDetailSnapshot { try await inner.stopThreadRun(threadID: threadID) }
    func updateComposerConfiguration(threadID: String, configuration: ComposerConfiguration) async throws -> ComposerConfiguration {
        try await inner.updateComposerConfiguration(threadID: threadID, configuration: configuration)
    }
    func queueOutboxMessage(threadID: String, text: String, attachments: [ComposerAttachmentItem]) async throws -> OutboxMessageEntry {
        try await inner.queueOutboxMessage(threadID: threadID, text: text, attachments: attachments)
    }
    func retryOutboxMessage(entryID: String) async throws -> ThreadMessageItem {
        try await inner.retryOutboxMessage(entryID: entryID)
    }
    func cancelOutboxMessage(entryID: String) async throws { try await inner.cancelOutboxMessage(entryID: entryID) }
    func loadLibrarySettings(identity: GoatAppIdentity) async throws -> LibrarySettingsSnapshot {
        try await inner.loadLibrarySettings(identity: identity)
    }
    func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async throws -> NotificationPrivacyMode {
        try await inner.updateNotificationPrivacy(mode)
    }
    func updateAppearancePreference(_ preference: AppearancePreference) async throws -> AppearancePreference {
        try await inner.updateAppearancePreference(preference)
    }
    func clearVolatileCache() async throws -> StorageCacheBreakdown { try await inner.clearVolatileCache() }

    func loadDiffSnapshot(threadID: String?, scope: DiffScope) async throws -> DiffSnapshot {
        try await inner.loadDiffSnapshot(threadID: threadID, scope: scope)
    }
    func loadDiffFile(threadID: String?, scope: DiffScope, path: String) async throws -> DiffFileDetail {
        await diffFileGate.pauseIfArmed()
        return try await inner.loadDiffFile(threadID: threadID, scope: scope, path: path)
    }
    func toggleDiffFileReviewed(threadID: String?, scope: DiffScope, path: String) async throws -> Bool {
        try await inner.toggleDiffFileReviewed(threadID: threadID, scope: scope, path: path)
    }
    func loadDiffReviewComments(threadID: String?, path: String) async throws -> [PrReviewCommentItem] {
        if failDiffReviewComments {
            throw GoatCoreError.rpcFailure(message: "Review comment service unreachable")
        }
        return try await inner.loadDiffReviewComments(threadID: threadID, path: path)
    }

    func loadFilesSnapshot(threadID: String?, dirPath: String) async throws -> FilesSnapshot {
        try await inner.loadFilesSnapshot(threadID: threadID, dirPath: dirPath)
    }
    func setDirectoryExpanded(threadID: String?, dirPath: String, expanded: Bool) async throws -> FilesSnapshot {
        try await inner.setDirectoryExpanded(threadID: threadID, dirPath: dirPath, expanded: expanded)
    }
    func loadFilePreview(threadID: String?, path: String, startLine: Int, endLine: Int) async throws -> FilePreviewResult {
        await filePreviewGate.pauseIfArmed()
        return try await inner.loadFilePreview(threadID: threadID, path: path, startLine: startLine, endLine: endLine)
    }
    func searchFiles(threadID: String?, query: String, limit: Int) async throws -> [FileSearchMatchItem] {
        await fileSearchGate.pauseIfArmed()
        return try await inner.searchFiles(threadID: threadID, query: query, limit: limit)
    }
    func invalidateFilePath(threadID: String?, path: String) async throws -> FilesSnapshot {
        try await inner.invalidateFilePath(threadID: threadID, path: path)
    }

    func loadTerminalSnapshot(threadID: String?) async throws -> TerminalSnapshot {
        try await inner.loadTerminalSnapshot(threadID: threadID)
    }
    func selectTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        try await inner.selectTerminalSession(sessionID: sessionID)
    }
    func createTerminalSession(threadID: String?, cwd: String?, title: String?) async throws -> TerminalSessionItem {
        try await inner.createTerminalSession(threadID: threadID, cwd: cwd, title: title)
    }
    func sendTerminalInput(sessionID: String, input: String) async throws -> TerminalSessionItem {
        await terminalInputGate.pauseIfArmed()
        lock.withLock { _recordedTerminalInputs.append(input) }
        return try await inner.sendTerminalInput(sessionID: sessionID, input: input)
    }
    func clearTerminalScrollback(sessionID: String) async throws -> TerminalSessionItem {
        try await inner.clearTerminalScrollback(sessionID: sessionID)
    }
    func reconnectTerminalSession(sessionID: String) async throws -> TerminalSessionItem {
        try await inner.reconnectTerminalSession(sessionID: sessionID)
    }
    func closeTerminalSession(sessionID: String) async throws -> TerminalSnapshot {
        try await inner.closeTerminalSession(sessionID: sessionID)
    }

    func loadPullRequests(filter: PrFilter) async throws -> PrSnapshot {
        try await inner.loadPullRequests(filter: filter)
    }
    func loadPullRequestDetail(prID: String) async throws -> PrDetailItem {
        await prDetailGate.pauseIfArmed()
        return try await inner.loadPullRequestDetail(prID: prID)
    }
    func setPullRequestWatched(prID: String, watched: Bool) async throws -> PrSummaryItem {
        try await inner.setPullRequestWatched(prID: prID, watched: watched)
    }
    func performPullRequestAction(prID: String, action: PrActionKind) async throws -> PrDetailItem {
        try await inner.performPullRequestAction(prID: prID, action: action)
    }
}
