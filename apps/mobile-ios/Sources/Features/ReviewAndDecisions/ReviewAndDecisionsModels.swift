import Foundation

// Wave 12E-iOS models. Native port of the shipped React Native review, decision history and prompt-link screens on
// origin/goat2. Every rule cites its RN source so parity can be checked line by line. The live bridge attaches later
// through the two service protocols below; this file edits no existing seam.

// MARK: - Shared formatting

public enum ReviewAndDecisionsFormatting {
    /// RN 'relativeTime' (apps/mobile/src/lib/time.ts:13-30): '<1m', 'Nm', 'Nh', 'Nd'.
    public static func relativeTime(fromMs timestampMs: UInt64, nowMs: UInt64) -> String {
        let deltaSeconds = nowMs > timestampMs ? (nowMs - timestampMs) / 1000 : 0
        if deltaSeconds < 60 { return "<1m" }
        let minutes = deltaSeconds / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h" }
        return "\(hours / 24)d"
    }

    /// RN 'formatSettingsError' (apps/mobile/src/features/settings/components/settingsErrorCopy.ts): keeps a clean
    /// sentence, drops raw transport dumps, stack frames and '[object X]' strings in favor of the fallback.
    public static func settingsErrorMessage(_ error: any Error, fallback: String) -> String {
        let raw = (error as? any LocalizedError)?.errorDescription ?? ""
        return settingsErrorMessage(raw: raw, fallback: fallback)
    }

    public static func settingsErrorMessage(raw: String, fallback: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return fallback }
        if trimmed.range(of: #"^\[object\s+\w+\]$"#, options: .regularExpression) != nil { return fallback }
        let stackFrame = #"(?m)^\s*at\s+\S+\s+\(.+:\d+:\d+\)"#
        var candidate = trimmed
        if trimmed.range(of: stackFrame, options: .regularExpression) != nil {
            candidate = trimmed.components(separatedBy: .newlines).first?
                .trimmingCharacters(in: .whitespaces) ?? ""
        }
        if candidate.isEmpty { return fallback }
        if candidate.range(of: stackFrame, options: .regularExpression) != nil { return fallback }
        let dump = #"(?i)(?:^|\b)(?:TypeError|ReferenceError|SyntaxError|RangeError|URIError|AbortError|FetchError):|(?:JSON\s+Parse\s+error|Unexpected\s+token\s+.+\s+in\s+JSON|Unexpected\s+end\s+of\s+JSON|ECONNREFUSED|ECONNRESET|ENOTFOUND|ETIMEDOUT|EAI_AGAIN|Network\s+request\s+failed|Failed\s+to\s+fetch|Load\s+failed|Malformed\s+[\w\s-]+\s+response\s+from\s+host)|<!doctype\s+html|<html[\s>]"#
        if candidate.range(of: dump, options: .regularExpression) != nil { return fallback }
        return candidate
    }

    /// The message of a failed provider action, or the RN fallback for that screen.
    static func actionErrorMessage(_ error: any Error, fallback: String) -> String {
        let message = ((error as? any LocalizedError)?.errorDescription ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? fallback : message
    }
}

// MARK: - PR review positions (apps/mobile/src/features/pull-requests/pullRequestDiffComments.ts)

public enum ReviewDiffSide: String, Sendable, Equatable, Hashable, Codable {
    case left
    case right
}

/// RN 'PullRequestReviewPosition' (packages/contracts/src/pullRequest.ts:881-896).
public enum ReviewPosition: Sendable, Equatable, Hashable {
    case added(newLine: Int)
    case deleted(oldLine: Int)
    case context(oldLine: Int, newLine: Int, side: ReviewDiffSide)

    /// RN 'reviewPosition' (pullRequestDiffComments.ts:6-19). A '\ No newline' row is not a line row and never anchors.
    public static func from(line: DiffLineItem) -> ReviewPosition? {
        if line.kind == .noNewline { return nil }
        if line.kind == .addition, let newLine = line.newLine, newLine > 0 { return .added(newLine: newLine) }
        if line.kind == .deletion, let oldLine = line.oldLine, oldLine > 0 { return .deleted(oldLine: oldLine) }
        if let oldLine = line.oldLine, let newLine = line.newLine, oldLine > 0, newLine > 0 {
            return .context(oldLine: oldLine, newLine: newLine, side: .right)
        }
        return nil
    }

    public var side: ReviewDiffSide {
        switch self {
        case .added: return .right
        case .deleted: return .left
        case .context(_, _, let side): return side
        }
    }

    /// RN 'reviewLine' (pullRequestDiffComments.ts:29-33).
    public var line: Int {
        switch self {
        case .added(let newLine): return newLine
        case .deleted(let oldLine): return oldLine
        case .context(let oldLine, let newLine, let side): return side == .left ? oldLine : newLine
        }
    }

    /// RN 'reviewPositionLabel' (pullRequestDiffComments.ts:24-28): 'Old line N' on the old side, else 'Line N'.
    public var label: String {
        "\(side == .left ? "Old line" : "Line") \(line)"
    }
}

// MARK: - Thread diff range selection (apps/mobile/src/features/review/reviewCommentSelection.ts)

/// RN 'ReviewCommentTarget' (reviewCommentSelection.ts:10-17). 'lines' are one file's line rows; hunk headers are
/// never selectable, so the indexes count line rows only.
public struct ReviewLineTarget: Sendable, Equatable {
    public let sectionID: String
    public let sectionTitle: String
    public let filePath: String
    public let lines: [DiffLineItem]
    public let startIndex: Int
    public let endIndex: Int

    public init(sectionID: String, sectionTitle: String, filePath: String, lines: [DiffLineItem], startIndex: Int, endIndex: Int) {
        self.sectionID = sectionID
        self.sectionTitle = sectionTitle
        self.filePath = filePath
        self.lines = lines
        self.startIndex = startIndex
        self.endIndex = endIndex
    }

    /// RN 'getSelectedReviewCommentLines' (reviewCommentSelection.ts:175-179).
    public var selectedLines: [DiffLineItem] {
        guard !lines.isEmpty else { return [] }
        let lower = max(0, min(startIndex, lines.count - 1))
        let upper = max(lower, min(endIndex, lines.count - 1))
        return Array(lines[lower...upper])
    }

    public var isRange: Bool { startIndex != endIndex }
}

/// RN 'PendingReviewCommentRange' (reviewCommentSelection.ts:44-50): the first line of a long-press range.
public struct ReviewPendingRange: Sendable, Equatable {
    public let sectionID: String
    public let sectionTitle: String
    public let filePath: String
    public let lines: [DiffLineItem]
    public let lineIndex: Int

