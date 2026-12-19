import Foundation
import Testing
@testable import GoatMobileiOSCore

@Suite("M3-INT iOS Round 4 — Resolved Question & Approval Feed Parity")
struct M3IntiOSRound4FeedResolutionTests {
    @Test("Resolved question from request.opened + request.resolved projects standalone answered row in feed and survives reopen")
    func resolvedQuestionProjectsStandaloneAnsweredRowInFeed() {
        let pageJSON = """
        {
          "lines": [
            {
              "seq": 1,
              "type": "input.accepted",
              "inputId": "inp-q1",
              "text": "Help me pick a layout",
              "at": "2026-12-19T09:49:00.000Z"
            },
            {
              "seq": 2,
              "type": "run.started",
              "runId": "run-q1",
              "at": "2026-12-19T09:49:00.100Z"
            },
            {
              "seq": 3,
              "type": "request.opened",
              "requestId": "req-layout-1",
              "runId": "run-q1",
              "kind": "question",
              "summary": "Which layout should be used?",
              "item": {
                "id": "item-q1",
                "type": "user_input_request",
                "requestId": "req-layout-1",
                "questions": [
                  {
                    "id": "layout",
                    "header": "Layout",
                    "question": "Which layout should be used?",
                    "options": [
                      { "label": "Compact", "value": "compact", "description": "Dense cards" },
                      { "label": "Spacious", "value": "spacious", "description": "Airy cards" }
                    ],
                    "allowCustomAnswer": true
                  }
                ]
              },
              "at": "2026-12-19T09:49:01.000Z"
            },
            {
              "seq": 4,
              "type": "request.resolved",
              "requestId": "req-layout-1",
              "outcome": "answered",
              "answers": { "layout": ["compact"] },
              "at": "2026-12-19T09:49:05.000Z"
            },
            {
              "seq": 5,
              "type": "run.finished",
              "runId": "run-q1",
              "outcome": "completed",
              "at": "2026-12-19T09:49:06.000Z"
            }
          ]
        }
        """

        let projected = LiveGoatCoreClientProjections.projectThreadPage(json: pageJSON, activeMarkdownOverride: nil)
        let feed = LiveGoatCoreClientFeedProjection.projectFeedSource(
            json: pageJSON,
            messages: projected.messages,
            isStreamingActive: false
        )

        #expect(ThreadPendingRequests.questions(in: projected.messages).isEmpty)
        let questionActivities = feed?.entries.compactMap { entry -> ThreadFeedActivity? in
            guard case .activity(let act) = entry, act.kind == .userInputRequest else { return nil }
            return act
        } ?? []
        #expect(questionActivities.count == 1)
        let questionActivity = questionActivities.first
        #expect(questionActivity?.label == "Which layout should be used?")
        #expect(questionActivity?.questionAnswer == "Compact")
        #expect(questionActivity?.lifecycle == .completed)

        // Verify the trunk feed presenter actually renders it standalone outside any work-log fold.
        let resolved = ThreadFeedSourceResolver.resolve(feed: feed, messages: projected.messages, isStreamingActive: false)
        let presented = ThreadFeedPresenter.presentedRows(
            for: resolved.source,
            disclosure: ThreadFeedDisclosure(),
            timingKnown: resolved.timingKnown
        )
        let workRows = presented.compactMap { row -> [ThreadWorkActivityRow]? in
            guard case .workLog(let model) = row else { return nil }
            return model.rows
        }.flatMap { $0 }
        #expect(workRows.contains { $0.activity.kind == .userInputRequest && $0.activity.questionAnswer == "Compact" })
    }

