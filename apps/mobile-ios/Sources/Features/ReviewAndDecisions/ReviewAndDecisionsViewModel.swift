import Foundation
import Observation

// Wave 12E-iOS view models. RED-FIRST SKELETON: API only; the implementation lands in the next commit.

public enum PRInlineReviewLoadState: Sendable, Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}

public struct ReviewSelectedLine: Sendable, Equatable, Hashable {
    public let path: String
    public let lineIndex: Int

    public init(path: String, lineIndex: Int) {
        self.path = path
        self.lineIndex = lineIndex
    }
}

/// The open inline comment editor (RN 'PullRequestInlineCommentScreen' params plus its body).
public struct ReviewInlineCommentComposer: Sendable, Equatable {
    public let commentID: String
    public let path: String
    public let oldPath: String?
    public let position: ReviewPosition
    public let headSHA: String
    public let code: String
    public let isEditing: Bool
    public var body: String

    public init(commentID: String, path: String, oldPath: String?, position: ReviewPosition, headSHA: String, code: String, isEditing: Bool, body: String) {
        self.commentID = commentID
        self.path = path
        self.oldPath = oldPath
        self.position = position
        self.headSHA = headSHA
        self.code = code
        self.isEditing = isEditing
        self.body = body
    }
}

@Observable
@MainActor
public final class PRInlineReviewViewModel {
    public let prID: String
    public let service: any PRInlineReviewService
    public private(set) var loadState: PRInlineReviewLoadState = .idle
    public private(set) var context: PRInlineReviewContext?
    public private(set) var selectedFilePath: String?
    public private(set) var selectedLine: ReviewSelectedLine?
    public private(set) var draft: PendingReviewDraft
    public private(set) var requestedVerdict: ReviewVerdict = .comment
    public private(set) var replacingDraftID: String?
    public private(set) var composer: ReviewInlineCommentComposer?
    public var isSubmitSheetPresented = false
    public private(set) var isSubmitting = false
    public private(set) var submitError: String?
    public private(set) var openDiscussionID: String?
    public var replyBody: String = ""
    public private(set) var isDiscussionBusy = false
    public private(set) var discussionError: String?
    public private(set) var discussionNotice: String?
    public private(set) var lastCopiedLine: String?
    private let makeID: @Sendable () -> String

    public init(prID: String, service: any PRInlineReviewService, draft: PendingReviewDraft = PendingReviewDraft(), makeID: @escaping @Sendable () -> String = { UUID().uuidString }) {
        self.prID = prID
        self.service = service
        self.draft = draft
        self.makeID = makeID
    }

    public var files: [DiffFileDetail] { [] }
    public var selectedFile: DiffFileDetail? { nil }
    public func lines(for path: String) -> [DiffLineItem] { [] }
    public var headSHA: String? { nil }
    public var permissions: PRReviewPermissions { PRReviewPermissions() }
    public var offeredVerdicts: [ReviewVerdict] { [] }
    public var effectiveVerdict: ReviewVerdict? { nil }
    public var summaryRequired: Bool { false }
    public var isStale: Bool { false }
    public var canSubmit: Bool { true }
    public var canCommentOnDiff: Bool { true }
    public var lineCommentLabel: String { "" }
    public var submitEntryTitle: String? { nil }
    public var openDiscussion: ReviewThread? { nil }
    public func annotations(for path: String) -> (fileLevel: [ReviewInlineAnnotation], byLineIndex: [Int: [ReviewInlineAnnotation]]) { ([], [:]) }
    public func load() async {}
    public func selectFile(_ path: String) {}
    public func tapLine(path: String, lineIndex: Int) {}
    public func longPressLine(path: String, lineIndex: Int) {}
    public func commentOnSelectedLine() {}
    public func copySelectedLine() -> String? { nil }
    public func openAnnotation(_ annotation: ReviewInlineAnnotation) {}
    public func updateComposerBody(_ body: String) {}
    public var canSaveComment: Bool { true }
    public func saveComment() -> Bool { true }
    public func deleteComposerDraft() {}
    public func cancelComposer() {}
    public func setSummary(_ summary: String) {}
    public func selectVerdict(_ verdict: ReviewVerdict) {}
    public func presentSubmitSheet() {}
    public func openPendingComment(id: String) {}
    public func submitReview() async -> Bool { true }
    public func openDiscussion(id: String) {}
    public func closeDiscussion() {}
    public func postReply() async -> Bool { true }
    public func toggleResolved() async -> Bool { true }
}

public struct DecisionHistorySectionState: Sendable, Equatable {
    public var page: DecisionHistoryPage?
    public var errorMessage: String?
    public var isPending: Bool

    public init(page: DecisionHistoryPage? = nil, errorMessage: String? = nil, isPending: Bool = false) {
        self.page = page
        self.errorMessage = errorMessage
        self.isPending = isPending
    }
}

public enum DecisionHistoryScreenState: Sendable, Equatable {
    case loadingTargets
    case unpaired
    case disconnected
    case environments([DecisionHistoryEnvironment])
}

@Observable
@MainActor
public final class DecisionHistoryViewModel {
    public let service: any DecisionHistoryService
    public private(set) var targets: DecisionHistoryTargets?
    public private(set) var includeClosed = false
    public private(set) var sections: [String: DecisionHistorySectionState] = [:]

    public init(service: any DecisionHistoryService) {
        self.service = service
    }

    public var screenState: DecisionHistoryScreenState { .loadingTargets }
    public func section(for environmentID: String) -> DecisionHistorySectionState { DecisionHistorySectionState() }
    public func load() async {}
    public func refresh(environmentID: String) async {}
    public func toggleIncludeClosed() async {}
}
