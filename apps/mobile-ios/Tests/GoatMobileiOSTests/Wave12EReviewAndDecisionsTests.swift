import Foundation
import XCTest
@testable import GoatMobileiOSCore

// Wave 12E-iOS: native port of the shipped RN PR inline review, decision history and prompt links (origin/goat2).

private final class IDSequence: @unchecked Sendable {
    private let lock = NSLock()
    private var next = 0

    func make() -> String {
        lock.lock()
        defer { lock.unlock() }
        next += 1
        return "draft-\(next)"
    }
}

/// Wraps the preview service and can hold one submit, reply or resolve call open until the test releases it.
private actor GatedReviewService: PRInlineReviewService {
    enum Operation { case submit, reply, resolve }

    let inner: PreviewPRInlineReviewService
    private let gated: Operation?
    private var started: [Operation: Int] = [:]
    private var waiters: [CheckedContinuation<Bool, Never>] = []
    private var gate: CheckedContinuation<Void, Never>?
    private var released = false

    init(inner: PreviewPRInlineReviewService = PreviewPRInlineReviewService(), gating operation: Operation?) {
        self.inner = inner
        self.gated = operation
    }

    func calls(_ operation: Operation) -> Int { started[operation, default: 0] }

    /// True once the gated call is open; false after a bounded 5 s wait, so wrong code fails instead of hanging.
    func waitUntilGatedCallStarted() async -> Bool {
        if let gated, started[gated, default: 0] > 0 { return true }
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            await self?.expireWaiters()
        }
        defer { timeout.cancel() }
        return await withCheckedContinuation { waiters.append($0) }
    }

    private func expireWaiters() {
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume(returning: false) }
    }

    func release() {
        released = true
        gate?.resume()
        gate = nil
    }

    private func enter(_ operation: Operation) async {
        started[operation, default: 0] += 1
        guard operation == gated else { return }
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume(returning: true) }
        if !released { await withCheckedContinuation { gate = $0 } }
    }

    func loadReviewContext(prID: String) async throws -> PRInlineReviewContext {
        try await inner.loadReviewContext(prID: prID)
    }

    func submitReview(prID: String, submission: PRReviewSubmission) async throws {
        await enter(.submit)
        try await inner.submitReview(prID: prID, submission: submission)
    }

    func replyToThread(prID: String, threadID: String, body: String) async throws -> ReviewThreadComment {
        await enter(.reply)
        return try await inner.replyToThread(prID: prID, threadID: threadID, body: body)
    }

    func setThreadResolved(prID: String, threadID: String, resolved: Bool) async throws -> ReviewThread {
        await enter(.resolve)
        return try await inner.setThreadResolved(prID: prID, threadID: threadID, resolved: resolved)
    }
}

/// Holds the first decision load open so a later load can finish first.
private actor GatedDecisionService: DecisionHistoryService {
    let inner: PreviewDecisionHistoryService
    private var calls = 0
    private var firstStarted: CheckedContinuation<Bool, Never>?
    private var hasFirstStarted = false
    private var gate: CheckedContinuation<Void, Never>?

    init(inner: PreviewDecisionHistoryService = PreviewDecisionHistoryService()) {
        self.inner = inner
    }

    /// Bounded like the review gate: false after 5 s without the first load.
    func waitUntilFirstLoadStarted() async -> Bool {
        if hasFirstStarted { return true }
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            await self?.expireFirstStarted()
        }
        defer { timeout.cancel() }
        return await withCheckedContinuation { firstStarted = $0 }
    }

    private func expireFirstStarted() {
        firstStarted?.resume(returning: false)
        firstStarted = nil
    }

    func releaseFirstLoad() {
        gate?.resume()
        gate = nil
    }

    func loadTargets() async -> DecisionHistoryTargets { await inner.loadTargets() }

    func loadDecisions(environmentID: String, includeClosed: Bool, limit: Int) async throws -> DecisionHistoryPage {
        calls += 1
        if calls == 1 {
            hasFirstStarted = true
            firstStarted?.resume(returning: true)
            firstStarted = nil
            await withCheckedContinuation { gate = $0 }
        }
        return try await inner.loadDecisions(environmentID: environmentID, includeClosed: includeClosed, limit: limit)
    }
}

final class Wave12EReviewAndDecisionsTests: XCTestCase {
    private let samplePath = "apps/mobile-ios/Sources/Features/Inbox/InboxViewModel.swift"
    private let head = PreviewPRInlineReviewService.sampleHeadSHA

    private func line(_ kind: DiffLineKind, _ old: Int?, _ new: Int?, _ content: String) -> DiffLineItem {
        DiffLineItem(kind: kind, oldLine: old, newLine: new, content: content)
    }

    private func target(_ lines: [DiffLineItem], _ start: Int, _ end: Int, path: String = "src/a.swift") -> ReviewLineTarget {
        ReviewLineTarget(sectionID: "git:branch-range", sectionTitle: "Changes", filePath: path, lines: lines, startIndex: start, endIndex: end)
    }

    // MARK: - Review positions, range selection and markup

    func testReviewPositionMapsLineRowsAndLabelsTheOldSide() {
        XCTAssertEqual(ReviewPosition.from(line: line(.addition, nil, 43, "x")), .added(newLine: 43))
        XCTAssertEqual(ReviewPosition.from(line: line(.deletion, 43, nil, "x")), .deleted(oldLine: 43))
        XCTAssertEqual(ReviewPosition.from(line: line(.context, 44, 46, "x")), .context(oldLine: 44, newLine: 46, side: .right))
        XCTAssertNil(ReviewPosition.from(line: line(.noNewline, nil, nil, "\\ No newline at end of file")))
        XCTAssertNil(ReviewPosition.from(line: line(.addition, nil, nil, "x")))
        XCTAssertEqual(ReviewPosition.added(newLine: 43).label, "Line 43")
        XCTAssertEqual(ReviewPosition.deleted(oldLine: 7).label, "Old line 7")
        XCTAssertEqual(ReviewPosition.context(oldLine: 4, newLine: 9, side: .left).label, "Old line 4")
        XCTAssertEqual(ReviewPosition.context(oldLine: 4, newLine: 9, side: .right).label, "Line 9")
    }

    func testRangeSelectionKeepsThePendingStartAndOpensTheSheetOnlyForAPlainTap() {
        let lines = [line(.context, 1, 1, "a"), line(.addition, nil, 2, "b"), line(.addition, nil, 3, "c"), line(.noNewline, nil, nil, "\\")]
        let start = ReviewPendingRange(sectionID: "s", sectionTitle: "Changes", filePath: "a.swift", lines: lines, lineIndex: 2)
        var selection = ReviewLineSelection.empty.longPress(start)
        XCTAssertNil(selection.target)
        XCTAssertEqual(selection.actionTitle, "Select range end")

        // Same line: one-line target, pending kept, bar still asks for the range end.
        var tap = selection.tap(sectionID: "s", sectionTitle: "Changes", filePath: "a.swift", lines: lines, lineIndex: 2)
        XCTAssertFalse(tap.opensComposer)
        XCTAssertEqual(tap.selection.pending, start)
        XCTAssertEqual(tap.selection.actionTitle, "Select range end")

        // Another line in the same file: inclusive range in either order, pending kept, no sheet yet.
        tap = selection.tap(sectionID: "s", sectionTitle: "Changes", filePath: "a.swift", lines: lines, lineIndex: 0)
        XCTAssertFalse(tap.opensComposer)
        XCTAssertEqual(tap.selection.target?.startIndex, 0)
        XCTAssertEqual(tap.selection.target?.endIndex, 2)
        XCTAssertNotNil(tap.selection.pending)
        XCTAssertEqual(tap.selection.actionTitle, "Comment on 1 to 3")
        selection = tap.selection

        // A tap in another file drops the range and opens the sheet on that line.
        tap = selection.tap(sectionID: "s", sectionTitle: "Changes", filePath: "b.swift", lines: lines, lineIndex: 1)
        XCTAssertTrue(tap.opensComposer)
        XCTAssertNil(tap.selection.pending)
        XCTAssertEqual(tap.selection.target?.startIndex, 1)
        XCTAssertNil(tap.selection.actionTitle, "A one-line target is not a range")

        // A '\ No newline' row is not a line row.
        let ignored = ReviewLineSelection.empty.tap(sectionID: "s", sectionTitle: "Changes", filePath: "a.swift", lines: lines, lineIndex: 3)
        XCTAssertEqual(ignored.selection, .empty)
        XCTAssertFalse(ignored.opensComposer)
        let ignoredStart = ReviewPendingRange(sectionID: "s", sectionTitle: "Changes", filePath: "a.swift", lines: lines, lineIndex: 3)
        XCTAssertEqual(ReviewLineSelection.empty.longPress(ignoredStart), .empty)
    }

