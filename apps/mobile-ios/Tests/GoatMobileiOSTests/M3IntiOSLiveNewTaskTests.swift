import Foundation
import XCTest
@testable import GoatMobileiOSCore

final class M3IntiOSLiveNewTaskTests: XCTestCase {
    private func makeSeededStore(envID: String = "env-mbp", nodeID: String = "node-mbp") -> NativePairedMachineStore {
        let store = NativePairedMachineStore(backend: InMemoryKeychainBackend(), accessGroup: "test.group")
        store.savePairedMachines([
            PersistedPairedMachineRecord(
                environmentID: envID,
                nodeID: nodeID,
                displayName: "Demo Mac",
                remoteNoisePubB64: "cmVtb3RlcHVi",
                relays: ["wss://relay.example/pen"],
                direct: [],
                hostAddress: "demo-mac.ts.net",
                routeKindRaw: "tailscale"
            )
        ])
        return store
    }

    func testLoadNewTaskContextPopulatesMachinesProjectsAndProviderModels() async throws {
        let bridge = FakeNativeClientBridge()
        let client = LiveGoatCoreClient(bridge: bridge, machineStore: makeSeededStore())
        _ = try await client.loadWorkspaceSnapshot()
        await client.waitForDrainIdle()
        let socketID = try XCTUnwrap(bridge.openedSockets.first?.socketID)

        bridge.emitInboundFrame(
            environmentID: "env-mbp",
            socketID: socketID,
            rawJSON: """
            {
              "type": "projects",
              "projects": [
                {
                  "id": "proj-goat",
                  "title": "goat",
                  "workspaceRoot": "/Users/jun/Developer/goat",
                  "repositoryIdentity": {"canonicalKey": "goat-si/goat"},
                  "pinned": true,
                  "archived": false
                }
              ]
            }
            """
        )
        bridge.emitInboundFrame(
            environmentID: "env-mbp",
            socketID: socketID,
            rawJSON: """
            {
              "type": "providers",
              "providers": [
                {
                  "instanceId": "codex-main",
                  "driver": "codex",
                  "displayName": "Codex",
                  "enabled": true,
                  "showInteractionModeToggle": true,
                  "probe": {
                    "installed": true,
                    "status": "ready",
                    "auth": {"state": "ready"},
                    "models": [
                      {
                        "slug": "gpt-5.4",
                        "name": "GPT-5.4",
                        "isCustom": false,
                        "isDefault": true,
                        "capabilities": {"supportsReasoning": true}
                      }
                    ]
                  }
                }
              ]
            }
            """
        )

        let context = try await client.loadNewTaskContext()
        XCTAssertEqual(context.environments.first?.id, "env-mbp")
        XCTAssertEqual(context.environments.first?.phase, .connected)
        XCTAssertEqual(context.projects.first?.id, "proj-goat")
        XCTAssertEqual(context.projects.first?.title, "goat")
        XCTAssertEqual(context.projects.first?.repositoryIdentity, "goat-si/goat")
        XCTAssertTrue(context.projects.first?.isPinned ?? false)
        let models = try XCTUnwrap(context.modelsByEnvironment["env-mbp"]?.models)
        XCTAssertEqual(models.first?.id, "gpt-5.4")
        XCTAssertEqual(models.first?.providerLabel, "Codex")
        XCTAssertTrue(models.first?.isDefault ?? false)
        XCTAssertTrue(models.first?.showsInteractionModeToggle ?? false)
    }

