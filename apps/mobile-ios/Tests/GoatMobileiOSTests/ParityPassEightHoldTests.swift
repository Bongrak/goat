import Foundation
import XCTest
@testable import GoatMobileiOSCore

/// Holds a client call or reload until the test lets it go, and tells the test when it has started.
@MainActor
private final class SendGate {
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

    func open() {
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

@MainActor
private final class Counter {
    var value = 0
}

/// The Inbox hold belongs to one send (RN runResponse checks the same submission, useDecisionInbox.ts:295-305): what an
/// earlier send left running never frees, reloads or answers for a later send of the same request.
@MainActor
final class ParityPassEightHoldTests: XCTestCase {
    private let item = InboxDecisionItem(
        id: "ask-1", threadID: "t1", kind: .userInput, title: "Pick", summary: "", requiresBiometricApproval: false,
        machineID: "m", questions: [InboxQuestion(id: "q", question: "Which?", options: [InboxQuestionOption(label: "A")])]
    )

    private func routes(answer: @escaping @MainActor (String, [String: ThreadUserInputAnswer]) async throws -> Void) -> InboxRoutes {
        InboxRoutes(
            openDecisionInbox: nil, openMachines: nil, openAddEnvironment: nil,
            openThread: { _, _ in }, machineFilterID: { nil },
            answerUserInput: answer, answerSecretRequest: nil, respondHandoff: nil
        )
    }

    private func choose(_ model: InboxViewModel) {
        model.questionSelections[InboxViewModel.draftKey(itemID: item.id, questionID: "q")] = ["A"]
    }

    /// Cases 1 and 3: A is accepted, the request leaves the queue and is listed again, B is sent; A's leftover beats
    /// neither free B nor reload for it, and no third send goes out while B is in flight.
    func testAnEarlierSendsBeatsLeaveALaterSendAlone() async {
        let scheduler = ManualInboxUndoScheduler()
        let model = InboxViewModel(scheduler: scheduler)
        let reloadsForA = Counter()
        choose(model)
        _ = await model.submitAnswers(item: item, routes: routes { _, _ in }, onAnswered: { reloadsForA.value += 1 })
        await model.pendingReload?.value
        XCTAssertEqual(reloadsForA.value, 1)
        model.releaseRemoved(keeping: [])
        model.releaseRemoved(keeping: [item.id])

        let gateB = SendGate()
        choose(model)
        let sendB = Task { await model.submitAnswers(item: item, routes: routes { _, _ in await gateB.enter() }) }
        await gateB.waitForArrival()
        for _ in 0..<6 {
            await scheduler.fireAll()
            await model.pendingReload?.value
        }
        XCTAssertTrue(model.inFlightItemIDs.contains(item.id), "B's card stays busy")
        XCTAssertEqual(reloadsForA.value, 1, "A's leftover beats reload nothing for B")
        choose(model)
        let third = await model.submitAnswers(item: item, routes: routes { _, _ in XCTFail("a third send went out") })
        XCTAssertFalse(third)
        gateB.open()
        _ = await sendB.value
    }

    /// Case 2: A's send returns late with a refusal after the request left, came back and B was sent: B stays busy.
    func testALateRefusalOfAnEarlierSendLeavesALaterSendAlone() async {
        let model = InboxViewModel(scheduler: ManualInboxUndoScheduler())
        let gateA = SendGate()
        let gateB = SendGate()
        let reloadsForA = Counter()
        choose(model)
        let sendA = Task {
            await model.submitAnswers(
                item: item,
                routes: routes { _, _ in
                    await gateA.enter()
                    throw GoatCoreError.rpcFailure(message: "That request is no longer pending.")
                },
                onAnswered: { reloadsForA.value += 1 }
            )
        }
        await gateA.waitForArrival()
        model.releaseRemoved(keeping: [])
        model.releaseRemoved(keeping: [item.id])
        choose(model)
        let sendB = Task { await model.submitAnswers(item: item, routes: routes { _, _ in await gateB.enter() }) }
        await gateB.waitForArrival()
        gateA.open()
        _ = await sendA.value
        await model.pendingReload?.value
        XCTAssertTrue(model.inFlightItemIDs.contains(item.id), "A's late refusal does not free B")
        XCTAssertNil(model.itemErrors[item.id], "A's refusal does not show on B's card")
        XCTAssertEqual(reloadsForA.value, 0, "A's late refusal reloads nothing for B")
        gateB.open()
        _ = await sendB.value
    }

    /// Case 2, success: A's send returns late with success after B was sent; A starts no hold or beats of its own.
    func testALateSuccessOfAnEarlierSendLeavesALaterSendAlone() async {
        let scheduler = ManualInboxUndoScheduler()
        let model = InboxViewModel(scheduler: scheduler)
        let gateA = SendGate()
        let gateB = SendGate()
        choose(model)
        let sendA = Task { await model.submitAnswers(item: item, routes: routes { _, _ in await gateA.enter() }) }
        await gateA.waitForArrival()
        model.releaseRemoved(keeping: [])
        model.releaseRemoved(keeping: [item.id])
        choose(model)
        let sendB = Task { await model.submitAnswers(item: item, routes: routes { _, _ in await gateB.enter() }) }
        await gateB.waitForArrival()
        gateA.open()
        _ = await sendA.value
        for _ in 0..<6 {
            await scheduler.fireAll()
            await model.pendingReload?.value
        }
        XCTAssertTrue(model.inFlightItemIDs.contains(item.id), "A's late success schedules nothing that frees B")
        gateB.open()
        _ = await sendB.value
    }
}