    func testRangeLabelsComposerLabelsAndSelectedHunk() {
        let lines = [
            line(.context, 42, 42, "ctx"),
            line(.deletion, 43, nil, "old"),
            line(.addition, nil, 43, "new1"),
            line(.addition, nil, 44, "new2"),
            line(.addition, nil, 45, "new3"),
        ]
        XCTAssertEqual(ReviewRangeFormatting.rangeLabel(target(lines, 2, 4)), "+43 to +45")
        XCTAssertEqual(ReviewRangeFormatting.rangeLabel(target(lines, 0, 1)), "42 to 43")
        XCTAssertEqual(ReviewRangeFormatting.rangeLabel(target(lines, 1, 1)), "-43")
        XCTAssertEqual(ReviewRangeFormatting.rangeLabel(target(lines, 1, 2)), "43")
        let decreasing = [line(.addition, nil, 10, "a"), line(.deletion, 3, nil, "b")]
        XCTAssertEqual(ReviewRangeFormatting.rangeLabel(target(decreasing, 0, 1)), "2 lines")
        let unnumbered = [line(.context, nil, nil, "x")]
        XCTAssertEqual(ReviewRangeFormatting.rangeLabel(target(unnumbered, 0, 0)), "line")

        XCTAssertEqual(ReviewRangeFormatting.composerLabel(target(lines, 0, 0)), "Line 42")
        XCTAssertEqual(ReviewRangeFormatting.composerLabel(target(unnumbered, 0, 0)), "File comment")
        XCTAssertEqual(ReviewRangeFormatting.composerLabel(target(lines, 2, 4)), "Lines 43-45")
        XCTAssertEqual(ReviewRangeFormatting.composerLabel(target(lines, 1, 2)), "2 lines selected")
        XCTAssertEqual(ReviewRangeFormatting.composerLabel(target(decreasing, 0, 1)), "2 lines selected")

        XCTAssertEqual(
            ReviewRangeFormatting.selectedDiff(target(lines, 1, 3)),
            "@@ -43,1 +43,2 @@\n-old\n+new1\n+new2"
        )
        XCTAssertEqual(ReviewRangeFormatting.selectedDiff(target(lines, 2, 2)), "@@ -0,0 +43,1 @@\n+new1")
        let blank = [line(.context, 5, 5, "")]
        XCTAssertEqual(ReviewRangeFormatting.selectedDiff(target(blank, 0, 0)), "@@ -5,1 +5,1 @@\n ")
    }

    func testReviewCommentPatchWrapsHunksAndKeepsTrailingBlankContext() {
        XCTAssertEqual(
            ReviewRangeFormatting.patch(filePath: "src\\a.swift", diff: "\n@@ -1,2 +1,2 @@\n-a\n+b\n \n"),
            "diff --git a/src/a.swift b/src/a.swift\n--- a/src/a.swift\n+++ b/src/a.swift\n@@ -1,2 +1,2 @@\n-a\n+b\n "
        )
        XCTAssertEqual(
            ReviewRangeFormatting.patch(filePath: "x", diff: "diff --git a/x b/x\n@@ -1 +1 @@\n-a\n+b\n"),
            "diff --git a/x b/x\n@@ -1 +1 @@\n-a\n+b"
        )
        XCTAssertEqual(ReviewRangeFormatting.patch(filePath: "x", diff: "  \n\n"), "")
        XCTAssertEqual(ReviewRangeFormatting.patch(filePath: "x", diff: "@@ -1 +1 @@\n+a", fenceLanguage: "ts"), "")
    }

    func testReviewCommentMarkupEscapesAttributesLengthensTheFenceAndRoundTrips() {
        let fence3 = String(repeating: "\u{60}", count: 3)
        let lines = [line(.addition, nil, 7, "let s = \"\(fence3)\""), line(.addition, nil, 8, "done")]
        let selected = ReviewLineTarget(
            sectionID: "turn:2",
            sectionTitle: "Turn \"2\" <a&b>",
            filePath: "src/q.swift",
            lines: lines,
            startIndex: 0,
            endIndex: 1
        )
        let markup = ReviewCommentMarkup.format(target: selected, comment: "  Quote this?  ")
        XCTAssertTrue(markup.contains("sectionTitle=\"Turn &quot;2&quot; &lt;a&amp;b&gt;\""))
        XCTAssertTrue(markup.contains("rangeLabel=\"+7 to +8\""))
        XCTAssertTrue(markup.contains("\n\(String(repeating: "\u{60}", count: 4))diff\n"), "Fence is one longer than the diff's backtick run")
        XCTAssertTrue(markup.hasSuffix("\n</review_comment>"))

        let parsed = ReviewCommentMarkup.parse("Before\n" + markup + "\nAfter")
        XCTAssertEqual(parsed.count, 1)
        let comment = try? XCTUnwrap(parsed.first)
        XCTAssertEqual(comment?.sectionID, "turn:2")
        XCTAssertEqual(comment?.sectionTitle, "Turn \"2\" <a&b>")
        XCTAssertEqual(comment?.filePath, "src/q.swift")
        XCTAssertEqual(comment?.startIndex, 0)
        XCTAssertEqual(comment?.endIndex, 1)
        XCTAssertEqual(comment?.text, "Quote this?")
        XCTAssertEqual(comment?.fenceLanguage, "diff")
        XCTAssertEqual(comment?.diff, "@@ -0,0 +7,2 @@\n+let s = \"\(fence3)\"\n+done")

        // The last fence is the diff; an earlier fence stays in the prose. Invalid blocks are skipped.
        let prose = "<review_comment sectionId=\"s\" filePath=\"f\" startIndex=\"3\" endIndex=\"1\">Use\n\(fence3)js\nx()\n\(fence3)\nthen\n\(fence3)diff\n+y\n\(fence3)\n</review_comment>"
        let invalid = "<review_comment filePath=\"f\" startIndex=\"1\" endIndex=\"2\">x</review_comment>"
        let negative = "<review_comment sectionId=\"s\" filePath=\"f\" startIndex=\"-1\" endIndex=\"2\">x</review_comment>"
        let both = ReviewCommentMarkup.parse(prose + invalid + negative)
        XCTAssertEqual(both.count, 1)
        XCTAssertEqual(both.first?.text, "Use\n\(fence3)js\nx()\n\(fence3)\nthen")
        XCTAssertEqual(both.first?.diff, "+y")
        XCTAssertEqual(both.first?.startIndex, 1)
        XCTAssertEqual(both.first?.endIndex, 3)
        XCTAssertEqual(both.first?.sectionTitle, "Review")
        XCTAssertEqual(both.first?.rangeLabel, "line")
    }

    // MARK: - PR review rules

    private func pending(_ id: String, head: String? = nil, position: ReviewPosition = .added(newLine: 43), body: String = "Nit") -> PendingReviewComment {
        PendingReviewComment(id: id, path: samplePath, position: position, headSHA: head ?? self.head, code: "code", body: body)
    }

    func testCanSubmitMatchesTheReviewSheetRules() {
        let open = PRReviewPermissions()
        let forgejo = PRReviewPermissions(summaryRequiredVerdicts: [.requestChanges])
        let empty = PendingReviewDraft()
        let withComment = PendingReviewDraft(comments: [pending("a")])
        let withSummary = PendingReviewDraft(summary: "  Looks good  ")

        XCTAssertTrue(PRReviewRules.canSubmit(draft: empty, verdict: .approve, headSHA: head, permissions: open))
        XCTAssertFalse(PRReviewRules.canSubmit(draft: empty, verdict: .comment, headSHA: head, permissions: open))
        XCTAssertFalse(PRReviewRules.canSubmit(draft: PendingReviewDraft(summary: "   "), verdict: .comment, headSHA: head, permissions: open))
        XCTAssertTrue(PRReviewRules.canSubmit(draft: withComment, verdict: .comment, headSHA: head, permissions: open))
        XCTAssertTrue(PRReviewRules.canSubmit(draft: withSummary, verdict: .requestChanges, headSHA: head, permissions: open))
        XCTAssertFalse(PRReviewRules.canSubmit(draft: empty, verdict: .requestChanges, headSHA: head, permissions: open))
        XCTAssertTrue(PRReviewRules.canSubmit(draft: withComment, verdict: .requestChanges, headSHA: head, permissions: open))
        // Forgejo needs a summary to request changes, even with line comments; approve stays allowed.
        XCTAssertFalse(PRReviewRules.canSubmit(draft: withComment, verdict: .requestChanges, headSHA: head, permissions: forgejo))
        XCTAssertTrue(PRReviewRules.canSubmit(draft: withSummary, verdict: .requestChanges, headSHA: head, permissions: forgejo))
        XCTAssertTrue(PRReviewRules.canSubmit(draft: empty, verdict: .approve, headSHA: head, permissions: forgejo))
        XCTAssertTrue(PRReviewRules.summaryRequired(.requestChanges, permissions: forgejo))
        XCTAssertFalse(PRReviewRules.summaryRequired(.comment, permissions: forgejo))
        // A stale comment, a lost line-comment permission or no verdict blocks submit.
        let stale = PendingReviewDraft(summary: "x", comments: [pending("a", head: "old")])
        XCTAssertFalse(PRReviewRules.canSubmit(draft: stale, verdict: .approve, headSHA: head, permissions: open))
        let noInline = PRReviewPermissions(canInlineComment: false)
        XCTAssertFalse(PRReviewRules.canSubmit(draft: withComment, verdict: .approve, headSHA: head, permissions: noInline))
        XCTAssertTrue(PRReviewRules.canSubmit(draft: empty, verdict: .approve, headSHA: head, permissions: noInline))
        XCTAssertFalse(PRReviewRules.canSubmit(draft: withSummary, verdict: nil, headSHA: head, permissions: open))

        let approveOnly = PRReviewPermissions(verdicts: [.approve, .comment])
        XCTAssertEqual(PRReviewRules.offeredVerdicts(approveOnly), [.comment, .approve])
        XCTAssertEqual(PRReviewRules.effectiveVerdict(requested: .requestChanges, permissions: approveOnly), .comment)
        XCTAssertNil(PRReviewRules.effectiveVerdict(requested: .comment, permissions: PRReviewPermissions(verdicts: [])))
        XCTAssertEqual(ReviewVerdict.requestChanges.rawValue, "request-changes")
        XCTAssertEqual(ReviewVerdict.requestChanges.prEvent, .requestChanges)
    }