    public init(sectionID: String, sectionTitle: String, filePath: String, lines: [DiffLineItem], lineIndex: Int) {
        self.sectionID = sectionID
        self.sectionTitle = sectionTitle
        self.filePath = filePath
        self.lines = lines
        self.lineIndex = lineIndex
    }
}

/// RN 'ReviewCommentSelection' minus the cross-sheet scope (a native view model owns one selection per sheet).
public struct ReviewLineSelection: Sendable, Equatable {
    public var target: ReviewLineTarget?
    public var pending: ReviewPendingRange?

    public init(target: ReviewLineTarget? = nil, pending: ReviewPendingRange? = nil) {
        self.target = target
        self.pending = pending
    }

    public static let empty = ReviewLineSelection()

    /// RN 'startReviewCommentRange' (reviewCommentSelection.ts:134-139): long press clears any target.
    public func longPress(_ start: ReviewPendingRange) -> ReviewLineSelection {
        guard start.lines.indices.contains(start.lineIndex), start.lines[start.lineIndex].kind != .noNewline else { return self }
        return ReviewLineSelection(target: nil, pending: start)
    }

    /// RN 'useReviewCommentSelectionController.onPressLine' tap branch (useReviewCommentSelectionController.ts:111-131).
    /// A tap in the pending file completes an inclusive range and keeps the pending start; any other tap sets a
    /// one-line target, drops the pending start and opens the comment sheet.
    public func tap(sectionID: String, sectionTitle: String, filePath: String, lines: [DiffLineItem], lineIndex: Int)
        -> (selection: ReviewLineSelection, opensComposer: Bool)
    {
        // Only line rows carry comment targets; a '\ No newline' row is not one (nativeReviewDiffAdapter.ts:421-442).
        guard lines.indices.contains(lineIndex), lines[lineIndex].kind != .noNewline else { return (self, false) }
        if let pending, pending.filePath == filePath {
            let target = ReviewLineTarget(
                sectionID: pending.sectionID,
                sectionTitle: pending.sectionTitle,
                filePath: pending.filePath,
                lines: pending.lines,
                startIndex: min(pending.lineIndex, lineIndex),
                endIndex: max(pending.lineIndex, lineIndex)
            )
            return (ReviewLineSelection(target: target, pending: pending), false)
        }
        let target = ReviewLineTarget(
            sectionID: sectionID,
            sectionTitle: sectionTitle,
            filePath: filePath,
            lines: lines,
            startIndex: lineIndex,
            endIndex: lineIndex
        )
        return (ReviewLineSelection(target: target, pending: nil), true)
    }

    /// RN selection action bar (useReviewCommentSelectionController.ts:72-80).
    public var actionTitle: String? {
        if let target, target.isRange {
            return "Comment on \(ReviewRangeFormatting.rangeLabel(target))"
        }
        return pending == nil ? nil : "Select range end"
    }
}

public enum ReviewRangeFormatting {
    /// RN 'getReviewUnifiedLineNumber' (reviewCommentSelection.ts:181-183).
    public static func unifiedLineNumber(_ line: DiffLineItem) -> Int? {
        line.newLine ?? line.oldLine
    }

    /// RN 'getReviewChangeMarker' (reviewCommentSelection.ts:185-189).
    public static func changeMarker(_ kind: DiffLineKind) -> String {
        switch kind {
        case .addition: return "+"
        case .deletion: return "-"
        case .context, .noNewline: return " "
        }
    }

    /// RN 'formatReviewSelectedRangeLabel' (reviewCommentSelection.ts:206-228).
    public static func rangeLabel(_ target: ReviewLineTarget) -> String {
        let lines = target.selectedLines
        guard let first = lines.first, let last = lines.last else { return "line" }
        guard let firstNumber = unifiedLineNumber(first), let lastNumber = unifiedLineNumber(last), firstNumber <= lastNumber else {
            return lines.count == 1 ? "line" : "\(lines.count) lines"
        }
        let firstMarker = changeMarker(first.kind).trimmingCharacters(in: .whitespaces)
        let consistent = !firstMarker.isEmpty && lines.allSatisfy { $0.kind == first.kind } ? changeMarker(first.kind) : ""
        if firstNumber == lastNumber { return "\(consistent)\(firstNumber)" }
        return "\(consistent)\(firstNumber) to \(consistent)\(lastNumber)"
    }

    /// RN 'ReviewCommentComposerSheet' selection label (ReviewCommentComposerSheet.tsx:150-157).
    public static func composerLabel(_ target: ReviewLineTarget) -> String {
        let lines = target.selectedLines
        if lines.count == 1 {
            if let number = unifiedLineNumber(lines[0]) { return "Line \(number)" }
            return "File comment"
        }
        if let first = lines.first, let last = lines.last,
           let start = unifiedLineNumber(first), let end = unifiedLineNumber(last), start < end
        {
            return "Lines \(start)-\(end)"
        }
        return "\(lines.count) lines selected"
    }

    /// RN 'formatReviewSelectedDiff' (reviewCommentSelection.ts:230-259): one hunk over the selection.
    public static func selectedDiff(_ target: ReviewLineTarget) -> String {
        let lines = target.selectedLines
        let old = lines.compactMap(\.oldLine)
        let new = lines.compactMap(\.newLine)
        let body = lines.map { "\(changeMarker($0.kind))\($0.content)" }.joined(separator: "\n")
        return [
            "@@ -\(old.first ?? 0),\(old.count) +\(new.first ?? 0),\(new.count) @@",
            body.isEmpty ? " " : body,
        ].joined(separator: "\n")
    }

    /// RN 'reviewCommentDiffText' (reviewCommentPatch.ts:3-5): strips leading and trailing newlines only.
    public static func diffText(_ diff: String) -> String {
        var text = Substring(diff)
        while text.first == "\n" { text = text.dropFirst() }
        while text.last == "\n" { text = text.dropLast() }
        return String(text)
    }

