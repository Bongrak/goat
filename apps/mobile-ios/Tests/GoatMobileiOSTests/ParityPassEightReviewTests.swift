import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// Counts reloads from a closure the view model holds.
@MainActor
private final class ReloadCounter {
    var count = 0
}

/// A reload that waits until the test lets it go; every caller waits.
@MainActor
private final class HeldReload {
    private var arrived = false
    private var arrival: CheckedContinuation<Void, Never>?
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func enter() async {
        arrived = true
        arrival?.resume()
        arrival = nil
        await withCheckedContinuation { waiting.append($0) }
    }

    func waitForArrival() async {
        if arrived { return }
        await withCheckedContinuation { arrival = $0 }
    }

    func finishAll() {
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

/// Pass 8 review round 1 findings.
@MainActor
final class ParityPassEightReviewTests: XCTestCase {
    private func ask(machineID: String = "m") -> InboxDecisionItem {
        InboxDecisionItem(
            id: "ask-1", threadID: "t1", kind: .userInput, title: "Pick", summary: "", requiresBiometricApproval: false,
            machineID: machineID,
            questions: [InboxQuestion(id: "q", question: "Which?", options: [InboxQuestionOption(label: "A")])]
        )
    }

    private func routes(answer: @escaping @MainActor (String, [String: ThreadUserInputAnswer]) async throws -> Void) -> InboxRoutes {
        InboxRoutes(
            openDecisionInbox: nil, openMachines: nil, openAddEnvironment: nil,
            openThread: { _, _ in }, machineFilterID: { nil },
            answerUserInput: answer, answerSecretRequest: nil, respondHandoff: nil
        )
    }

    /// Finding 1: an accepted answer stays "Waiting for thread update…" until the request leaves the queue, even if
    /// the reload still lists it or fails (RN useDecisionInbox.ts:229-235,284-321), so it cannot be sent twice.
    func testAnAcceptedAnswerStaysBusyUntilTheRequestLeaves() async {
        let model = InboxViewModel(scheduler: ManualInboxUndoScheduler())
        let item = ask()
        let key = InboxViewModel.draftKey(itemID: item.id, questionID: "q")
        model.questionSelections[key] = ["A"]
        var sent = 0
        let answer = routes { _, _ in sent += 1 }
        let first = await model.submitAnswers(item: item, routes: answer)
        XCTAssertTrue(first)
        XCTAssertTrue(model.inFlightItemIDs.contains(item.id), "still waiting while the queue lists the request")
        model.questionSelections[key] = ["A"]
        let again = await model.submitAnswers(item: item, routes: answer)
        XCTAssertFalse(again, "an accepted answer is not sent again")
        XCTAssertEqual(sent, 1)
        model.releaseRemoved(keeping: [item.id, "other"])
        XCTAssertTrue(model.inFlightItemIDs.contains(item.id), "a reload that still lists it keeps it busy")
        model.releaseRemoved(keeping: ["other"])
        XCTAssertFalse(model.inFlightItemIDs.contains(item.id), "the request left the queue")
    }

    /// Finding 2: a member bot with no session thread opens GoatBot on its own machine, not the active one.
    func testAMemberOpensOnItsOwnMachine() async {
        let member = BotRosterItem(id: "bot-review", name: "Review", roleSummary: "", machineID: "env-b",
                                   activityState: .idle, needsYou: false, unreadCount: 0, activeThreadID: nil)
        XCTAssertEqual(BotsOpenRouting.goatBotRoute(kind: .member, bot: member),
                       .goatBot(botId: "bot-review", rosterEnvironmentId: "env-b"))
        let withSession = BotRosterItem(id: "bot-review", name: "Review", roleSummary: "", machineID: "env-b",
                                        activityState: .idle, needsYou: false, unreadCount: 0, activeThreadID: "thr-1")
        // Round 2: RN finds a member with a session through that session's machine; the native screen has no session
        // lookup, so the roster machine travels with every member tap.
        XCTAssertEqual(BotsOpenRouting.goatBotRoute(kind: .member, bot: withSession),
                       .goatBot(botId: "bot-review", rosterEnvironmentId: "env-b"))

        // End to end: the row's route opens the bot on B although the service lists A's same-id bot first.
        let twins = ["env-a", "env-b"].map { (machine: String) in
            GoatBotFullBot(id: "bot-review", name: "Review", machineName: "studio", machineID: machine, isConnected: true,
                           chats: [GoatBotChat(id: "chat-\(machine)", title: "Review")])
        }
        let model = GoatBotFullViewModel(service: ScriptedGoatBotService(bots: twins), clock: GoatBotFullFixtures.clock,
                                         now: { GoatBotFullFixtures.referenceDate })
        GoatBotRouteScreen.request(BotsOpenRouting.goatBotRoute(kind: .member, bot: withSession), on: model)
        await model.start()
        await GoatBotFullTestHarness.settle(model)
        XCTAssertEqual(model.bot?.machineID, "env-b")
    }

    /// Round 2: a held request that a stale or failed reload still lists is reloaded again, a bounded number of times,
    /// then freed, so it never waits forever (the native client has no workspace event stream to drop it).
    func testAHeldRequestIsReloadedUntilItLeavesOrTheRetriesRunOut() async {
        let scheduler = ManualInboxUndoScheduler()
        let model = InboxViewModel(scheduler: scheduler)
        let item = ask()
        let key = InboxViewModel.draftKey(itemID: item.id, questionID: "q")
        model.questionSelections[key] = ["A"]
        var reloads = 0
        let settledOnReload = 3
        let reload: @MainActor () async -> Void = {
            reloads += 1
            if reloads >= settledOnReload { model.releaseRemoved(keeping: []) }
        }
        _ = await model.submitAnswers(item: item, routes: routes { _, _ in }, onAnswered: reload)
        await model.pendingReload?.value
        XCTAssertEqual(reloads, 1)
        XCTAssertTrue(model.inFlightItemIDs.contains(item.id))
        await scheduler.fireAll()
        await model.pendingReload?.value
        XCTAssertEqual(reloads, 2, "a stale reload is followed by another")
        await scheduler.fireAll()
        await model.pendingReload?.value
        XCTAssertEqual(reloads, 3)
        XCTAssertFalse(model.inFlightItemIDs.contains(item.id), "the request left the queue")
        await scheduler.fireAll()
        await model.pendingReload?.value
        XCTAssertEqual(reloads, 3, "nothing reloads once it has left")

        let stuck = InboxViewModel(scheduler: scheduler)
        stuck.questionSelections[key] = ["A"]
        var stuckReloads = 0
        _ = await stuck.submitAnswers(item: item, routes: routes { _, _ in }, onAnswered: { stuckReloads += 1 })
        for _ in 0..<10 {
            await stuck.pendingReload?.value
            await scheduler.fireAll()
        }
        await stuck.pendingReload?.value
        XCTAssertFalse(stuck.inFlightItemIDs.contains(item.id), "the hold ends after the last reload")
        XCTAssertEqual(stuckReloads, 4, "the first reload and three more, then it stops")
    }

    /// Fix-check: a reload that never returns cannot stall the hold; the beats count on their own and end it.
    func testAHangingReloadDoesNotHoldTheRequestForever() async {
        let scheduler = ManualInboxUndoScheduler()
        let model = InboxViewModel(scheduler: scheduler)
        let item = ask()
        model.questionSelections[InboxViewModel.draftKey(itemID: item.id, questionID: "q")] = ["A"]
        let hanging = HeldReload()
        let submit = Task { await model.submitAnswers(item: item, routes: routes { _, _ in }, onAnswered: { await hanging.enter() }) }
        await hanging.waitForArrival()
        for _ in 0..<10 { await scheduler.fireAll() }
        XCTAssertFalse(model.inFlightItemIDs.contains(item.id), "the hold ends although the reload never returned")
        hanging.finishAll()
        _ = await submit.value
    }

    /// Fix-check: a send the host refuses (for example, a request already settled elsewhere) reloads the queue, so a
    /// stale card can leave (RN frees a request closed elsewhere and the projection drops it).
    func testARefusedSendReloadsTheQueue() async {
        let model = InboxViewModel(scheduler: ManualInboxUndoScheduler())
        let item = ask()
        model.questionSelections[InboxViewModel.draftKey(itemID: item.id, questionID: "q")] = ["A"]
        let reloads = ReloadCounter()
        let sent = await model.submitAnswers(
            item: item,
            routes: routes { _, _ in throw GoatCoreError.rpcFailure(message: "That request is no longer pending.") },
            onAnswered: { reloads.count += 1 }
        )
        XCTAssertFalse(sent)
        XCTAssertFalse(model.inFlightItemIDs.contains(item.id))
        await model.pendingReload?.value
        XCTAssertEqual(reloads.count, 1)
    }

    /// Finding 3: a request opens its thread on its own machine, even when that machine is not in the machine list and
    /// another machine has a thread with the same id (RN opens item.ref).
    func testARequestOpensItsThreadOnItsOwnMachine() async {
        let machine = MachineSummary(id: "env-a", name: "Studio", transportLabel: "LAN", status: .online, activeThreadCount: 1)
        let thread = ThreadSummary(id: "thr-shared", title: "A", projectName: "", machineName: "Studio", previewText: "",
                                   updatedRelativeLabel: "", runState: .idle, unreadCount: 0, isPinned: false, machineID: "env-a")
        let snapshot = WorkspaceSnapshot(accountInitials: "J", activeMachine: machine, machines: [machine], bots: [],
                                         threads: [thread], inboxItems: [], librarySections: [])
        let workspace = WorkspaceViewModel(client: PreviewGoatCoreClient(snapshot: snapshot), identity: .preview)
        GoatAppDestinations.register(into: workspace.navigator.registry, workspace: workspace)
        await workspace.refresh()
        let model = InboxViewModel()
        let request = InboxDecisionItem(id: "dec-b", threadID: "thr-shared", kind: .approval, title: "On B", summary: "",
                                        requiresBiometricApproval: false, machineID: "env-b")
        guard case .resolved(let threadID, let machineID) = model.resolveThreadOpen(for: request, in: workspace.snapshot) else {
            return XCTFail("no open target")
        }
        InboxRoutes.workspaceDefault(workspace).openThread(threadID, machineID)
        XCTAssertEqual(workspace.navigator.path, [.thread(.existing(GoatThreadRef(environmentId: "env-b", threadId: "thr-shared")))])
    }
}