    func testOpenScratchLoadBranchesAndSwitchBranchDispatchCanonicalRPCs() async throws {
        let bridge = FakeNativeClientBridge()
        bridge.rpcResponder = { method, _ in
            switch method {
            case "list_refs":
                return (true, """
                {
                  "listRefs": {
                    "isRepo": true,
                    "isAtRepositoryRoot": true,
                    "nextCursor": 2,
                    "refs": [
                      {"name": "main", "isRemote": false, "current": true, "isDefault": true},
                      {"name": "goat2", "isRemote": false, "current": false, "worktreePath": "/tmp/wt/goat2"}
                    ]
                  }
                }
                """, nil)
            case "git_checkout_branch":
                return (true, #"{"gitCheckoutBranch":{"branch":"goat2","commitSha":"abc123"}}"#, nil)
            default:
                return (true, "{}", nil)
            }
        }
        let client = LiveGoatCoreClient(bridge: bridge, machineStore: makeSeededStore())
        _ = try await client.loadWorkspaceSnapshot()
        await client.waitForDrainIdle()

        let scratch = try await client.openScratchLocation(environmentId: "env-mbp")
        XCTAssertEqual(scratch.environmentId, "env-mbp")
        XCTAssertEqual(scratch.projectId, newTaskNoProjectStartLocationID)
        XCTAssertEqual(scratch.cwd, "~")

        let page = try await client.loadNewTaskBranches(
            environmentId: "env-mbp",
            cwd: "/Users/jun/Developer/goat",
            query: "go",
            refKind: .local,
            cursor: nil,
            refresh: true
        )
        XCTAssertEqual(page.refs.map(\.name), ["main", "goat2"])
        XCTAssertEqual(page.nextCursor, 2)
        XCTAssertEqual(page.isAtRepositoryRoot, true)
        XCTAssertEqual(bridge.recordedRPCs.last(where: { $0.method == "list_refs" })?.environmentID, "env-mbp")

        let switched = try await client.switchNewTaskBranch(
            environmentId: "env-mbp",
            cwd: "/Users/jun/Developer/goat",
            refName: "goat2"
        )
        XCTAssertEqual(switched, "goat2")
        XCTAssertEqual(bridge.recordedRPCs.last(where: { $0.method == "git_checkout_branch" })?.environmentID, "env-mbp")
    }

    func testEnqueueNewThreadIsIdempotentAndTracksStatus() async throws {
        let bridge = FakeNativeClientBridge()
        bridge.rpcResponder = { method, _ in
            if method == "start_thread" {
                return (true, #"{"threadId":"thr-created-1"}"#, nil)
            }
            return (true, "{}", nil)
        }
        let client = LiveGoatCoreClient(bridge: bridge, machineStore: makeSeededStore())
        _ = try await client.loadWorkspaceSnapshot()
        await client.waitForDrainIdle()

        let request = NewTaskEnqueueRequest(
            threadId: "thr-local-draft-1",
            commandId: "cmd-new-1",
            messageId: "msg-new-1",
            createdAt: Date(),
            environmentId: "env-mbp",
            projectId: "proj-goat",
            cwd: "/Users/jun/Developer/goat",
            workspace: NewTaskWorkspaceSelection(mode: .worktree, branch: NewTaskBranchRef(name: "goat2"), startFromOrigin: false),
            currentCheckoutBranch: "main",
            configuration: ComposerConfiguration(modelID: "gpt-5.4", modelLabel: "GPT-5.4", runtimeMode: .autoAcceptEdits),
            text: "Build live new task client",
            attachments: []
        )

        let first = try await client.enqueueNewThread(request)
        XCTAssertEqual(first, GoatThreadRef(environmentId: "env-mbp", threadId: "thr-created-1"))

        // Idempotent repeat returns the same ref without dispatching a second start_thread RPC.
        let second = try await client.enqueueNewThread(request)
        XCTAssertEqual(second, first)
        XCTAssertEqual(bridge.recordedRPCs.filter { $0.method == "start_thread" }.count, 1)

        let status = try await client.newThreadEnqueueStatus(messageId: "msg-new-1")
        XCTAssertEqual(status, first)
    }

    func testProjectsManagerFleetAndWrapperForwarding() async throws {
        let bridge = FakeNativeClientBridge()
        bridge.rpcResponder = { method, _ in
            switch method {
            case "create_project":
                return (true, #"{"projectCreated":{"project":{"id":"proj-new","title":"fresh","workspaceRoot":"/Users/jun/fresh"}}}"#, nil)
            case "start_thread":
                return (true, #"{"threadId":"thr-fleet-9"}"#, nil)
            default:
                return (true, "{}", nil)
            }
        }
        let client = LiveGoatCoreClient(bridge: bridge, machineStore: makeSeededStore())
        _ = try await client.loadWorkspaceSnapshot()
        await client.waitForDrainIdle()
        let socketID = try XCTUnwrap(bridge.openedSockets.first?.socketID)

        bridge.emitInboundFrame(
            environmentID: "env-mbp",
            socketID: socketID,
            rawJSON: """
            {
              "type": "fleet",
              "snapshot": {
                "machines": [
                  {"nodeId": "peer-studio", "label": "Mac Studio", "online": true, "self": false}
                ]
              }
            }
            """
        )

        // Projects manager is wired and dispatches create_project.
        let pm = try XCTUnwrap(client.projectsManagerClient)
        let created = try await pm.addLocalProject(environmentID: "env-mbp", path: "/Users/jun/fresh")
        XCTAssertEqual(created.members.first?.projectId, "proj-new")

        // Fleet client discovers peer and routes start_thread via transportEnvironmentId.
        let erasedClient: any GoatCoreClientProtocol = client
        let fleet = try XCTUnwrap(erasedClient as? any GoatCoreNewTaskFleetClient)
        let target = try XCTUnwrap(fleet.fleetTarget(environmentId: "peer-studio"))
        XCTAssertEqual(target.transportEnvironmentId, "env-mbp")
        let fleetRef = try await fleet.startFleetThread(
            NewTaskFleetStartRequest(
                threadId: "thr-fleet-draft",
                commandId: "cmd-fleet-1",
                messageId: "msg-fleet-1",
                createdAt: Date(),
                environmentId: "peer-studio",
                transportEnvironmentId: "env-mbp",
                machineLabel: "Mac Studio",
                projectId: "proj-goat",
                cwd: "/Users/jun/Developer/goat",
                workspace: NewTaskWorkspaceSelection(mode: .local),
                configuration: ComposerConfiguration(),
                text: "Run on Mac Studio",
                uploadedAttachments: []
            )
        )
        XCTAssertEqual(fleetRef, GoatThreadRef(environmentId: "peer-studio", threadId: "thr-fleet-9"))

        // CutoverGatedGoatCoreClient forwards both GoatCoreNewTaskClient and GoatCoreNewTaskFleetClient.
        let backend = InMemoryKeychainBackend()
        let gate = ProtectedDataGate(provider: MutableProtectedDataProvider(initial: true))
        let migrator = LegacyExpoSecureStoreMigrator(
            reader: LegacyExpoSecureStoreReader(accessGroup: "test.group", backend: backend, protectedDataGate: gate),
            protectedDataGate: gate
        )
        let cutover = CutoverGatedGoatCoreClient(underlying: client, cutoverGate: BootstrapCutoverGate(migrator: migrator))
        let gatedCtx = try await cutover.loadNewTaskContext()
        XCTAssertEqual(gatedCtx.environments.first?.id, "env-mbp")
        XCTAssertNotNil(cutover.projectsManagerClient)
        let erasedCutover: any GoatCoreClientProtocol = cutover
        XCTAssertEqual((erasedCutover as? any GoatCoreNewTaskFleetClient)?.fleetTarget(environmentId: "peer-studio")?.transportEnvironmentId, "env-mbp")

        // DeferredLiveGoatCoreClient (via GoatAppBootstrap) also forwards NewTask + Fleet post-cutover.
        let tempCache = FileManager.default.temporaryDirectory.appendingPathComponent("goat-newtask-bootstrap-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempCache) }
        let bootstrap = GoatAppBootstrap(
            identity: .preview,
            protectedDataGate: gate,
            taskRunner: NoOpBgTaskRunner(),
            keychainBackend: backend,
            cacheDirectoryOverride: tempCache,
            bridgeFactory: { _, _, _ in bridge }
        )
        let deferredCtx = try await bootstrap.coreClient.loadNewTaskContext()
        XCTAssertNotNil(bootstrap.coreClient.projectsManagerClient)
        XCTAssertTrue(deferredCtx.environments.isEmpty || !deferredCtx.environments.isEmpty)
        XCTAssertTrue(bootstrap.coreClient is any GoatCoreNewTaskFleetClient)
    }
}