    func testReviewSheetCopyAndEntries() {
        XCTAssertEqual(PRReviewRules.submitTitle(verdict: .approve, isBusy: false), "Approve")
        XCTAssertEqual(PRReviewRules.submitTitle(verdict: .requestChanges, isBusy: false), "Request changes")
        XCTAssertEqual(PRReviewRules.submitTitle(verdict: .comment, isBusy: false), "Submit review")
        XCTAssertEqual(PRReviewRules.submitTitle(verdict: .approve, isBusy: true), "Submitting…")
        XCTAssertEqual(PRReviewRules.summaryPlaceholder(summaryRequired: true), "Summary required to request changes…")
        XCTAssertEqual(PRReviewRules.summaryPlaceholder(summaryRequired: false), "Summarize your review…")
        XCTAssertEqual(PRReviewRules.pendingCountLabel(1), "1 pending line comment")
        XCTAssertEqual(PRReviewRules.pendingCountLabel(3), "3 pending line comments")
        XCTAssertEqual(PRReviewRules.reviewSubtitle(number: 6472, headSHA: head), "#6472 · reviewing 4f1c2a9")
        XCTAssertEqual(PRReviewRules.reviewSubtitle(number: 6472, headSHA: nil), "#6472")
        XCTAssertEqual(PRReviewRules.submitEntryTitle(pendingCount: 2, permissions: PRReviewPermissions()), "Submit review · 2")
        XCTAssertEqual(PRReviewRules.submitEntryTitle(pendingCount: 0, permissions: PRReviewPermissions()), "Submit review")
        XCTAssertNil(PRReviewRules.submitEntryTitle(pendingCount: 2, permissions: PRReviewPermissions(verdicts: [])))
        XCTAssertEqual(PRReviewRules.lineCommentLabel(isReplacingDraft: false), "Add review comment")
        XCTAssertEqual(PRReviewRules.lineCommentLabel(isReplacingDraft: true), "Move draft to this line")
        XCTAssertEqual(
            PRReviewRules.lineCommentsBlockedMessage(changeRequestSingular: "merge request"),
            "You can no longer submit line comments on this merge request. Your drafts are kept here."
        )
        XCTAssertEqual(PRReviewRules.inlineCommentTitle(isEditing: true), "Edit review comment")
        XCTAssertEqual(PRReviewRules.inlineCommentSubtitle(number: 6472, position: .deleted(oldLine: 3)), "#6472 · Old line 3")
        XCTAssertEqual(PRReviewRules.saveTitle(isBusy: false), "Save draft")
    }

    func testClearSubmittedDropsOnlyUnchangedCommentsAndSummary() {
        let a = pending("a")
        let b = pending("b", body: "Second")
        let submitted = PendingReviewDraft(summary: "Ship it", comments: [a, b])
        var edited = b
        edited.body = "Second, edited while sending"
        var moved = a
        moved.oldPath = "old/Inbox.swift"
        let current = PendingReviewDraft(summary: "Ship it now", comments: [moved, edited, pending("c")])
        let cleared = PendingReviewDraft.clearSubmitted(current: current, submitted: submitted)
        XCTAssertEqual(cleared.summary, "Ship it now")
        XCTAssertEqual(cleared.comments.map(\.id), ["a", "b", "c"], "Changed comments (body or oldPath) survive")
        let same = PendingReviewDraft.clearSubmitted(current: submitted, submitted: submitted)
        XCTAssertEqual(same, PendingReviewDraft())
    }

    func testAnnotationsAnchorBySideAndHideOutdatedAndOtherHeadDrafts() {
        let lines = PreviewPRInlineReviewService.sampleContext.files[0].hunks[0].lines
        let threads = [
            ReviewThread(id: "right", path: samplePath, line: 43, side: .right, comments: []),
            ReviewThread(id: "left", path: samplePath, line: 43, side: .left, comments: []),
            ReviewThread(id: "outdated", path: samplePath, line: 42, isOutdated: true, comments: []),
            ReviewThread(id: "file", path: samplePath, line: nil, comments: []),
            ReviewThread(id: "elsewhere", path: "other.swift", line: 43, comments: []),
        ]
        let drafts = [
            pending("deleted", position: .deleted(oldLine: 43)),
            pending("left-context", position: .context(oldLine: 44, newLine: 46, side: .left)),
            pending("old-head", head: "old"),
        ]
        let layout = ReviewAnnotationLayout.annotations(path: samplePath, lines: lines, threads: threads, drafts: drafts, headSHA: head)
        XCTAssertEqual(layout.fileLevel.map(\.id), ["discussion:file"])
        XCTAssertEqual(layout.byLineIndex[2]?.map(\.id), ["discussion:right"])
        XCTAssertEqual(layout.byLineIndex[1]?.map(\.id), ["discussion:left", "draft:deleted"])
        XCTAssertEqual(layout.byLineIndex[5]?.map(\.id), ["draft:left-context"])
        XCTAssertEqual(layout.byLineIndex.values.flatMap { $0 }.count, 4)
    }

    func testDiscussionCopy() {
        let thread = ReviewThread(
            id: "t",
            path: "a.swift",
            line: 9,
            isResolved: true,
            isOutdated: true,
            comments: [ReviewThreadComment(id: "1", authorLogin: "mina", body: "Why?", createdAtMs: 0)],
            commentCount: 4
        )
        XCTAssertEqual(ReviewDiscussionRules.annotationText(thread), "mina · Resolved\nWhy?\n4 comments · Tap to open")
        let anonymous = ReviewThread(id: "u", path: nil, line: nil, comments: [ReviewThreadComment(id: "1", authorLogin: nil, body: "Hi", createdAtMs: 0)])
        XCTAssertEqual(ReviewDiscussionRules.annotationText(anonymous), "Discussion\nHi\n1 comment · Tap to open")
        XCTAssertEqual(ReviewDiscussionRules.annotationLabel(anonymous), "file")
        XCTAssertEqual(ReviewDiscussionRules.statusLabel(thread), "Resolved · Outdated")
        XCTAssertEqual(ReviewDiscussionRules.resolveLabel(isResolved: true), "Unresolve")
        XCTAssertEqual(ReviewDiscussionRules.locationLabel(thread), "a.swift:9")
        XCTAssertNil(ReviewDiscussionRules.locationLabel(anonymous))
        XCTAssertEqual(ReviewDiscussionRules.draftAnnotationText(pending("x", body: "Hold one")), "Pending review · Tap to edit\nHold one")
        XCTAssertEqual(ReviewAndDecisionsFormatting.relativeTime(fromMs: 1_000_000, nowMs: 1_030_000), "<1m")
        XCTAssertEqual(ReviewAndDecisionsFormatting.relativeTime(fromMs: 0, nowMs: 5 * 60_000), "5m")
        XCTAssertEqual(ReviewAndDecisionsFormatting.relativeTime(fromMs: 0, nowMs: 3 * 3_600_000), "3h")
        XCTAssertEqual(ReviewAndDecisionsFormatting.relativeTime(fromMs: 0, nowMs: 50 * 3_600_000), "2d")
        XCTAssertEqual(ReviewAndDecisionsFormatting.relativeTime(fromMs: 10_000, nowMs: 0), "<1m")
    }

    // MARK: - PR inline review view model

    @MainActor
    private func loadedReviewModel(
        service: any PRInlineReviewService = PreviewPRInlineReviewService(),
        draft: PendingReviewDraft = PendingReviewDraft()
    ) async -> PRInlineReviewViewModel {
        let ids = IDSequence()
        let model = PRInlineReviewViewModel(prID: "pr-6472", service: service, draft: draft, makeID: { ids.make() })
        await model.load()
        return model
    }