    /// RN 'buildReviewCommentPatch' (reviewCommentPatch.ts:7-27).
    public static func patch(filePath: String, diff: String, fenceLanguage: String? = nil) -> String {
        guard (fenceLanguage ?? "diff") == "diff" else { return "" }
        guard !diff.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        let text = diffText(diff)
        if text.hasPrefix("diff --git ") { return text }
        let path = filePath.replacingOccurrences(of: "\\", with: "/")
        return ["diff --git a/\(path) b/\(path)", "--- a/\(path)", "+++ b/\(path)", text].joined(separator: "\n")
    }
}

/// RN 'ReviewInlineComment' (reviewCommentSelection.ts:19-30).
public struct ReviewInlineComment: Sendable, Equatable, Identifiable {
    public let id: String
    public let sectionID: String
    public let sectionTitle: String
    public let filePath: String
    public let startIndex: Int
    public let endIndex: Int
    public let rangeLabel: String
    public let text: String
    public let diff: String
    public let fenceLanguage: String
}

/// The '<review_comment>' block a thread review comment adds to the composer draft
/// (reviewCommentSelection.ts:337-361, 290-335, 363-419).
public enum ReviewCommentMarkup {
    static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func unescape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    /// RN 'formatReviewCommentContext': the fence is one backtick longer than the longest run in the diff (min 3).
    public static func format(target: ReviewLineTarget, comment: String) -> String {
        let diff = ReviewRangeFormatting.selectedDiff(target)
        var longest = 0
        var run = 0
        for character in diff {
            if character == "\u{60}" { run += 1; longest = max(longest, run) } else { run = 0 }
        }
        let fence = String(repeating: "\u{60}", count: max(3, longest + 1))
        let open = "<review_comment"
            + " sectionId=\"\(escape(target.sectionID))\""
            + " sectionTitle=\"\(escape(target.sectionTitle))\""
            + " filePath=\"\(escape(target.filePath))\""
            + " startIndex=\"\(target.startIndex)\""
            + " endIndex=\"\(target.endIndex)\""
            + " rangeLabel=\"\(escape(ReviewRangeFormatting.rangeLabel(target)))\""
            + ">"
        return [open, comment.trimmingCharacters(in: .whitespacesAndNewlines), "\(fence)diff", diff, fence, "</review_comment>"]
            .joined(separator: "\n")
    }

    /// RN 'parseReviewInlineComments' for the markup itself. Invalid blocks are skipped; the last fence is the diff.
    public static func parse(_ value: String) -> [ReviewInlineComment] {
        guard let block = try? NSRegularExpression(pattern: #"<review_comment\b([^>]*)>\s*([\s\S]*?)</review_comment>"#),
              let attribute = try? NSRegularExpression(pattern: #"([a-zA-Z][a-zA-Z0-9_-]*)="([^"]*)""#),
              let fencePattern = try? NSRegularExpression(pattern: "(\u{60}{3,})([^\\s\u{60}]*)[^\\n]*\\n([\\s\\S]*?)\\n\\1")
        else { return [] }
        let ns = value as NSString
        var comments: [ReviewInlineComment] = []
        for (index, match) in block.matches(in: value, range: NSRange(location: 0, length: ns.length)).enumerated() {
            let rawAttributes = ns.substring(with: match.range(at: 1))
            let rawBody = ns.substring(with: match.range(at: 2))
            var attributes: [String: String] = [:]
            let attrNS = rawAttributes as NSString
            for item in attribute.matches(in: rawAttributes, range: NSRange(location: 0, length: attrNS.length)) {
                attributes[attrNS.substring(with: item.range(at: 1))] = unescape(attrNS.substring(with: item.range(at: 2)))
            }
            func nonNegative(_ raw: String?) -> Int? {
                guard let raw, !raw.isEmpty, raw.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
                return Int(raw)
            }
            let filePath = attributes["filePath"]?.trimmingCharacters(in: .whitespaces) ?? ""
            let sectionID = attributes["sectionId"]?.trimmingCharacters(in: .whitespaces) ?? ""
            guard !filePath.isEmpty, !sectionID.isEmpty,
                  let start = nonNegative(attributes["startIndex"]), let end = nonNegative(attributes["endIndex"])
            else { continue }
            let bodyNS = rawBody as NSString
            let fences = fencePattern.matches(in: rawBody, range: NSRange(location: 0, length: bodyNS.length))
            let text: String
            var language = "diff"
            var contents = ""
            if let last = fences.last {
                text = bodyNS.substring(to: last.range.location).trimmingCharacters(in: .whitespacesAndNewlines)
                let tag = bodyNS.substring(with: last.range(at: 2)).trimmingCharacters(in: .whitespaces)
                language = tag.isEmpty ? "diff" : tag
                contents = bodyNS.substring(with: last.range(at: 3))
            } else {
                text = rawBody.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let title = attributes["sectionTitle"]?.trimmingCharacters(in: .whitespaces) ?? ""
            let label = attributes["rangeLabel"]?.trimmingCharacters(in: .whitespaces) ?? ""
            comments.append(
                ReviewInlineComment(
                    id: "review-comment:\(index):\(sectionID):\(filePath):\(start):\(end)",
                    sectionID: sectionID,
                    sectionTitle: title.isEmpty ? "Review" : title,
                    filePath: filePath,
                    startIndex: min(start, end),
                    endIndex: max(start, end),
                    rangeLabel: label.isEmpty ? "line" : label,
                    text: text,
                    diff: contents,
                    fenceLanguage: language
                )
            )
        }
        return comments
    }
}

// MARK: - PR pending review (pullRequestReviewDrafts.ts, PullRequestReviewSheet.tsx, PullRequestInlineCommentScreen.tsx)

/// RN 'PendingReviewComment' (pullRequestReviewDrafts.ts:6-10).
public struct PendingReviewComment: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public var path: String
    public var oldPath: String?
    public var position: ReviewPosition
    public var headSHA: String
    public var code: String
    public var body: String

    public init(id: String, path: String, oldPath: String? = nil, position: ReviewPosition, headSHA: String, code: String, body: String) {
        self.id = id
        self.path = path
        self.oldPath = oldPath
        self.position = position
        self.headSHA = headSHA
        self.code = code
        self.body = body
    }
}

/// RN 'ReviewDraft' (pullRequestReviewDrafts.ts:11-16), review summary plus pending line comments.
public struct PendingReviewDraft: Sendable, Equatable {
    public var summary: String
    public var comments: [PendingReviewComment]

    public init(summary: String = "", comments: [PendingReviewComment] = []) {
        self.summary = summary
        self.comments = comments
    }

    /// RN 'clearSubmittedReview' (pullRequestReviewDrafts.ts:58-76): drops only comments that did not change while
    /// the review was sending, and the summary only when it is still the submitted text.
    public static func clearSubmitted(current: PendingReviewDraft, submitted: PendingReviewDraft) -> PendingReviewDraft {
        PendingReviewDraft(
            summary: current.summary == submitted.summary ? "" : current.summary,
            comments: current.comments.filter { comment in !submitted.comments.contains(comment) }
        )
    }
}

/// RN 'VERDICTS' (PullRequestReviewSheet.tsx:57-64).
public enum ReviewVerdict: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case comment
    case approve
    case requestChanges = "request-changes"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .comment: return "Comment"
        case .approve: return "Approve"
        case .requestChanges: return "Request changes"
        }
    }