    @Test("item.completed(user_input_request) linked by (runId, itemId) + request.resolved deduplicates to one answered row and handles nested answers")
    func itemCompletedLinkedQuestionDeduplicatesAndParsesNestedAnswers() {
        let pageJSON = """
        {
          "lines": [
            { "seq": 1, "type": "run.started", "runId": "run-link", "at": "2026-12-19T09:49:00.000Z" },
            {
              "seq": 2,
              "type": "request.opened",
              "requestId": "host-req-99",
              "runId": "run-link",
              "itemId": "provider-item-7",
              "kind": "question",
              "summary": "Pick density",
              "at": "2026-12-19T09:49:01.000Z"
            },
            {
              "seq": 3,
              "type": "item.completed",
              "runId": "run-link",
              "item": {
                "id": "provider-item-7",
                "type": "user_input_request",
                "requestId": "codex-native-7",
                "questions": [
                  {
                    "id": "density",
                    "header": "Density",
                    "question": "Which layout should be used?",
                    "options": [
                      { "label": "Compact", "value": "compact" },
                      { "label": "Comfortable", "value": "comfortable" }
                    ]
                  }
                ]
              },
              "at": "2026-12-19T09:49:02.000Z"
            },
            {
              "seq": 4,
              "type": "request.resolved",
              "requestId": "host-req-99",
              "outcome": "answered",
              "answers": { "density": { "answers": ["compact"] } },
              "at": "2026-12-19T09:49:05.000Z"
            }
          ]
        }
        """

        let projected = LiveGoatCoreClientProjections.projectThreadPage(json: pageJSON, activeMarkdownOverride: nil)
        let feed = LiveGoatCoreClientFeedProjection.projectFeedSource(
            json: pageJSON,
            messages: projected.messages,
            isStreamingActive: false
        )

        #expect(ThreadPendingRequests.questions(in: projected.messages).isEmpty)
        let questionActivities = feed?.entries.compactMap { entry -> ThreadFeedActivity? in
            guard case .activity(let act) = entry, act.kind == .userInputRequest else { return nil }
            return act
        } ?? []
        #expect(questionActivities.count == 1)
        #expect(questionActivities.first?.label == "Which layout should be used?")
        #expect(questionActivities.first?.questionAnswer == "Compact")
    }

    @Test("Multi-question answered summary and dismissed question map cleanly")
    func multiQuestionAndDismissedQuestionMapCleanly() {
        let pageJSON = """
        {
          "lines": [
            { "seq": 1, "type": "run.started", "runId": "run-m1", "at": "2026-12-19T09:50:00.000Z" },
            {
              "seq": 2,
              "type": "request.opened",
              "requestId": "req-multi",
              "runId": "run-m1",
              "kind": "question",
              "summary": "Configure build",
              "item": {
                "id": "it-multi",
                "type": "user_input_request",
                "questions": [
                  { "id": "q1", "question": "Layout?", "options": [{ "label": "Compact", "value": "compact" }] },
                  { "id": "q2", "question": "Theme?", "options": [{ "label": "Dark", "value": "dark" }] }
                ]
              },
              "at": "2026-12-19T09:50:01.000Z"
            },
            {
              "seq": 3,
              "type": "request.resolved",
              "requestId": "req-multi",
              "outcome": "answered",
              "answers": { "q1": "compact", "q2": ["dark"] },
              "at": "2026-12-19T09:50:02.000Z"
            },
            {
              "seq": 4,
              "type": "request.opened",
              "requestId": "req-dismissed",
              "runId": "run-m1",
              "kind": "question",
              "summary": "Optional telemetry?",
              "at": "2026-12-19T09:50:03.000Z"
            },
            {
              "seq": 5,
              "type": "request.resolved",
              "requestId": "req-dismissed",
              "outcome": "cancel",
              "at": "2026-12-19T09:50:04.000Z"
            }
          ]
        }
        """

        let projected = LiveGoatCoreClientProjections.projectThreadPage(json: pageJSON, activeMarkdownOverride: nil)
        let feed = LiveGoatCoreClientFeedProjection.projectFeedSource(
            json: pageJSON,
            messages: projected.messages,
            isStreamingActive: false
        )
        let questions = feed?.entries.compactMap { entry -> ThreadFeedActivity? in
            guard case .activity(let act) = entry, act.kind == .userInputRequest else { return nil }
            return act
        } ?? []
        #expect(questions.count == 2)
        #expect(questions[0].label == "Configure build")
        #expect(questions[0].questionAnswer == "Compact · Dark")
        #expect(questions[0].detail == "Layout?: Compact\nTheme?: Dark")
        #expect(questions[1].label == "Optional telemetry?")
        #expect(questions[1].lifecycle == .stopped)
        #expect(questions[1].questionAnswer == nil)
        #expect(questions[1].detail == "Dismissed")
    }