    @MainActor
    func testTapOpensTheInlineCommentAndSaveAttachesAPendingComment() async throws {
        let model = PRInlineReviewViewModel(prID: "pr-6472", service: PreviewPRInlineReviewService())
        XCTAssertFalse(model.canCommentOnDiff, "No commenting before the diff loads")
        model.tapLine(path: samplePath, lineIndex: 2)
        XCTAssertNil(model.composer)

        await model.load()
        XCTAssertEqual(model.loadState, .loaded)
        XCTAssertEqual(model.selectedFilePath, samplePath)
        XCTAssertEqual(model.lines(for: samplePath).count, 7)
        XCTAssertTrue(model.canCommentOnDiff)
        XCTAssertEqual(model.submitEntryTitle, "Submit review")

        model.tapLine(path: samplePath, lineIndex: 2)
        XCTAssertEqual(model.selectedLine, ReviewSelectedLine(path: samplePath, lineIndex: 2))
        let composer = try XCTUnwrap(model.composer)
        XCTAssertEqual(composer.position, .added(newLine: 43))
        XCTAssertEqual(composer.headSHA, head)
        XCTAssertEqual(composer.code, "        guard busyItemIDs.insert(itemID).inserted else {")
        XCTAssertFalse(composer.isEditing)

        XCTAssertFalse(model.canSaveComment)
        XCTAssertFalse(model.saveComment(), "A blank body cannot save")
        model.updateComposerBody("   ")
        XCTAssertFalse(model.saveComment())
        model.updateComposerBody("Hold one request per item.")
        XCTAssertTrue(model.saveComment())
        XCTAssertNil(model.composer)
        XCTAssertEqual(model.draft.comments.count, 1)
        let saved = try XCTUnwrap(model.draft.comments.first)
        XCTAssertEqual(saved.path, samplePath)
        XCTAssertEqual(saved.position, .added(newLine: 43))
        XCTAssertEqual(saved.headSHA, head)
        XCTAssertEqual(saved.body, "Hold one request per item.")
        XCTAssertEqual(model.submitEntryTitle, "Submit review · 1")
        XCTAssertEqual(model.annotations(for: samplePath).byLineIndex[2]?.map(\.id), ["discussion:thread-1", "draft:\(saved.id)"])
    }

    @MainActor
    func testEditAndDeleteAPendingCommentFromItsAnnotation() async throws {
        let model = await loadedReviewModel()
        model.tapLine(path: samplePath, lineIndex: 5)
        model.updateComposerBody("First")
        XCTAssertTrue(model.saveComment())
        let saved = try XCTUnwrap(model.draft.comments.first)

        model.openAnnotation(.draft(saved))
        let editor = try XCTUnwrap(model.composer)
        XCTAssertTrue(editor.isEditing)
        XCTAssertEqual(editor.commentID, saved.id)
        XCTAssertEqual(editor.body, "First")
        model.updateComposerBody("First, edited")
        XCTAssertTrue(model.saveComment())
        XCTAssertEqual(model.draft.comments.map(\.body), ["First, edited"])
        XCTAssertEqual(model.draft.comments.map(\.id), [saved.id])

        model.openAnnotation(.draft(model.draft.comments[0]))
        model.cancelComposer()
        XCTAssertNil(model.composer)
        XCTAssertEqual(model.draft.comments.count, 1)

        model.openAnnotation(.draft(model.draft.comments[0]))
        model.deleteComposerDraft()
        XCTAssertNil(model.composer)
        XCTAssertTrue(model.draft.comments.isEmpty)
    }

    @MainActor
    func testLongPressSelectsWithoutOpeningAndCopiesTheLine() async throws {
        let model = await loadedReviewModel()
        model.longPressLine(path: samplePath, lineIndex: 5)
        XCTAssertEqual(model.selectedLine, ReviewSelectedLine(path: samplePath, lineIndex: 5))
        XCTAssertNil(model.composer)
        XCTAssertEqual(model.lineCommentLabel, "Add review comment")
        XCTAssertEqual(model.copySelectedLine(), "        defer { busyItemIDs.remove(itemID) }")
        XCTAssertEqual(model.lastCopiedLine, "        defer { busyItemIDs.remove(itemID) }")
        model.commentOnSelectedLine()
        XCTAssertEqual(model.composer?.position, .context(oldLine: 44, newLine: 46, side: .right))

        model.selectFile("apps/mobile-ios/README.md")
        XCTAssertEqual(model.selectedFilePath, "apps/mobile-ios/README.md")
        XCTAssertNil(model.selectedLine)
    }

    @MainActor
    func testCommentingNeedsTheInlinePermission() async {
        var context = PreviewPRInlineReviewService.sampleContext
        context = PRInlineReviewContext(
            prID: context.prID,
            number: context.number,
            repository: context.repository,
            title: context.title,
            headSHA: context.headSHA,
            files: context.files,
            threads: context.threads,
            permissions: PRReviewPermissions(canInlineComment: false)
        )
        let model = await loadedReviewModel(service: PreviewPRInlineReviewService(context: context))
        XCTAssertFalse(model.canCommentOnDiff)
        model.tapLine(path: samplePath, lineIndex: 2)
        XCTAssertEqual(model.selectedLine, ReviewSelectedLine(path: samplePath, lineIndex: 2))
        XCTAssertNil(model.composer)
    }

    @MainActor
    func testStaleDraftBlocksSubmitAndMovesToTheCurrentLine() async throws {
        let outdated = pending("draft-old", head: "0000000aaaa", body: "Old note")
        let model = await loadedReviewModel(draft: PendingReviewDraft(summary: "Ready", comments: [outdated]))
        model.selectVerdict(.approve)
        XCTAssertTrue(model.isStale)
        XCTAssertFalse(model.canSubmit)
        XCTAssertNil(model.annotations(for: samplePath).byLineIndex.values.flatMap { $0 }.first { $0.id == "draft:draft-old" })

        model.presentSubmitSheet()
        XCTAssertTrue(model.isSubmitSheetPresented)
        model.openPendingComment(id: "draft-old")
        XCTAssertFalse(model.isSubmitSheetPresented)
        XCTAssertEqual(model.replacingDraftID, "draft-old")
        XCTAssertEqual(model.selectedFilePath, samplePath)
        XCTAssertEqual(model.lineCommentLabel, "Move draft to this line")

        model.tapLine(path: samplePath, lineIndex: 3)
        let composer = try XCTUnwrap(model.composer)
        XCTAssertEqual(composer.commentID, "draft-old")
        XCTAssertTrue(composer.isEditing)
        XCTAssertEqual(composer.body, "Old note")
        XCTAssertEqual(composer.position, .added(newLine: 44))
        XCTAssertEqual(composer.headSHA, head)
        XCTAssertTrue(model.saveComment())
        XCTAssertNil(model.replacingDraftID)
        XCTAssertEqual(model.draft.comments.count, 1)
        XCTAssertEqual(model.draft.comments[0].id, "draft-old")
        XCTAssertEqual(model.draft.comments[0].headSHA, head)
        XCTAssertEqual(model.draft.comments[0].position, .added(newLine: 44))
        XCTAssertFalse(model.isStale)
        XCTAssertTrue(model.canSubmit)
    }

    @MainActor
    func testComposerRefusesToSaveAfterTheHeadMoves() async throws {
        let service = PreviewPRInlineReviewService()
        let model = await loadedReviewModel(service: service)
        model.tapLine(path: samplePath, lineIndex: 2)
        model.updateComposerBody("Note")
        var moved = PreviewPRInlineReviewService.sampleContext
        moved = PRInlineReviewContext(
            prID: moved.prID,
            number: moved.number,
            repository: moved.repository,
            title: moved.title,
            headSHA: "ffffffffffff",
            files: moved.files,
            threads: moved.threads,
            permissions: moved.permissions
        )
        await service.setContext(moved)
        await model.load()
        XCTAssertNotNil(model.composer)
        XCTAssertFalse(model.canSaveComment)
        XCTAssertFalse(model.saveComment())
        XCTAssertTrue(model.draft.comments.isEmpty)
    }

    @MainActor
    func testSubmitReviewSendsTheBatchAndClearsWhatWasSent() async throws {
        let service = PreviewPRInlineReviewService()
        let model = await loadedReviewModel(service: service)
        model.tapLine(path: samplePath, lineIndex: 1)
        model.updateComposerBody("Why drop the busy flag?")
        XCTAssertTrue(model.saveComment())
        model.setSummary("Two notes.")
        model.selectVerdict(.requestChanges)
        model.presentSubmitSheet()
        XCTAssertEqual(model.effectiveVerdict, .requestChanges)
        XCTAssertTrue(model.canSubmit)

        let sent = await model.submitReview()
        XCTAssertTrue(sent)
        let submissions = await service.submissions
        XCTAssertEqual(submissions.count, 1)
        let submission = try XCTUnwrap(submissions.first)
        XCTAssertEqual(submission.verdict, .requestChanges)
        XCTAssertEqual(submission.body, "Two notes.")
        XCTAssertEqual(submission.expectedHeadSHA, head)
        XCTAssertEqual(
            submission.comments,
            [PRReviewSubmissionComment(path: samplePath, oldPath: nil, position: .deleted(oldLine: 43), body: "Why drop the busy flag?")]
        )
        XCTAssertEqual(model.draft, PendingReviewDraft())
        XCTAssertFalse(model.isSubmitSheetPresented)
        XCTAssertNil(model.submitError)
        XCTAssertFalse(model.isSubmitting)
    }