    public var prEvent: PrReviewEvent {
        switch self {
        case .comment: return .comment
        case .approve: return .approve
        case .requestChanges: return .requestChanges
        }
    }
}

/// RN 'usePullRequestPermissions' fields the review screens read, plus the provider's
/// 'reviewSummaryRequired' answer (Forgejo needs a summary to request changes).
public struct PRReviewPermissions: Sendable, Equatable {
    public let verdicts: [ReviewVerdict]
    public let canInlineComment: Bool
    public let canReply: Bool
    public let canResolve: Bool
    public let summaryRequiredVerdicts: Set<ReviewVerdict>
    /// The forge's word for a change request ('pull request', GitLab 'merge request').
    public let changeRequestSingular: String

    public init(
        verdicts: [ReviewVerdict] = ReviewVerdict.allCases,
        canInlineComment: Bool = true,
        canReply: Bool = true,
        canResolve: Bool = true,
        summaryRequiredVerdicts: Set<ReviewVerdict> = [],
        changeRequestSingular: String = "pull request"
    ) {
        self.verdicts = verdicts
        self.canInlineComment = canInlineComment
        self.canReply = canReply
        self.canResolve = canResolve
        self.summaryRequiredVerdicts = summaryRequiredVerdicts
        self.changeRequestSingular = changeRequestSingular
    }
}

public enum PRReviewRules {
    /// RN offered verdicts and fallback (PullRequestReviewSheet.tsx:101-103): VERDICTS order filtered by permission,
    /// the requested one when offered, else the first offered.
    public static func offeredVerdicts(_ permissions: PRReviewPermissions) -> [ReviewVerdict] {
        ReviewVerdict.allCases.filter { permissions.verdicts.contains($0) }
    }

    public static func effectiveVerdict(requested: ReviewVerdict, permissions: PRReviewPermissions) -> ReviewVerdict? {
        let offered = offeredVerdicts(permissions)
        return offered.contains(requested) ? requested : offered.first
    }

    public static func isStale(_ draft: PendingReviewDraft, headSHA: String?) -> Bool {
        draft.comments.contains { $0.headSHA != headSHA }
    }

    public static func summaryRequired(_ verdict: ReviewVerdict?, permissions: PRReviewPermissions) -> Bool {
        guard let verdict else { return false }
        return permissions.summaryRequiredVerdicts.contains(verdict)
    }

    /// RN 'canSubmit' for review mode (PullRequestReviewSheet.tsx:104-117).
    public static func canSubmit(draft: PendingReviewDraft, verdict: ReviewVerdict?, headSHA: String?, permissions: PRReviewPermissions) -> Bool {
        let canSubmitComments = draft.comments.isEmpty || permissions.canInlineComment
        guard !isStale(draft, headSHA: headSHA), canSubmitComments, let verdict else { return false }
        let hasSummary = !draft.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if summaryRequired(verdict, permissions: permissions) { return hasSummary }
        return verdict == .approve || hasSummary || !draft.comments.isEmpty
    }

    /// RN submit button label (PullRequestReviewSheet.tsx:151-163).
    public static func submitTitle(verdict: ReviewVerdict?, isBusy: Bool) -> String {
        if isBusy { return "Submitting…" }
        switch verdict {
        case .approve: return "Approve"
        case .requestChanges: return "Request changes"
        case .comment, .none: return "Submit review"
        }
    }

    /// RN summary placeholder (PullRequestReviewSheet.tsx:191-197).
    public static func summaryPlaceholder(summaryRequired: Bool) -> String {
        summaryRequired ? "Summary required to request changes…" : "Summarize your review…"
    }

    /// RN pending count (PullRequestReviewSheet.tsx:208-211).
    public static func pendingCountLabel(_ count: Int) -> String {
        "\(count) pending line \(count == 1 ? "comment" : "comments")"
    }

    /// RN sheet subtitle (PullRequestReviewSheet.tsx:148).
    public static func reviewSubtitle(number: Int, headSHA: String?) -> String {
        if let headSHA, !headSHA.isEmpty { return "#\(number) · reviewing \(headSHA.prefix(7))" }
        return "#\(number)"
    }

    /// The entry that opens the submit sheet. RN shows 'Submit review · N' as the primary control while line
    /// comments are pending and a verdict is offered (PullRequestControls.tsx:127-132), and a 'Submit review' menu
    /// action whenever a verdict is offered (PullRequestRouteScreen.tsx:1069-1071). No verdict, no entry.
    public static func submitEntryTitle(pendingCount: Int, permissions: PRReviewPermissions) -> String? {
        guard !offeredVerdicts(permissions).isEmpty else { return nil }
        return pendingCount > 0 ? "Submit review · \(pendingCount)" : "Submit review"
    }

    /// RN 'lineCommentLabel' (PullRequestRouteScreen.tsx:1018-1020).
    public static func lineCommentLabel(isReplacingDraft: Bool) -> String {
        isReplacingDraft ? "Move draft to this line" : "Add review comment"
    }

    public static let submitSheetTitle = "Submit review"
    public static let summaryHeading = "Summary"
    public static let staleMessage = "The branch changed since you wrote a comment. Choose its current line before submitting."
    public static let notSubmittableMessage = "Add your feedback and check your permissions before submitting."
    public static let submitFailureFallback = "The provider could not complete this action. Try again."
    public static let draftRowCurrentFooter = "Tap to edit"
    public static let draftRowStaleFooter = "Branch changed · Tap to choose a new line"
    /// RN blocked-line-comments sentence with the forge's change request noun (PullRequestReviewSheet.tsx:258-264).
    public static func lineCommentsBlockedMessage(changeRequestSingular: String) -> String {
        "You can no longer submit line comments on this \(changeRequestSingular). Your drafts are kept here."
    }