    @Test("Resolved approval (approved & declined) projects visible approval activity with outcome")
    func resolvedApprovalProjectsVisibleActivityWithOutcome() {
        let pageJSON = """
        {
          "lines": [
            {
              "seq": 1,
              "type": "input.accepted",
              "inputId": "inp-a1",
              "text": "Run the migration script",
              "at": "2026-12-19T09:50:00.000Z"
            },
            {
              "seq": 2,
              "type": "run.started",
              "runId": "run-a1",
              "at": "2026-12-19T09:50:00.100Z"
            },
            {
              "seq": 3,
              "type": "request.opened",
              "requestId": "req-appr-1",
              "runId": "run-a1",
              "kind": "approval",
              "summary": "Run ./scripts/migrate.sh",
              "context": "Execute database migration in workspace",
              "at": "2026-12-19T09:50:01.000Z"
            },
            {
              "seq": 4,
              "type": "request.resolved",
              "requestId": "req-appr-1",
              "outcome": "accept",
              "at": "2026-12-19T09:50:04.000Z"
            },
            {
              "seq": 5,
              "type": "request.opened",
              "requestId": "req-appr-2",
              "runId": "run-a1",
              "kind": "approval",
              "summary": "Delete temp snapshots",
              "at": "2026-12-19T09:50:04.500Z"
            },
            {
              "seq": 6,
              "type": "request.resolved",
              "requestId": "req-appr-2",
              "outcome": "decline",
              "at": "2026-12-19T09:50:04.800Z"
            },
            {
              "seq": 7,
              "type": "run.finished",
              "runId": "run-a1",
              "outcome": "completed",
              "at": "2026-12-19T09:50:05.000Z"
            }
          ]
        }
        """

        let projected = LiveGoatCoreClientProjections.projectThreadPage(json: pageJSON, activeMarkdownOverride: nil)
        let feed = LiveGoatCoreClientFeedProjection.projectFeedSource(
            json: pageJSON,
            messages: projected.messages,
            isStreamingActive: false
        )

        #expect(ThreadPendingRequests.approvals(in: projected.messages).isEmpty)
        let approvalActivities = feed?.entries.compactMap { entry -> ThreadFeedActivity? in
            guard case .activity(let act) = entry, act.kind == .approvalRequest else { return nil }
            return act
        } ?? []
        #expect(approvalActivities.count == 2)
        let approved = approvalActivities[0]
        #expect(approved.lifecycle == .completed)
        #expect(approved.label == "Run ./scripts/migrate.sh")
        #expect(approved.detail?.contains("Approved") == true)
        #expect(approved.detail?.contains("Execute database migration in workspace") == true)
        #expect(approved.indicatesFailure == false)

        let declined = approvalActivities[1]
        #expect(declined.lifecycle == .declined)
        #expect(declined.label == "Delete temp snapshots")
        #expect(declined.detail?.contains("Declined") == true)
        #expect(declined.indicatesFailure == true)

        // Verify ThreadFeedPresenter keeps resolved approvals visible in the run fold and when expanded.
        let resolved = ThreadFeedSourceResolver.resolve(feed: feed, messages: projected.messages, isStreamingActive: false)
        let collapsedRows = ThreadFeedPresenter.presentedRows(
            for: resolved.source,
            disclosure: ThreadFeedDisclosure(),
            timingKnown: resolved.timingKnown
        )
        #expect(collapsedRows.contains { row in
            if case .runFold(let fold) = row { return fold.runID == "run-a1" }
            return false
        })
        let expandedRows = ThreadFeedPresenter.presentedRows(
            for: resolved.source,
            disclosure: ThreadFeedDisclosure(expandedRunIDs: ["run-a1"]),
            timingKnown: resolved.timingKnown
        )
        let hasWorkEntry = expandedRows.contains { row in
            switch row {
            case .workLog(let model): return model.rows.contains { $0.activity.kind == .approvalRequest }
            case .workToggle(let toggle): return toggle.itemCount == 2
            default: return false
            }
        }
        #expect(hasWorkEntry)
    }

    @Test("Pending approval or question does not emit a premature resolved activity row")
    func pendingRequestsDoNotEmitPrematureResolvedActivity() {
        let pageJSON = """
        {
          "lines": [
            {
              "seq": 1,
              "type": "input.accepted",
              "inputId": "inp-p1",
              "text": "Start",
              "at": "2026-12-19T09:51:00.000Z"
            },
            {
              "seq": 2,
              "type": "request.opened",
              "requestId": "req-open-q",
              "kind": "question",
              "summary": "Pick one",
              "at": "2026-12-19T09:51:01.000Z"
            },
            {
              "seq": 3,
              "type": "request.opened",
              "requestId": "req-open-a",
              "kind": "approval",
              "summary": "Run command",
              "at": "2026-12-19T09:51:02.000Z"
            }
          ]
        }
        """
        let projected = LiveGoatCoreClientProjections.projectThreadPage(json: pageJSON, activeMarkdownOverride: nil)
        let feed = LiveGoatCoreClientFeedProjection.projectFeedSource(
            json: pageJSON,
            messages: projected.messages,
            isStreamingActive: false
        )
        #expect(ThreadPendingRequests.questions(in: projected.messages).count == 1)
        #expect(ThreadPendingRequests.approvals(in: projected.messages).count == 1)
        let activities = feed?.entries.compactMap { entry -> ThreadFeedActivity? in
            guard case .activity(let act) = entry else { return nil }
            return act
        } ?? []
        #expect(activities.isEmpty)
    }
}