    @MainActor
    func testSubmitFailureKeepsDraftsAndShowsTheProviderMessage() async {
        let service = PreviewPRInlineReviewService()
        let model = await loadedReviewModel(service: service)
        model.tapLine(path: samplePath, lineIndex: 2)
        model.updateComposerBody("Nit")
        XCTAssertTrue(model.saveComment())
        model.presentSubmitSheet()

        await service.setForcedError(.rpcFailure(message: "The head moved. Reload the pull request."))
        var sent = await model.submitReview()
        XCTAssertFalse(sent)
        XCTAssertEqual(model.submitError, "The head moved. Reload the pull request.")
        XCTAssertEqual(model.draft.comments.count, 1)
        XCTAssertTrue(model.isSubmitSheetPresented)

        await service.setForcedError(.rpcFailure(message: "  "))
        sent = await model.submitReview()
        XCTAssertFalse(sent)
        XCTAssertEqual(model.submitError, "The provider could not complete this action. Try again.")

        await service.setForcedError(nil)
        sent = await model.submitReview()
        XCTAssertTrue(sent)
        XCTAssertNil(model.submitError)
    }

    @MainActor
    func testSubmitWithNothingToSendNeverCallsTheProvider() async {
        let service = PreviewPRInlineReviewService()
        let model = await loadedReviewModel(service: service)
        model.selectVerdict(.comment)
        XCTAssertFalse(model.canSubmit)
        let sent = await model.submitReview()
        XCTAssertFalse(sent)
        XCTAssertEqual(model.submitError, "Add your feedback and check your permissions before submitting.")
        let submissions = await service.submissions
        XCTAssertTrue(submissions.isEmpty)
    }

    @MainActor
    func testDoubleSubmitSendsOnceWhileTheFirstIsInFlight() async throws {
        let gated = GatedReviewService(gating: .submit)
        let model = await loadedReviewModel(service: gated)
        model.selectVerdict(.approve)
        model.presentSubmitSheet()

        let first = Task { await model.submitReview() }
        let gateOpened = await gated.waitUntilGatedCallStarted()
        XCTAssertTrue(gateOpened, "The gated call never reached the service")
        XCTAssertTrue(model.isSubmitting)
        let second = await model.submitReview()
        XCTAssertFalse(second, "A second tap while sending is ignored")
        model.selectVerdict(.comment)
        XCTAssertEqual(model.effectiveVerdict, .approve, "The verdict is locked while sending")
        await gated.release()
        let firstResult = await first.value
        XCTAssertTrue(firstResult)
        let calls = await gated.calls(.submit)
        XCTAssertEqual(calls, 1)
        let submissions = await gated.inner.submissions
        XCTAssertEqual(submissions.map(\.verdict), [.approve])
        XCTAssertFalse(model.isSubmitting)
    }

    @MainActor
    func testReplyAndResolveShareOneInFlightGuard() async throws {
        let gated = GatedReviewService(gating: .reply)
        let model = await loadedReviewModel(service: gated)
        model.openDiscussion(id: "thread-1")
        XCTAssertEqual(model.openDiscussion?.id, "thread-1")

        model.replyBody = "   "
        var posted = await model.postReply()
        XCTAssertFalse(posted, "A blank reply is not sent")

        model.replyBody = "Yes, a second tap waits."
        let reply = Task { await model.postReply() }
        let gateOpened = await gated.waitUntilGatedCallStarted()
        XCTAssertTrue(gateOpened, "The gated call never reached the service")
        XCTAssertTrue(model.isDiscussionBusy)
        let resolvedWhileBusy = await model.toggleResolved()
        XCTAssertFalse(resolvedWhileBusy)
        let secondReply = await model.postReply()
        XCTAssertFalse(secondReply)
        await gated.release()
        posted = await reply.value
        XCTAssertTrue(posted)
        let replyCalls = await gated.calls(.reply)
        XCTAssertEqual(replyCalls, 1)
        let resolveCalls = await gated.calls(.resolve)
        XCTAssertEqual(resolveCalls, 0)
        XCTAssertEqual(model.discussionNotice, "Reply posted.")
        XCTAssertEqual(model.replyBody, "")
        XCTAssertEqual(model.openDiscussion?.comments.map(\.body).last, "Yes, a second tap waits.")

        let resolved = await model.toggleResolved()
        XCTAssertTrue(resolved)
        XCTAssertEqual(model.openDiscussion?.isResolved, true)
        XCTAssertEqual(ReviewDiscussionRules.resolveLabel(isResolved: model.openDiscussion?.isResolved ?? false), "Unresolve")
        let annotation = model.annotations(for: samplePath).byLineIndex[2]?.first
        if case .discussion(let thread) = annotation {
            XCTAssertTrue(thread.isResolved)
        } else {
            XCTFail("The resolved discussion stays anchored")
        }
    }

    @MainActor
    func testDiscussionErrorsAndPermissions() async {
        let service = PreviewPRInlineReviewService()
        let model = await loadedReviewModel(service: service)
        model.openDiscussion(id: "thread-1")
        await service.setForcedError(.rpcFailure(message: "Comment rejected by the forge."))
        model.replyBody = "Hello"
        var posted = await model.postReply()
        XCTAssertFalse(posted)
        XCTAssertEqual(model.discussionError, "Comment rejected by the forge.")
        XCTAssertEqual(model.replyBody, "Hello", "A failed reply keeps the text")
        await service.setForcedError(.rpcFailure(message: ""))
        let resolved = await model.toggleResolved()
        XCTAssertFalse(resolved)
        XCTAssertEqual(model.discussionError, "The provider could not complete this action.")

        let base = PreviewPRInlineReviewService.sampleContext
        let readOnly = PRInlineReviewContext(
            prID: base.prID,
            number: base.number,
            repository: base.repository,
            title: base.title,
            headSHA: base.headSHA,
            files: base.files,
            threads: base.threads,
            permissions: PRReviewPermissions(canReply: false, canResolve: false)
        )
        let readOnlyService = PreviewPRInlineReviewService(context: readOnly)
        let locked = await loadedReviewModel(service: readOnlyService)
        locked.openDiscussion(id: "thread-1")
        locked.replyBody = "Hello"
        posted = await locked.postReply()
        XCTAssertFalse(posted)
        let lockedResolve = await locked.toggleResolved()
        XCTAssertFalse(lockedResolve)
        XCTAssertNil(locked.discussionError)

        model.openDiscussion(id: "missing")
        XCTAssertNil(model.openDiscussion)
        model.closeDiscussion()
        XCTAssertNil(model.openDiscussionID)
    }

    @MainActor
    func testLoadFailureShowsTheMessage() async {
        let service = PreviewPRInlineReviewService()
        await service.setForcedError(.environmentOffline(environmentID: "mac-studio"))
        let model = PRInlineReviewViewModel(prID: "pr-6472", service: service)
        await model.load()
        XCTAssertEqual(model.loadState, .failed("Machine mac-studio is offline."))
        XCTAssertFalse(model.canCommentOnDiff)
        XCTAssertNil(model.context)
    }

    // MARK: - Decision history

    func testDecisionHistoryRowCopy() throws {
        let items = try XCTUnwrap(PreviewDecisionHistoryService.samplePages["env-studio"]?.items)
        XCTAssertEqual(DecisionHistoryRules.profileLabel(" Owner "), "Owner")
        XCTAssertEqual(DecisionHistoryRules.profileLabel("readonly"), "Read-only")
        XCTAssertEqual(DecisionHistoryRules.profileLabel("READ-ONLY"), "Read-only")
        XCTAssertEqual(DecisionHistoryRules.profileLabel("qa-lead"), "Answer as: qa-lead")
        XCTAssertEqual(DecisionHistoryRules.statusLine(items[0]), "Open · Owner · Human response required · mac-studio")
        XCTAssertEqual(DecisionHistoryRules.statusLine(items[2]), "Expired · Read-only")
        XCTAssertEqual(
            DecisionHistoryRules.optionLine(items[0].options[0], recommendedOptionID: items[0].recommendedOptionID),
            "SQLite (recommended): One file, WAL mode"
        )
        XCTAssertEqual(DecisionHistoryRules.optionLine(items[0].options[1], recommendedOptionID: "sqlite"), "Plain files: No migrations")
        XCTAssertEqual(DecisionHistoryRules.optionLine(DecisionHistoryOption(id: "a", label: "A"), recommendedOptionID: nil), "A")
        XCTAssertEqual(DecisionHistoryRules.answeredLine(items[1]), "Answered: Squash · Jun")
        XCTAssertNil(DecisionHistoryRules.answeredLine(items[0]))
        let raw = DecisionHistoryItem(id: "r", title: "t", context: "c", status: .answered, requiredProfile: "owner", answer: "use files", answeredBy: "jun")
        XCTAssertEqual(DecisionHistoryRules.answeredLine(raw), "Answered: use files · jun")
        let expires = try XCTUnwrap(
            DecisionHistoryRules.expiresLine(items[0], locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)
        )
        XCTAssertTrue(expires.hasPrefix("Expires 12/20/2025"), expires)
        XCTAssertNil(DecisionHistoryRules.expiresLine(items[1]))

        let question = DecisionHistoryItem(
            id: "q",
            title: "Which port?",
            context: "c",
            status: .open,
            requiredProfile: "worker",
            pendingQuestions: [
                DecisionHistoryQuestion(
                    id: "q1",
                    question: "Pick a port",
                    options: [DecisionHistoryQuestionOption(label: "8080", description: "Default dev port")]
                ),
            ],
            options: [DecisionHistoryOption(id: "x", label: "X")]
        )
        XCTAssertFalse(DecisionHistoryRules.showsOptions(question), "Pending questions replace the option rows")
        XCTAssertTrue(DecisionHistoryRules.showsOptions(items[0]))
        XCTAssertEqual(DecisionHistoryRules.questionOptionLine(question.pendingQuestions[0].options[0]), "8080: Default dev port")
        XCTAssertEqual(
            DecisionHistoryRules.unavailableHostLine(DecisionHistoryUnavailableHost(host: "cc-linux-01", message: "Update GOAT 2")),
            "cc-linux-01: Update GOAT 2"
        )
        XCTAssertEqual(DecisionHistoryRules.toggleTitle(includeClosed: false), "Show answered and expired")
        XCTAssertEqual(DecisionHistoryRules.toggleTitle(includeClosed: true), "Show open only")
        XCTAssertEqual(DecisionHistoryRules.emptyTitle(includeClosed: false), "No open decisions.")
        XCTAssertEqual(DecisionHistoryRules.emptyDetail(includeClosed: false), "When an agent needs a choice or approval, it appears here and in the Inbox tab.")
        XCTAssertEqual(DecisionHistoryRules.emptyTitle(includeClosed: true), "No decisions yet.")
        XCTAssertEqual(DecisionHistoryRules.emptyDetail(includeClosed: true), "Decisions requested by agents on this machine will appear here.")
        XCTAssertEqual(DecisionHistoryRules.title, "Decision inbox")
        XCTAssertEqual(items[0].rowKey(sectionEnvironmentID: "env-studio"), "env-studio|mac-studio|dec-store")
    }