    // PullRequestInlineCommentScreen.tsx copy.
    public static func inlineCommentTitle(isEditing: Bool) -> String {
        isEditing ? "Edit review comment" : "Review comment"
    }
    public static func inlineCommentSubtitle(number: Int, position: ReviewPosition) -> String {
        "#\(number) · \(position.label)"
    }
    public static func saveTitle(isBusy: Bool) -> String { isBusy ? "Saving…" : "Save draft" }
    public static let inlineCommentPlaceholder = "Write feedback on this line…"
    public static let inlineCommentPrivacyNote = "Saved comments are private until you submit your review."
    public static let inlineCommentStaleMessage = "The branch changed. Return to the current diff and select the line again."
    public static let deleteDraftTitle = "Delete draft"
    public static let deleteDraftConfirmTitle = "Delete this draft?"
    public static let deleteDraftConfirmMessage = "Your other review comments will be kept."
    public static let copyLineTitle = "Copy line"
}

// MARK: - PR discussions (PullRequestDiscussionScreen.tsx, pullRequestDiffComments.ts)

public struct ReviewThreadComment: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let authorLogin: String?
    public let body: String
    public let createdAtMs: UInt64

    public init(id: String, authorLogin: String?, body: String, createdAtMs: UInt64) {
        self.id = id
        self.authorLogin = authorLogin
        self.body = body
        self.createdAtMs = createdAtMs
    }
}

/// RN 'PullRequestReviewThread' fields the diff and discussion screens read.
public struct ReviewThread: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let path: String?
    public let line: Int?
    public let side: ReviewDiffSide
    public var isResolved: Bool
    public let isOutdated: Bool
    public var comments: [ReviewThreadComment]
    public let commentCount: Int?

    public init(
        id: String,
        path: String?,
        line: Int?,
        side: ReviewDiffSide = .right,
        isResolved: Bool = false,
        isOutdated: Bool = false,
        comments: [ReviewThreadComment],
        commentCount: Int? = nil
    ) {
        self.id = id
        self.path = path
        self.line = line
        self.side = side
        self.isResolved = isResolved
        self.isOutdated = isOutdated
        self.comments = comments
        self.commentCount = commentCount
    }

    /// Comments in time order (PullRequestDiscussionScreen.tsx:158-162).
    public var orderedComments: [ReviewThreadComment] {
        comments.sorted { $0.createdAtMs == $1.createdAtMs ? $0.id < $1.id : $0.createdAtMs < $1.createdAtMs }
    }
}

public enum ReviewDiscussionRules {
    /// RN 'discussionCommentCountLabel' (pullRequestDiffComments.ts:21-23).
    public static func commentCountLabel(_ count: Int) -> String {
        "\(count) \(count == 1 ? "comment" : "comments")"
    }

    /// RN discussion annotation text (pullRequestDiffComments.ts:76-83).
    public static func annotationText(_ thread: ReviewThread) -> String {
        let first = thread.comments.first
        let author = first?.authorLogin ?? "Discussion"
        let resolved = thread.isResolved ? " · Resolved" : ""
        let count = commentCountLabel(thread.commentCount ?? thread.comments.count)
        return "\(author)\(resolved)\n\(first?.body ?? "")\n\(count) · Tap to open"
    }

    public static func annotationLabel(_ thread: ReviewThread) -> String {
        thread.line.map(String.init) ?? "file"
    }

    /// RN draft annotation text (pullRequestDiffComments.ts:96-101).
    public static func draftAnnotationText(_ draft: PendingReviewComment) -> String {
        "Pending review · Tap to edit\n\(draft.body)"
    }

    /// RN toolbar label (PullRequestDiscussionScreen.tsx:171).
    public static func resolveLabel(isResolved: Bool) -> String { isResolved ? "Unresolve" : "Resolve" }

    /// RN status line (PullRequestDiscussionScreen.tsx:239-242).
    public static func statusLabel(_ thread: ReviewThread) -> String {
        (thread.isResolved ? "Resolved" : "Unresolved") + (thread.isOutdated ? " · Outdated" : "")
    }

    /// RN location line (PullRequestDiscussionScreen.tsx:232-237).
    public static func locationLabel(_ thread: ReviewThread) -> String? {
        guard let path = thread.path else { return nil }
        return path + (thread.line.map { ":\($0)" } ?? "")
    }

    public static func replyTitle(isBusy: Bool) -> String { isBusy ? "Posting…" : "Reply" }
    public static let title = "Discussion"
    public static let replyPlaceholder = "Reply…"
    public static let replyPosted = "Reply posted."
    public static let unavailable = "This discussion is no longer available."
    public static let unknownAuthor = "Unknown author"
    public static let actionFailureFallback = "The provider could not complete this action."
}

/// One inline row the PR diff adds after an anchor line (RN 'annotatePullRequestDiff').
public enum ReviewInlineAnnotation: Sendable, Equatable, Identifiable {
    case discussion(ReviewThread)
    case draft(PendingReviewComment)

    public var id: String {
        switch self {
        case .discussion(let thread): return "discussion:\(thread.id)"
        case .draft(let draft): return "draft:\(draft.id)"
        }
    }
}

public enum ReviewAnnotationLayout {
    /// RN 'annotatePullRequestDiff' (pullRequestDiffComments.ts:34-105) for one file. Returns the annotations shown
    /// at the top of the file (threads without a line) and those after each line index. Outdated threads and drafts
    /// written against another head are not shown; a later line row with the same side and number wins the anchor.
    public static func annotations(
        path: String,
        lines: [DiffLineItem],
        threads: [ReviewThread],
        drafts: [PendingReviewComment],
        headSHA: String?
    ) -> (fileLevel: [ReviewInlineAnnotation], byLineIndex: [Int: [ReviewInlineAnnotation]]) {
        var anchors: [String: Int] = [:]
        for (index, line) in lines.enumerated() where line.kind != .noNewline {
            if let old = line.oldLine { anchors["left:\(old)"] = index }
            if let new = line.newLine { anchors["right:\(new)"] = index }
        }
        var fileLevel: [ReviewInlineAnnotation] = []
        var byLine: [Int: [ReviewInlineAnnotation]] = [:]
        for thread in threads where !thread.isOutdated && thread.path == path {
            if let line = thread.line {
                if let index = anchors["\(thread.side.rawValue):\(line)"] {
                    byLine[index, default: []].append(.discussion(thread))
                }
            } else {
                fileLevel.append(.discussion(thread))
            }
        }
        for draft in drafts where draft.headSHA == headSHA && draft.path == path {
            if let index = anchors["\(draft.position.side.rawValue):\(draft.position.line)"] {
                byLine[index, default: []].append(.draft(draft))
            }
        }
        return (fileLevel, byLine)
    }
}

// MARK: - PR review service seam

public struct PRInlineReviewContext: Sendable, Equatable {
    public let prID: String
    public let number: Int
    public let repository: String
    public let title: String
    public let headSHA: String
    public let files: [DiffFileDetail]
    public var threads: [ReviewThread]
    public let permissions: PRReviewPermissions

