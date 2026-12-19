import XCTest
@testable import GoatMobileiOSCore

/// Pass 8: Preview threads have the shape the live client can produce (`FfiThreadSummary` plus the project and
/// machine records it joins), so a screen that relies on text the host never sends shows the gap in tests.
final class PreviewThreadShapeTests: XCTestCase {
    private var threads: [ThreadSummary] {
        PreviewGoatCoreFixtures.sampleThreads + PreviewGoatCoreFixtures.samplePage2Threads
    }

    func testPreviewThreadsCarryOnlyHostFieldsAndJoins() {
        let machines = PreviewGoatCoreFixtures.sampleSnapshot.machines
        let projects = PreviewGoatCoreFixtures.sampleProjects
        for thread in threads {
            XCTAssertFalse(thread.projectID.isEmpty, thread.id)
            XCTAssertNotNil(thread.updatedAt, thread.id)
            XCTAssertEqual(thread.previewText, "", "\(thread.id): FfiThreadSummary has no preview text")
            let machine = machines.first { $0.id == thread.machineID }
            XCTAssertEqual(thread.machineName, machine?.name ?? thread.machineID, "\(thread.id): machine name is joined")
            let project = projects.first { $0.environmentID == thread.machineID && $0.projectID == thread.projectID }
            XCTAssertEqual(thread.projectTitle, project?.title, thread.id)
            XCTAssertEqual(thread.projectWorkspaceRoot, project?.workspaceRoot, thread.id)
            XCTAssertEqual(thread.projectName, project?.title ?? thread.projectID,
                           "\(thread.id): without a project record the client has only the id")
        }
    }

    func testPreviewCoversTheGapsALiveHostShows() {
        XCTAssertTrue(threads.contains { $0.projectLabel == nil }, "a thread whose project record is missing")
        XCTAssertTrue(threads.contains { ThreadProjectLabel.isUUID($0.projectID) }, "host project ids are UUIDs")
        let statuses = Set(threads.map(\.status))
        XCTAssertTrue(statuses.isSuperset(of: [.approval, .input, .working, .failed, .ready]))
        XCTAssertTrue(threads.contains { !$0.pullRequests.isEmpty }, "a thread with a linked pull request")
    }
}