    func testSettingsErrorMessageKeepsSentencesAndHidesDumps() {
        let fallback = DecisionHistoryRules.loadErrorFallback
        XCTAssertEqual(ReviewAndDecisionsFormatting.settingsErrorMessage(raw: " Host refused the request. ", fallback: fallback), "Host refused the request.")
        XCTAssertEqual(ReviewAndDecisionsFormatting.settingsErrorMessage(raw: "", fallback: fallback), fallback)
        XCTAssertEqual(ReviewAndDecisionsFormatting.settingsErrorMessage(raw: "TypeError: x is undefined", fallback: fallback), fallback)
        XCTAssertEqual(ReviewAndDecisionsFormatting.settingsErrorMessage(raw: "[object Object]", fallback: fallback), fallback)
        XCTAssertEqual(ReviewAndDecisionsFormatting.settingsErrorMessage(raw: "connect ECONNREFUSED 127.0.0.1", fallback: fallback), fallback)
        XCTAssertEqual(
            ReviewAndDecisionsFormatting.settingsErrorMessage(raw: "Host is busy.\n    at run (host.js:1:2)", fallback: fallback),
            "Host is busy."
        )
        struct Plain: Error {}
        XCTAssertEqual(ReviewAndDecisionsFormatting.settingsErrorMessage(Plain(), fallback: fallback), fallback)
    }

    @MainActor
    func testDecisionHistoryLoadsOpenThenAllDecisionsWithTheRNRequest() async {
        let service = PreviewDecisionHistoryService()
        let model = DecisionHistoryViewModel(service: service)
        XCTAssertEqual(model.screenState, .loadingTargets)
        await model.load()
        XCTAssertEqual(model.screenState, .environments([DecisionHistoryEnvironment(id: "env-studio", label: "mac-studio")]))
        XCTAssertEqual(model.section(for: "env-studio").page?.items.map(\.id), ["dec-store"])
        XCTAssertFalse(model.section(for: "env-studio").isPending)
        var request = await service.lastRequest()
        XCTAssertEqual(request?.environmentID, "env-studio")
        XCTAssertEqual(request?.includeClosed, false)
        XCTAssertEqual(request?.limit, 100)

        await model.toggleIncludeClosed()
        XCTAssertTrue(model.includeClosed)
        XCTAssertEqual(model.section(for: "env-studio").page?.items.map(\.id), ["dec-store", "dec-merge", "dec-retry"], "Server order")
        request = await service.lastRequest()
        XCTAssertEqual(request?.includeClosed, true)

        await model.toggleIncludeClosed()
        XCTAssertFalse(model.includeClosed)
        XCTAssertEqual(model.section(for: "env-studio").page?.items.map(\.id), ["dec-store"])
    }

    @MainActor
    func testDecisionHistoryErrorRefreshRecoveryAndKeptPage() async {
        let service = PreviewDecisionHistoryService()
        await service.setFailing(["env-studio"])
        let model = DecisionHistoryViewModel(service: service)
        await model.load()
        var section = model.section(for: "env-studio")
        XCTAssertNil(section.page)
        XCTAssertEqual(section.errorMessage, "Machine env-studio is offline.")
        XCTAssertFalse(section.isPending)

        await service.setFailing([])
        await model.refresh(environmentID: "env-studio")
        section = model.section(for: "env-studio")
        XCTAssertNil(section.errorMessage)
        XCTAssertEqual(section.page?.items.count, 1)

        await service.setFailing(["env-studio"])
        await model.refresh(environmentID: "env-studio")
        section = model.section(for: "env-studio")
        XCTAssertEqual(section.errorMessage, "Machine env-studio is offline.")
        XCTAssertEqual(section.page?.items.count, 1, "A failed refresh keeps the last page")
    }

    @MainActor
    func testDecisionHistoryUnpairedDisconnectedAndEmptyStates() async {
        let unpaired = PreviewDecisionHistoryService(targets: DecisionHistoryTargets(hasPairedMachines: false, environments: []))
        let unpairedModel = DecisionHistoryViewModel(service: unpaired)
        await unpairedModel.load()
        XCTAssertEqual(unpairedModel.screenState, .unpaired)
        let unpairedRequests = await unpaired.requestCount()
        XCTAssertEqual(unpairedRequests, 0)

        let disconnected = PreviewDecisionHistoryService(targets: DecisionHistoryTargets(hasPairedMachines: true, environments: []))
        let disconnectedModel = DecisionHistoryViewModel(service: disconnected)
        await disconnectedModel.load()
        XCTAssertEqual(disconnectedModel.screenState, .disconnected)

        let empty = PreviewDecisionHistoryService(
            targets: DecisionHistoryTargets(
                hasPairedMachines: true,
                environments: [DecisionHistoryEnvironment(id: "a", label: "mac-studio"), DecisionHistoryEnvironment(id: "b", label: "cc-linux-01")]
            ),
            pagesByEnvironment: [
                "b": DecisionHistoryPage(
                    items: [],
                    truncated: true,
                    unavailableHosts: [DecisionHistoryUnavailableHost(host: "pen-cc-03", message: "Update GOAT 2")]
                ),
            ]
        )
        let emptyModel = DecisionHistoryViewModel(service: empty)
        await emptyModel.load()
        XCTAssertEqual(emptyModel.section(for: "a").page?.items, [])
        XCTAssertEqual(emptyModel.section(for: "b").page?.truncated, true)
        XCTAssertEqual(emptyModel.section(for: "b").page?.unavailableHosts.first?.host, "pen-cc-03")
        let requests = await empty.requestCount()
        XCTAssertEqual(requests, 2, "One query per selected machine")
    }

    @MainActor
    func testDecisionHistoryIgnoresAStaleResponse() async {
        let gated = GatedDecisionService()
        let model = DecisionHistoryViewModel(service: gated)
        let firstLoad = Task { await model.load() }
        let firstStarted = await gated.waitUntilFirstLoadStarted()
        XCTAssertTrue(firstStarted, "The first load never reached the service")
        XCTAssertTrue(model.section(for: "env-studio").isPending)
        await model.toggleIncludeClosed()
        XCTAssertEqual(model.section(for: "env-studio").page?.items.count, 3)
        await gated.releaseFirstLoad()
        await firstLoad.value
        XCTAssertEqual(model.section(for: "env-studio").page?.items.count, 3, "The open-only answer arrived late and is dropped")
        XCTAssertFalse(model.section(for: "env-studio").isPending)
    }

    // MARK: - Prompt links