    public init(
        prID: String,
        number: Int,
        repository: String,
        title: String,
        headSHA: String,
        files: [DiffFileDetail],
        threads: [ReviewThread],
        permissions: PRReviewPermissions
    ) {
        self.prID = prID
        self.number = number
        self.repository = repository
        self.title = title
        self.headSHA = headSHA
        self.files = files
        self.threads = threads
        self.permissions = permissions
    }
}

/// RN 'PullRequestReviewCommentDraft' as sent (PullRequestReviewSheet.tsx:126-133 drops id, headSha and code).
public struct PRReviewSubmissionComment: Sendable, Equatable, Hashable {
    public let path: String
    public let oldPath: String?
    public let position: ReviewPosition
    /// The start of a range on hosts that support range comments (pullRequest.ts:904-905). The mobile PR diff
    /// comments on one line, so it is nil from this screen.
    public let startPosition: ReviewPosition?
    public let body: String

    public init(path: String, oldPath: String?, position: ReviewPosition, startPosition: ReviewPosition? = nil, body: String) {
        self.path = path
        self.oldPath = oldPath
        self.position = position
        self.startPosition = startPosition
        self.body = body
    }
}

public struct PRReviewSubmission: Sendable, Equatable {
    public let verdict: ReviewVerdict
    public let body: String
    public let comments: [PRReviewSubmissionComment]
    public let expectedHeadSHA: String

    public init(verdict: ReviewVerdict, body: String, comments: [PRReviewSubmissionComment], expectedHeadSHA: String) {
        self.verdict = verdict
        self.body = body
        self.comments = comments
        self.expectedHeadSHA = expectedHeadSHA
    }
}

public protocol PRInlineReviewService: Sendable {
    func loadReviewContext(prID: String) async throws -> PRInlineReviewContext
    func submitReview(prID: String, submission: PRReviewSubmission) async throws
    func replyToThread(prID: String, threadID: String, body: String) async throws -> ReviewThreadComment
    func setThreadResolved(prID: String, threadID: String, resolved: Bool) async throws -> ReviewThread
}

// MARK: - Decision history (apps/mobile/src/features/settings/SettingsDecisionInboxRouteScreen.tsx)

/// RN durable decision status (packages/contracts/src/decisions.ts:9).
public enum DecisionHistoryStatus: String, CaseIterable, Sendable, Equatable, Hashable, Codable {
    case open
    case answered
    case expired
    case withdrawn

    /// RN 'decisionStatusLabel' (SettingsDecisionInboxRouteScreen.tsx:24-35).
    public var label: String {
        switch self {
        case .open: return "Open"
        case .answered: return "Answered"
        case .expired: return "Expired"
        case .withdrawn: return "Withdrawn"
        }
    }
}

public struct DecisionHistoryOption: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let consequence: String?

    public init(id: String, label: String, consequence: String? = nil) {
        self.id = id
        self.label = label
        self.consequence = consequence
    }
}

public struct DecisionHistoryQuestionOption: Sendable, Equatable, Hashable {
    public let label: String
    public let description: String
    public let value: String?

    public init(label: String, description: String, value: String? = nil) {
        self.label = label
        self.description = description
        self.value = value
    }

    public var key: String { value ?? label }
}

public struct DecisionHistoryQuestion: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let question: String
    public let options: [DecisionHistoryQuestionOption]

    public init(id: String, question: String, options: [DecisionHistoryQuestionOption]) {
        self.id = id
        self.question = question
        self.options = options
    }
}

/// RN 'DecisionItem' fields the history screen reads (SettingsDecisionInboxRouteScreen.tsx:189-247).
public struct DecisionHistoryItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let environmentID: String?
    public let host: String?
    public let title: String
    public let context: String
    public let status: DecisionHistoryStatus
    public let requiredProfile: String
    public let humanRequired: Bool
    public let pendingQuestions: [DecisionHistoryQuestion]
    public let options: [DecisionHistoryOption]
    public let recommendedOptionID: String?
    public let answer: String?
    public let answeredBy: String?
    public let answeredByLabel: String?
    public let expiresAt: Date?

    public init(
        id: String,
        environmentID: String? = nil,
        host: String? = nil,
        title: String,
        context: String,
        status: DecisionHistoryStatus,
        requiredProfile: String,
        humanRequired: Bool = false,
        pendingQuestions: [DecisionHistoryQuestion] = [],
        options: [DecisionHistoryOption] = [],
        recommendedOptionID: String? = nil,
        answer: String? = nil,
        answeredBy: String? = nil,
        answeredByLabel: String? = nil,
        expiresAt: Date? = nil
    ) {
        self.id = id
        self.environmentID = environmentID
        self.host = host
        self.title = title
        self.context = context
        self.status = status
        self.requiredProfile = requiredProfile
        self.humanRequired = humanRequired
        self.pendingQuestions = pendingQuestions
        self.options = options
        self.recommendedOptionID = recommendedOptionID
        self.answer = answer
        self.answeredBy = answeredBy
        self.answeredByLabel = answeredByLabel
        self.expiresAt = expiresAt
    }

    /// RN row key (SettingsDecisionInboxRouteScreen.tsx:190-194).
    public func rowKey(sectionEnvironmentID: String) -> String {
        "\(environmentID ?? sectionEnvironmentID)|\(host ?? "")|\(id)"
    }
}

public struct DecisionHistoryUnavailableHost: Sendable, Equatable, Hashable {
    public let host: String
    public let message: String

    public init(host: String, message: String) {
        self.host = host
        self.message = message
    }
}

public struct DecisionHistoryPage: Sendable, Equatable {
    public let items: [DecisionHistoryItem]
    public let truncated: Bool
    public let unavailableHosts: [DecisionHistoryUnavailableHost]

    public init(items: [DecisionHistoryItem], truncated: Bool = false, unavailableHosts: [DecisionHistoryUnavailableHost] = []) {
        self.items = items
        self.truncated = truncated
        self.unavailableHosts = unavailableHosts
    }
}

/// A selected, connected machine whose decisions the screen lists (RN 'selectedTargets').
public struct DecisionHistoryEnvironment: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

/// RN 'savedConnectionsById' emptiness and 'selectedTargets' (SettingsDecisionInboxRouteScreen.tsx:62-71).
public struct DecisionHistoryTargets: Sendable, Equatable {
    public let hasPairedMachines: Bool
    public let environments: [DecisionHistoryEnvironment]