    func testSanitizeRemovesTheExactHiddenSetAndKeepsEmojiJoiners() {
        var prompt = PromptLinksResolver.sanitize("Fix\u{200B} the bug\u{202E}")
        XCTAssertEqual(prompt, LinkedPrompt(text: "Fix the bug", hiddenCharacters: 2))
        prompt = PromptLinksResolver.sanitize("a\r\nb\rc\u{2028}d\u{2029}e")
        XCTAssertEqual(prompt, LinkedPrompt(text: "a\nb\nc\nd\ne", hiddenCharacters: 0))
        XCTAssertEqual(PromptLinksResolver.sanitize("👨\u{200D}👩\u{200D}👧 family"), LinkedPrompt(text: "👨\u{200D}👩\u{200D}👧 family", hiddenCharacters: 0))
        XCTAssertEqual(PromptLinksResolver.sanitize("❤\u{FE0F}\u{200D}🔥"), LinkedPrompt(text: "❤\u{FE0F}\u{200D}🔥", hiddenCharacters: 0))
        XCTAssertEqual(PromptLinksResolver.sanitize("a\u{200D}b").hiddenCharacters, 1)
        XCTAssertEqual(PromptLinksResolver.sanitize("👍\u{200D}b").hiddenCharacters, 1)
        XCTAssertEqual(PromptLinksResolver.sanitize("\u{200D}👍").hiddenCharacters, 1)
        let hidden = "\u{0000}\u{0008}\u{000B}\u{001F}\u{007F}\u{009F}\u{00AD}\u{034F}\u{061C}\u{115F}\u{1160}\u{17B4}\u{180B}\u{200C}\u{200E}\u{202A}\u{2060}\u{206F}\u{3164}\u{FE00}\u{FEFF}\u{FFA0}\u{FFF0}\u{1BCA0}\u{1D173}\u{E0041}\u{E0FFF}"
        XCTAssertEqual(PromptLinksResolver.sanitize("ok" + hidden), LinkedPrompt(text: "ok", hiddenCharacters: hidden.unicodeScalars.count))
        // Tab, newline and ordinary format-free text stay.
        XCTAssertEqual(PromptLinksResolver.sanitize("  a\tb\n  "), LinkedPrompt(text: "a\tb", hiddenCharacters: 0))
        XCTAssertEqual(PromptLinksResolver.sanitize("\u{FE0E}x").hiddenCharacters, 0, "U+FE0E is outside FE00-FE0D")
    }

    func testPromptLimitsAndHiddenOnlyPromptsAreRefused() {
        let limit = String(repeating: "a", count: 8_000)
        if case .success(let link) = PromptLinksResolver.parseNewThreadLink(query: "prompt=" + limit) {
            XCTAssertEqual(link, .new(prompt: LinkedPrompt(text: limit, hiddenCharacters: 0), repository: nil, provider: nil, model: nil))
        } else {
            XCTFail("8,000 characters open")
        }
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: "prompt=" + limit + "a"),
            .failure(PromptLinkError("This prompt is longer than 8,000 characters, so GOAT did not open it."))
        )
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: "prompt=%E2%80%8B%20"),
            .failure(PromptLinkError("This prompt had only hidden characters, so it may be malicious. GOAT did not open it."))
        )
        XCTAssertEqual(PromptLinksResolver.parseNewThreadLink(query: "repo=goat-si/goat"), .failure(PromptLinkError("This link has no prompt.")))
        XCTAssertEqual(PromptLinksResolver.parseNewThreadLink(query: "prompt=+++"), .failure(PromptLinkError("This link has no prompt.")))
    }

    func testRepositoryAndPullRequestForms() {
        XCTAssertEqual(PromptLinksResolver.parseRepository("https://www.github.com/goat-si/goat/"), PromptLinkRepository(owner: "goat-si", name: "goat"))
        XCTAssertEqual(PromptLinksResolver.parseRepository(" goat-si/goat.GIT "), PromptLinkRepository(owner: "goat-si", name: "goat"))
        XCTAssertNil(PromptLinksResolver.parseRepository("../etc"))
        XCTAssertNil(PromptLinksResolver.parseRepository("goat-si/..."))
        XCTAssertNil(PromptLinksResolver.parseRepository("-bad/x"))
        XCTAssertNil(PromptLinksResolver.parseRepository("https://gitlab.com/goat-si/goat"))
        XCTAssertNil(PromptLinksResolver.parseRepository("https://user:pw@github.com/goat-si/goat"))
        let pr = PromptLinkPullRequest(repository: PromptLinkRepository(owner: "goat-si", name: "goat"), number: 42)
        XCTAssertEqual(PromptLinksResolver.parsePullRequest("goat-si/goat/42"), pr)
        XCTAssertEqual(PromptLinksResolver.parsePullRequest("goat-si/goat#42"), pr)
        XCTAssertEqual(PromptLinksResolver.parsePullRequest("https://github.com/goat-si/goat/pull/42/files"), pr)
        XCTAssertNil(PromptLinksResolver.parsePullRequest("goat-si/goat#0"))
        XCTAssertNil(PromptLinksResolver.parsePullRequest("goat-si/goat#99999999999999999999"))
        XCTAssertEqual(pr.url, "https://github.com/goat-si/goat/pull/42")
    }

    func testNewThreadLinkParsing() {
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: "prompt=Fix+it&repo=https%3A%2F%2Fgithub.com%2Fgoat-si%2Fgoat.git&provider=+Codex+&model=+gpt-6+"),
            .success(.new(prompt: LinkedPrompt(text: "Fix it", hiddenCharacters: 0), repository: PromptLinkRepository(owner: "goat-si", name: "goat"), provider: "codex", model: "gpt-6"))
        )
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: "prompt=x&model=Opus"),
            .success(.new(prompt: LinkedPrompt(text: "x", hiddenCharacters: 0), repository: nil, provider: nil, model: "Opus")),
            "Parse keeps a model without a provider"
        )
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: "pr=goat-si%2Fgoat%2342&prompt=Review&repo=..%2Fetc&provider=codex"),
            .success(.pullRequest(PromptLinkPullRequest(repository: PromptLinkRepository(owner: "goat-si", name: "goat"), number: 42), prompt: LinkedPrompt(text: "Review", hiddenCharacters: 0)))
        )
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: "pr=goat-si/goat/7"),
            .success(.pullRequest(PromptLinkPullRequest(repository: PromptLinkRepository(owner: "goat-si", name: "goat"), number: 7), prompt: nil))
        )
        XCTAssertEqual(PromptLinksResolver.parseNewThreadLink(query: "pr=nope&prompt=x"), .failure(PromptLinkError("This link names a pull request GOAT cannot read.")))
        XCTAssertEqual(PromptLinksResolver.parseNewThreadLink(query: "prompt=x&repo=..%2Fetc"), .failure(PromptLinkError("This link names a repository GOAT cannot read.")))
        XCTAssertEqual(PromptLinksResolver.parseThreadLinkPrompt(query: "prompt=Fix+it"), .success(LinkedPrompt(text: "Fix it", hiddenCharacters: 0)))
        XCTAssertEqual(PromptLinksResolver.parseThreadLinkPrompt(query: "panel=diff"), .success(nil))
        XCTAssertEqual(PromptLinksResolver.withoutPromptLinkParams(query: "prompt=x&panel=diff&model=m"), "?panel=diff")
        XCTAssertEqual(PromptLinksResolver.withoutPromptLinkParams(query: "prompt=x"), "")
    }

    func testRouteParamsRoundTripAndBuiltLinksParseBack() throws {
        let search = try XCTUnwrap(
            PromptLinksResolver.searchFromParams([
                "prompt": ["Fix the bug & add tests = done?"],
                "repo": ["goat-si/goat", "ignored/second"],
                "provider": ["codex"],
                "screen": ["NewTask"],
            ])
        )
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: search),
            .success(.new(prompt: LinkedPrompt(text: "Fix the bug & add tests = done?", hiddenCharacters: 0), repository: PromptLinkRepository(owner: "goat-si", name: "goat"), provider: "codex", model: nil))
        )
        XCTAssertNil(PromptLinksResolver.searchFromParams([:]))
        XCTAssertNil(PromptLinksResolver.searchFromParams(["screen": ["NewTask"]]))

        let link = PromptLinksResolver.buildNewThreadLink(prompt: "Swear count & rating?", repository: PromptLinkRepository(owner: "goat-si", name: "goat"), model: "gpt-6")
        XCTAssertTrue(link.hasPrefix("goat2://new?"), link)
        XCTAssertFalse(link.contains("model="), "A model without a provider is not written")
        let query = String(link.dropFirst("goat2://new?".count))
        XCTAssertEqual(
            PromptLinksResolver.parseNewThreadLink(query: query),
            .success(.new(prompt: LinkedPrompt(text: "Swear count & rating?", hiddenCharacters: 0), repository: PromptLinkRepository(owner: "goat-si", name: "goat"), provider: nil, model: nil))
        )
        let hosted = PromptLinksResolver.buildNewThreadLink(prompt: "Hi", provider: "codex", model: "gpt-6", origin: "https://goat.example")
        XCTAssertTrue(hosted.hasPrefix("https://goat.example/new?"), hosted)
        XCTAssertTrue(hosted.contains("model=gpt-6"))
        XCTAssertEqual(PromptLinksResolver.deepLink(appPath: "/new?prompt=x"), "goat2://new?prompt=x")
        XCTAssertEqual(PromptLinksResolver.deepLink(appPath: "/env-1/thr_1?prompt=x", scheme: "goat2-dev"), "goat2-dev://threads/env-1/thr_1?prompt=x")
    }

    func testAppPathSchemeAndHostAllowlist() {
        XCTAssertEqual(PromptLinksResolver.appPath("goat2://new?prompt=x"), "/new?prompt=x")
        XCTAssertEqual(PromptLinksResolver.appPath("goat2://new/?prompt=x"), "/new?prompt=x")
        XCTAssertEqual(PromptLinksResolver.appPath("goat2-dev://threads/env-1/thr_1?prompt=x"), "/env-1/thr_1?prompt=x")
        XCTAssertEqual(PromptLinksResolver.appPath("goat2-preview://threads/env-1/thr_1/"), "/env-1/thr_1")
        XCTAssertEqual(PromptLinksResolver.appPath("goat://new"), "/new")
        XCTAssertEqual(PromptLinksResolver.appPath("goat-dev://new"), "/new")
        XCTAssertEqual(PromptLinksResolver.appPath("t3code://new?prompt=x"), "/new?prompt=x")
        XCTAssertEqual(PromptLinksResolver.appPath("t3code-dev://new"), "/new")
        XCTAssertNil(PromptLinksResolver.appPath("goat3://new"))
        XCTAssertNil(PromptLinksResolver.appPath("goat2://settings"))
        XCTAssertNil(PromptLinksResolver.appPath("goat2://app/index.html"))
        XCTAssertNil(PromptLinksResolver.appPath("goat2://threads/only-one"))
        XCTAssertEqual(PromptLinksResolver.appPath("https://app.t3.codes/new?prompt=x"), "/new?prompt=x")
        XCTAssertEqual(PromptLinksResolver.appPath("https://app.t3.codes/env-1/thr_1?prompt=x"), "/env-1/thr_1?prompt=x")
        XCTAssertNil(PromptLinksResolver.appPath("https://app.t3.codes/env-1/thr_1"), "A hosted thread path needs a prompt")
        XCTAssertNil(PromptLinksResolver.appPath("https://app.t3.codes/settings"))
        XCTAssertNil(PromptLinksResolver.appPath("https://evil.test/new?prompt=x"))
        XCTAssertNil(PromptLinksResolver.appPath("http://app.t3.codes/new"), "The origin includes the scheme")
        XCTAssertEqual(PromptLinksResolver.appPath("https://goat.example/new", hostedAppURL: "https://goat.example/app"), "/new")
        XCTAssertNil(PromptLinksResolver.appPath("javascript:alert(1)"))
        XCTAssertNil(PromptLinksResolver.appPath("not a url"))
    }

    func testThreadLinksAreParsedVerbatimAndFormattedWithoutOrphanParentheses() {
        XCTAssertEqual(PromptLinksResolver.parseThreadLinkHref("goat-thread://v1/thr_1"), "thr_1")
        XCTAssertEqual(PromptLinksResolver.parseThreadLinkHref("t3-thread://v1/thr_2"), "thr_2")
        XCTAssertEqual(PromptLinksResolver.parseThreadLinkHref("goat-thread://v1/thr%201"), "thr%201", "Ids are not percent-decoded")
        XCTAssertNil(PromptLinksResolver.parseThreadLinkHref("goat-thread://v1/   "))
        XCTAssertNil(PromptLinksResolver.parseThreadLinkHref("goat-thread://v2/thr_1"))
        XCTAssertNil(PromptLinksResolver.parseThreadLinkHref("goat://threads/thr_1"))
        XCTAssertEqual(PromptLinksResolver.formatThreadLink(threadID: "thr_1", label: "Fix [x]\nnow"), "[Fix x now](goat-thread://v1/thr_1)")
        XCTAssertEqual(PromptLinksResolver.formatThreadLink(threadID: "thr_1", label: "  "), "[thr_1](goat-thread://v1/thr_1)")
        XCTAssertEqual(PromptLinksResolver.formatThreadLink(threadID: "thr_(1)", label: "A"), "[A](<goat-thread://v1/thr_(1)>)")
        XCTAssertEqual(
            PromptLinksResolver.formatThreadLink(threadID: "thr_1", label: "Docs", href: "https://example.com/a_(b)"),
            "[Docs](<https://example.com/a_(b)>)"
        )
    }

    func testBareURLEndsBeforeTrailingPunctuationAndAnUnmatchedParenthesis() {
        let urls = [
            "https://x.com/dimasike_",
            "http://example.com/name__",
            "https://example.com/a_(b)_",
            "https://example.com/?name=value_",
            "https://example.com/name~",
            "https://example.com/name_~",
            "https://example.com/name-",
            "https://example.com/name/",
            "https://example.com/name%5F",
        ]
        for url in urls {
            for punctuation in ["", ".", ",", "!", "?", ":", ";", ")", "]", "\""] {
                XCTAssertEqual(PromptLinksResolver.trimBareURL(url + punctuation), url, url + punctuation)
            }
        }
        XCTAssertEqual(PromptLinksResolver.trimBareURL("https://example.com/a(b)"), "https://example.com/a(b)")
        XCTAssertEqual(PromptLinksResolver.trimBareURL("https://example.com/a))."), "https://example.com/a")
        XCTAssertEqual(PromptLinksResolver.trimBareURL("https://example.com/a'"), "https://example.com/a'", "Apostrophes are not peeled")
    }

    func testSafeExternalURLAllowsOnlyCredentialFreeHTTP() {
        XCTAssertEqual(PromptLinksResolver.safeExternalURL("https://Example.COM"), "https://example.com/")
        XCTAssertEqual(PromptLinksResolver.safeExternalURL("http://example.com/a?b=c#d"), "http://example.com/a?b=c#d")
        for unsafe in [
            "",
            "javascript:alert(1)",
            "JavaScript:alert(1)",
            "data:text/html,<script>1</script>",
            "file:///etc/passwd",
            "vbscript:msgbox(1)",
            "mailto:a@example.com",
            "tel:123",
            "goat2://new?prompt=x",
            "https://user:pw@example.com/",
            "https://user@example.com/",
            "https://example.com/a b",
            "https://example.com/\u{0007}",
            " https://example.com",
            "//example.com/a",
            "https:///path",
            "/relative",
        ] {
            XCTAssertNil(PromptLinksResolver.safeExternalURL(unsafe), unsafe)
        }
    }

    func testResolveRoutesEveryLinkKind() {
        XCTAssertEqual(
            PromptLinksResolver.resolve("  goat2://new?prompt=Fix+it  "),
            .resolved(.newThread(.new(prompt: LinkedPrompt(text: "Fix it", hiddenCharacters: 0), repository: nil, provider: nil, model: nil)))
        )
        XCTAssertEqual(PromptLinksResolver.resolve("goat-thread://v1/thr_9"), .resolved(.threadReference(threadID: "thr_9")))
        XCTAssertEqual(
            PromptLinksResolver.resolve("goat2://threads/env-1/thr_1?prompt=Hi"),
            .resolved(.threadPrompt(environmentID: "env-1", threadID: "thr_1", prompt: LinkedPrompt(text: "Hi", hiddenCharacters: 0)))
        )
        XCTAssertEqual(PromptLinksResolver.resolve("goat2://threads/env-1/thr_1"), .resolved(.threadPrompt(environmentID: "env-1", threadID: "thr_1", prompt: nil)))
        XCTAssertEqual(PromptLinksResolver.resolve("goat2://new?repo=goat-si/goat"), .failed(message: "This link has no prompt."))
        XCTAssertEqual(PromptLinksResolver.resolve("https://evil.test/new?prompt=x"), .notHandled)
        XCTAssertEqual(PromptLinksResolver.resolve("javascript:alert(1)"), .notHandled)
        XCTAssertEqual(PromptLinksResolver.resolve("goat3://new?prompt=x"), .notHandled)
        XCTAssertEqual(
            PromptLinksResolver.resolve("https://goat.example/new?prompt=x", hostedAppURL: "https://goat.example"),
            .resolved(.newThread(.new(prompt: LinkedPrompt(text: "x", hiddenCharacters: 0), repository: nil, provider: nil, model: nil)))
        )
    }

    func testNoticeAndDraftActions() {
        XCTAssertEqual(PromptLinksResolver.noticeTitle, "Prompt from a link")
        XCTAssertEqual(PromptLinksResolver.notice(hiddenCharacters: 0), "This prompt came from a link. Read it before you send.")
        XCTAssertEqual(
            PromptLinksResolver.notice(hiddenCharacters: 2, modelUnavailable: true, pullRequestUnavailable: 42),
            "This prompt had hidden characters, it may be malicious. They were removed. Read it before you send.\n\nThe requested model is not available, so your default is used.\n\nPull request #42 could not be loaded, so this task starts from your default branch."
        )
        XCTAssertEqual(PromptLinksResolver.draftAction(currentText: "  \n", prompt: "Fix it"), .fill)
        XCTAssertEqual(PromptLinksResolver.draftAction(currentText: "Fix it", prompt: "Fix it"), .keep)
        XCTAssertEqual(PromptLinksResolver.draftAction(currentText: "Mine", prompt: "Fix it"), .ask)
    }

    // MARK: - Design gate

    func testWave12EFilesPassTheNativeDesignGate() throws {
        let directory = NativeDesignGateTests.sourcesDirectory.appendingPathComponent("Features/ReviewAndDecisions", isDirectory: true)
        let names = [
            "ReviewAndDecisionsModels.swift",
            "ReviewAndDecisionsViewModel.swift",
            "PRInlineReviewView.swift",
            "DecisionHistoryScreenView.swift",
            "PromptLinksResolver.swift",
        ]
        var violations: [String] = []
        for name in names {
            let url = directory.appendingPathComponent(name)
            let text = try String(contentsOf: url, encoding: .utf8)
            violations += try NativeDesignGateTests.violations(in: text, path: name)
        }
        XCTAssertEqual(violations, [], violations.joined(separator: "\n"))
    }
}