    public init(hasPairedMachines: Bool, environments: [DecisionHistoryEnvironment]) {
        self.hasPairedMachines = hasPairedMachines
        self.environments = environments
    }
}

public enum DecisionHistoryRules {
    /// RN query limit (SettingsDecisionInboxRouteScreen.tsx:131).
    public static let pageLimit = 100

    /// RN 'decisionProfileLabel' (SettingsDecisionInboxRouteScreen.tsx:37-58).
    public static func profileLabel(_ profile: String) -> String {
        switch profile.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "owner": return "Owner"
        case "worker": return "Worker"
        case "operator": return "Operator"
        case "reviewer": return "Reviewer"
        case "admin": return "Admin"
        case "member": return "Member"
        case "maintainer": return "Maintainer"
        case "readonly", "read-only": return "Read-only"
        default: return "Answer as: \(profile)"
        }
    }

    /// RN status line (SettingsDecisionInboxRouteScreen.tsx:200-204).
    public static func statusLine(_ item: DecisionHistoryItem) -> String {
        var line = "\(item.status.label) · \(profileLabel(item.requiredProfile))"
        if item.humanRequired { line += " · Human response required" }
        if let host = item.host, !host.isEmpty { line += " · \(host)" }
        return line
    }

    /// RN option line (SettingsDecisionInboxRouteScreen.tsx:219-228).
    public static func optionLine(_ option: DecisionHistoryOption, recommendedOptionID: String?) -> String {
        let label = recommendedOptionID == option.id ? "\(option.label) (recommended)" : option.label
        guard let consequence = option.consequence, !consequence.isEmpty else { return label }
        return "\(label): \(consequence)"
    }

    /// RN question option line (SettingsDecisionInboxRouteScreen.tsx:208-215).
    public static func questionOptionLine(_ option: DecisionHistoryQuestionOption) -> String {
        "\(option.label): \(option.description)"
    }

    /// Options show only when the item has no pending questions (SettingsDecisionInboxRouteScreen.tsx:218).
    public static func showsOptions(_ item: DecisionHistoryItem) -> Bool {
        item.pendingQuestions.isEmpty
    }

    /// RN answered line (SettingsDecisionInboxRouteScreen.tsx:229-239).
    public static func answeredLine(_ item: DecisionHistoryItem) -> String? {
        guard let answer = item.answer, !answer.isEmpty else { return nil }
        let label = item.options.first { $0.id == answer }?.label ?? answer
        var line = "Answered: \(label)"
        if let by = item.answeredByLabel ?? item.answeredBy, !by.isEmpty { line += " · \(by)" }
        return line
    }

    /// RN 'Expires {date}' with the formatting locale (SettingsDecisionInboxRouteScreen.tsx:240-246).
    public static func expiresLine(_ item: DecisionHistoryItem, locale: Locale = .current, timeZone: TimeZone = .current) -> String? {
        guard let expiresAt = item.expiresAt else { return nil }
        var style = Date.FormatStyle(date: .numeric, time: .standard)
        style.locale = locale
        style.timeZone = timeZone
        return "Expires \(expiresAt.formatted(style))"
    }

    public static func unavailableHostLine(_ failure: DecisionHistoryUnavailableHost) -> String {
        "\(failure.host): \(failure.message)"
    }

    public static func toggleTitle(includeClosed: Bool) -> String {
        includeClosed ? "Show open only" : "Show answered and expired"
    }

    /// RN empty copy (SettingsDecisionInboxRouteScreen.tsx:174-185).
    public static func emptyTitle(includeClosed: Bool) -> String {
        includeClosed ? "No decisions yet." : "No open decisions."
    }

    public static func emptyDetail(includeClosed: Bool) -> String {
        includeClosed
            ? "Decisions requested by agents on this machine will appear here."
            : "When an agent needs a choice or approval, it appears here and in the Inbox tab."
    }

    public static let title = "Decision inbox"
    public static let intro = "Decisions your agents asked for. Answer open decisions in the Inbox tab."
    public static let unpairedMessage = "Pair a machine to see the decisions its agents ask for."
    public static let pairMachineTitle = "Pair a machine"
    public static let disconnectedMessage = "Decisions show here when a paired machine is connected."
    public static let refreshTitle = "Refresh"
    public static let loadErrorFallback = "Could not load decisions. Try Refresh."
    public static let loadingMessage = "Loading decisions…"
    public static let truncatedMessage = "Some decisions are not shown."
}

public protocol DecisionHistoryService: Sendable {
    func loadTargets() async -> DecisionHistoryTargets
    /// RN 'serverEnvironment.decisionItems' with 'limit: 100' and 'status: "open"' unless closed items are included.
    func loadDecisions(environmentID: String, includeClosed: Bool, limit: Int) async throws -> DecisionHistoryPage
}

// MARK: - Preview services (fixture data for previews, snapshots and tests)

public actor PreviewPRInlineReviewService: PRInlineReviewService {
    public private(set) var context: PRInlineReviewContext
    public private(set) var submissions: [PRReviewSubmission] = []
    public var forcedError: GoatCoreError?

    public init(context: PRInlineReviewContext = PreviewPRInlineReviewService.sampleContext) {
        self.context = context
    }

    public func setForcedError(_ error: GoatCoreError?) { forcedError = error }
    public func setContext(_ context: PRInlineReviewContext) { self.context = context }

    public func loadReviewContext(prID: String) async throws -> PRInlineReviewContext {
        if let forcedError { throw forcedError }
        return context
    }

    public func submitReview(prID: String, submission: PRReviewSubmission) async throws {
        if let forcedError { throw forcedError }
        submissions.append(submission)
    }

    public func replyToThread(prID: String, threadID: String, body: String) async throws -> ReviewThreadComment {
        if let forcedError { throw forcedError }
        let comment = ReviewThreadComment(id: "reply-\(UUID().uuidString)", authorLogin: "you", body: body, createdAtMs: 1_766_100_000_000)
        if let index = context.threads.firstIndex(where: { $0.id == threadID }) {
            context.threads[index].comments.append(comment)
        }
        return comment
    }

    public func setThreadResolved(prID: String, threadID: String, resolved: Bool) async throws -> ReviewThread {
        if let forcedError { throw forcedError }
        guard let index = context.threads.firstIndex(where: { $0.id == threadID }) else {
            throw GoatCoreError.rpcFailure(message: "This discussion is no longer available.")
        }
        context.threads[index].isResolved = resolved
        return context.threads[index]
    }

    public static let sampleHeadSHA = "4f1c2a9e7b3d5c6f8a0b1c2d3e4f5a6b7c8d9e0f"

    public static var sampleContext: PRInlineReviewContext {
        let path = "apps/mobile-ios/Sources/Features/Inbox/InboxViewModel.swift"
        let hunk = DiffHunkItem(
            header: "@@ -42,7 +42,9 @@ public final class InboxViewModel",
            heading: "public final class InboxViewModel",
            oldStart: 42,
            oldCount: 7,
            newStart: 42,
            newCount: 9,
            lines: [
                DiffLineItem(kind: .context, oldLine: 42, newLine: 42, content: "    public func approve(itemID: String) async -> Bool {"),
                DiffLineItem(kind: .deletion, oldLine: 43, newLine: nil, content: "        guard !isBusy else { return false }"),
                DiffLineItem(kind: .addition, oldLine: nil, newLine: 43, content: "        guard busyItemIDs.insert(itemID).inserted else {"),
                DiffLineItem(kind: .addition, oldLine: nil, newLine: 44, content: "            return false"),
                DiffLineItem(kind: .addition, oldLine: nil, newLine: 45, content: "        }"),
                DiffLineItem(kind: .context, oldLine: 44, newLine: 46, content: "        defer { busyItemIDs.remove(itemID) }"),
                DiffLineItem(kind: .context, oldLine: 45, newLine: 47, content: "        return await resolve(itemID)"),
            ]
        )
        let file = DiffFileDetail(
            summary: DiffFileSummaryItem(path: path, status: .modified, additions: 3, deletions: 1, syntaxHint: "swift"),
            hunks: [hunk]
        )
        let second = DiffFileDetail(
            summary: DiffFileSummaryItem(path: "apps/mobile-ios/README.md", status: .modified, additions: 1, deletions: 0, syntaxHint: "markdown"),
            hunks: [
                DiffHunkItem(
                    header: "@@ -12,2 +12,3 @@",
                    oldStart: 12,
                    oldCount: 2,
                    newStart: 12,
                    newCount: 3,
                    lines: [
                        DiffLineItem(kind: .context, oldLine: 12, newLine: 12, content: "## Inbox"),
                        DiffLineItem(kind: .addition, oldLine: nil, newLine: 13, content: "Approvals hold one in-flight request per item."),
                        DiffLineItem(kind: .context, oldLine: 13, newLine: 14, content: ""),
                    ]
                ),
            ]
        )
        return PRInlineReviewContext(
            prID: "pr-6472",
            number: 6472,
            repository: "goat-si/goat",
            title: "Native iOS design tokens",
            headSHA: sampleHeadSHA,
            files: [file, second],
            threads: [
                ReviewThread(
                    id: "thread-1",
                    path: path,
                    line: 43,
                    side: .right,
                    comments: [
                        ReviewThreadComment(
                            id: "c-1",
                            authorLogin: "mina",
                            body: "Should a second tap on another item wait here?",
                            createdAtMs: 1_766_000_000_000
                        ),
                    ]
                ),
            ],
            permissions: PRReviewPermissions()
        )
    }
}

public actor PreviewDecisionHistoryService: DecisionHistoryService {
    public var targets: DecisionHistoryTargets
    public var pagesByEnvironment: [String: DecisionHistoryPage]
    public var failingEnvironmentIDs: Set<String> = []
    public private(set) var requests: [(environmentID: String, includeClosed: Bool, limit: Int)] = []

    public init(
        targets: DecisionHistoryTargets = PreviewDecisionHistoryService.sampleTargets,
        pagesByEnvironment: [String: DecisionHistoryPage] = PreviewDecisionHistoryService.samplePages
    ) {
        self.targets = targets
        self.pagesByEnvironment = pagesByEnvironment
    }

    public func setFailing(_ environmentIDs: Set<String>) { failingEnvironmentIDs = environmentIDs }
    public func setPage(_ page: DecisionHistoryPage, for environmentID: String) { pagesByEnvironment[environmentID] = page }
    public func requestCount() -> Int { requests.count }
    public func lastRequest() -> (environmentID: String, includeClosed: Bool, limit: Int)? { requests.last }

    public func loadTargets() async -> DecisionHistoryTargets { targets }

    public func loadDecisions(environmentID: String, includeClosed: Bool, limit: Int) async throws -> DecisionHistoryPage {
        requests.append((environmentID, includeClosed, limit))
        if failingEnvironmentIDs.contains(environmentID) {
            throw GoatCoreError.environmentOffline(environmentID: environmentID)
        }
        let page = pagesByEnvironment[environmentID] ?? DecisionHistoryPage(items: [])
        let items = includeClosed ? page.items : page.items.filter { $0.status == .open }
        return DecisionHistoryPage(items: Array(items.prefix(limit)), truncated: page.truncated, unavailableHosts: page.unavailableHosts)
    }

    public static let sampleTargets = DecisionHistoryTargets(
        hasPairedMachines: true,
        environments: [DecisionHistoryEnvironment(id: "env-studio", label: "mac-studio")]
    )

    public static var samplePages: [String: DecisionHistoryPage] {
        [
            "env-studio": DecisionHistoryPage(
                items: [
                    DecisionHistoryItem(
                        id: "dec-store",
                        host: "mac-studio",
                        title: "Pick the outbox store",
                        context: "The outbox needs a durable store before offline send ships.",
                        status: .open,
                        requiredProfile: "owner",
                        humanRequired: true,
                        options: [
                            DecisionHistoryOption(id: "sqlite", label: "SQLite", consequence: "One file, WAL mode"),
                            DecisionHistoryOption(id: "files", label: "Plain files", consequence: "No migrations"),
                        ],
                        recommendedOptionID: "sqlite",
                        expiresAt: Date(timeIntervalSince1970: 1_766_200_000)
                    ),
                    DecisionHistoryItem(
                        id: "dec-merge",
                        host: "mac-studio",
                        title: "Merge method for the release branch",
                        context: "Release notes are generated from merge commits.",
                        status: .answered,
                        requiredProfile: "maintainer",
                        options: [
                            DecisionHistoryOption(id: "squash", label: "Squash"),
                            DecisionHistoryOption(id: "merge", label: "Merge commit"),
                        ],
                        recommendedOptionID: "squash",
                        answer: "squash",
                        answeredBy: "jun",
                        answeredByLabel: "Jun"
                    ),
                    DecisionHistoryItem(
                        id: "dec-retry",
                        title: "Retry the flaky upload?",
                        context: "The TestFlight upload timed out twice.",
                        status: .expired,
                        requiredProfile: "read-only"
                    ),
                ]
            ),
        ]
    }
}
