import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import GoatMobileiOSCore

#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit)
import AppKit
#endif

@MainActor
final class Wave10GSettingsSuiteTests: XCTestCase {
    // MARK: - Route Taxonomy & Deterministic Search Parity

    func testAllRouteDestinationsCoverAllThreeCategoriesAndHubVisibility() {
        let allRoutes = SettingsSuiteRoute.allCases
        XCTAssertEqual(allRoutes.count, 17)

        let byCategory = Dictionary(grouping: allRoutes, by: \.section)
        XCTAssertEqual(byCategory[.accountAndGeneral]?.count, 7)
        XCTAssertEqual(byCategory[.agentsAndIntegrations]?.count, 6)
        XCTAssertEqual(byCategory[.machinesAndSystem]?.count, 4)

        let hubSections = SettingsSuiteSearchEngine.filterSections(query: "")
        XCTAssertEqual(hubSections.map(\.section), SettingsSuiteSectionKind.allCases)
        let hubRoutes = hubSections.flatMap(\.routes)
        XCTAssertEqual(hubRoutes.count, 16)
        XCTAssertFalse(hubRoutes.contains(.accountDelete), "Delete Account stays nested under Account unless searched")
    }

    func testDeterministicSearchMatchesTitlesKeywordsDiacriticsAndEmptyState() {
        // Keyword matching across RN SETTINGS_SEARCH_TERMS parity
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "cron").flatMap(\.routes).contains(.scheduledTasks)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "slack").flatMap(\.routes).contains(.channels)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "gmail").flatMap(\.routes).contains(.connectors)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "한국어").flatMap(\.routes).contains(.language)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "Español").flatMap(\.routes).contains(.language)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "grok").flatMap(\.routes).contains(.providerAccounts)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "pi").flatMap(\.routes).contains(.providerAccounts)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "ember").flatMap(\.routes).contains(.appearance)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "delete account").flatMap(\.routes).contains(.accountDelete)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "tailscale").flatMap(\.routes).contains(.environments)
        )
        XCTAssertTrue(
            SettingsSuiteSearchEngine.filterSections(query: "cache").flatMap(\.routes).contains(.clientStorage)
        )

        // Multi-token AND match and deterministic ordering
        let firstPass = SettingsSuiteSearchEngine.filterSections(query: "draft send")
        let secondPass = SettingsSuiteSearchEngine.filterSections(query: "draft send")
        XCTAssertEqual(firstPass, secondPass)
        XCTAssertEqual(firstPass.flatMap(\.routes), [.connectors])

        // Non-matching query drops all sections cleanly
        XCTAssertTrue(SettingsSuiteSearchEngine.filterSections(query: "zzznonexistentquery999").isEmpty)
    }

    // MARK: - 9 Locales & 6 Built-in WCAG AA Palettes

    func testAllNineShippingLocalesAndSystemDefaultPersistCleanly() async {
        XCTAssertEqual(
            SettingsLocaleOption.shippingLocales.map(\.rawValue),
            ["de", "en", "es", "fr", "ja", "ko", "pt-BR", "ru", "zh"]
        )
        XCTAssertEqual(SettingsLocaleOption.allCases.count, 10)

        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()

        for locale in SettingsLocaleOption.allCases {
            await vm.setLocale(locale)
            XCTAssertEqual(vm.snapshot?.locale, locale)
            XCTAssertEqual(vm.snapshot?.hubValueSummary(for: .language), locale.nativeDisplayName)
        }
    }

    func testAllSixPalettesMeetWCAGAAAndPersistAcrossAppearanceModes() async {
        XCTAssertEqual(SettingsThemePaletteID.allCases.count, 6)
        let lightInk = GoatColorPalette.light.foreground
        let darkInk = GoatColorPalette.dark.foreground

        for paletteID in SettingsThemePaletteID.allCases {
            let spec = paletteID.spec
            XCTAssertGreaterThanOrEqual(
                lightInk.contrastRatio(against: spec.lightCanvas),
                4.5,
                "Light canvas contrast failed for \(paletteID.displayName)"
            )
            XCTAssertGreaterThanOrEqual(
                spec.lightAccent.contrastRatio(against: spec.lightCanvas),
                4.5,
                "Light accent contrast failed for \(paletteID.displayName)"
            )
            XCTAssertGreaterThanOrEqual(
                darkInk.contrastRatio(against: spec.darkCanvas),
                4.5,
                "Dark canvas contrast failed for \(paletteID.displayName)"
            )
            XCTAssertGreaterThanOrEqual(
                spec.darkAccent.contrastRatio(against: spec.darkCanvas),
                4.5,
                "Dark accent contrast failed for \(paletteID.displayName)"
            )
        }

        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()
        for mode in AppearancePreference.allCases {
            for paletteID in SettingsThemePaletteID.allCases {
                await vm.updateAppearance(mode: mode, palette: paletteID)
                XCTAssertEqual(vm.snapshot?.appearanceMode, mode)
                XCTAssertEqual(vm.snapshot?.selectedPalette, paletteID)
            }
        }
    }

    // MARK: - Strict Destructive Confirmations & Reverse States

    func testAccountDeletionRequiresAcknowledgmentMatchingEmailAndExactPhrase() async {
        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()
        guard let initialProfile = vm.snapshot?.account else {
            return XCTFail("Expected initial snapshot")
        }

        // Exact host phrase must be "DELETE ACCOUNT"
        XCTAssertEqual(AccountDeletionFormState.requiredPhrase, "DELETE ACCOUNT")

        // Default form cannot submit
        XCTAssertFalse(vm.deletionForm.canSubmit(profile: initialProfile))
        let blocked = await vm.submitAccountDeletion()
        XCTAssertFalse(blocked)
        XCTAssertTrue(vm.snapshot?.account.isSignedIn == true)
        XCTAssertNotNil(vm.actionErrorMessage)

        // Legacy wrong phrase ("DELETE MY ACCOUNT") blocks submission
        vm.deletionForm.acknowledged = true
        vm.deletionForm.typedEmail = "jun@goat.dev"
        vm.deletionForm.typedPhrase = "DELETE MY ACCOUNT"
        XCTAssertFalse(vm.deletionForm.canSubmit(profile: initialProfile))

        // Wrong email blocks submission
        vm.deletionForm.typedEmail = "wrong@goat.dev"
        vm.deletionForm.typedPhrase = AccountDeletionFormState.requiredPhrase
        XCTAssertFalse(vm.deletionForm.canSubmit(profile: initialProfile))

        // Lowercase phrase blocks submission (must be exact)
        vm.deletionForm.typedEmail = "JUN@GOAT.DEV"
        vm.deletionForm.typedPhrase = "delete account"
        XCTAssertFalse(vm.deletionForm.canSubmit(profile: initialProfile))

        // Exact phrase + case-insensitive trimmed email + acknowledgment succeeds
        vm.deletionForm.typedEmail = "  JUN@GOAT.DEV "
        vm.deletionForm.typedPhrase = AccountDeletionFormState.requiredPhrase
        XCTAssertTrue(vm.deletionForm.canSubmit(profile: initialProfile))

        let succeeded = await vm.submitAccountDeletion()
        XCTAssertTrue(succeeded)
        XCTAssertEqual(vm.snapshot?.account.isSignedIn, false)
        XCTAssertEqual(vm.snapshot?.account.meshBound, false)
        XCTAssertEqual(vm.snapshot?.account.deletionSteps.count, 5)
        XCTAssertEqual(vm.deletionForm.typedPhrase, "")
    }

    func testAccountDeletionFailsClosedWhenServerReturnsStillSignedInOrPending() async {
        let pendingService = StubPartialDeletionService(mode: .deletionPending)
        let pendingVM = SettingsSuiteViewModel(service: pendingService)
        await pendingVM.load()
        pendingVM.deletionForm.acknowledged = true
        pendingVM.deletionForm.typedEmail = "jun@goat.dev"
        pendingVM.deletionForm.typedPhrase = AccountDeletionFormState.requiredPhrase

        let pendingResult = await pendingVM.submitAccountDeletion()
        XCTAssertFalse(pendingResult)
        XCTAssertEqual(pendingVM.snapshot?.account.deletionPending, true)
        XCTAssertNotNil(pendingVM.actionErrorMessage)
        XCTAssertNil(pendingVM.statusBannerMessage)

        let stillSignedInService = StubPartialDeletionService(mode: .stillSignedIn)
        let signedInVM = SettingsSuiteViewModel(service: stillSignedInService)
        await signedInVM.load()
        signedInVM.deletionForm.acknowledged = true
        signedInVM.deletionForm.typedEmail = "jun@goat.dev"
        signedInVM.deletionForm.typedPhrase = AccountDeletionFormState.requiredPhrase

        let signedInResult = await signedInVM.submitAccountDeletion()
        XCTAssertFalse(signedInResult)
        XCTAssertEqual(signedInVM.snapshot?.account.isSignedIn, true)
        XCTAssertNotNil(signedInVM.actionErrorMessage)
        XCTAssertNil(signedInVM.statusBannerMessage)
    }

    func testMeshDeviceRevokeConfirmationAndReverseRestoreFlow() async {
        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()

        let targetID = "dev-ipad-pro"
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == targetID })?.isRevoked, false)

        // Request confirmation does not mutate until confirmed
        let confirmation = PendingSettingsSuiteConfirmation.revokeMeshDevice(
            deviceID: targetID,
            deviceName: "Jun's iPad Pro"
        )
        vm.requestConfirmation(confirmation)
        XCTAssertEqual(vm.pendingConfirmation, confirmation)
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == targetID })?.isRevoked, false)

        // Cancel leaves state intact AND executing cancelled confirmation is rejected fail-closed
        vm.cancelConfirmation()
        XCTAssertNil(vm.pendingConfirmation)
        await vm.executeConfirmedAction(confirmation)
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == targetID })?.isRevoked, false)

        // Confirm revokes device
        vm.requestConfirmation(confirmation)
        await vm.executeConfirmedAction(confirmation)
        XCTAssertNil(vm.pendingConfirmation)
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == targetID })?.isRevoked, true)

        // Reverse state: restore device trust
        await vm.restoreMeshDevice(deviceID: targetID)
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == targetID })?.isRevoked, false)
    }

    func testClearClientStoragePreservesSavedCredentials() async {
        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()
        let initialCredentials = vm.snapshot?.preservedCredentialsCount ?? 0
        XCTAssertGreaterThan(vm.snapshot?.totalVolatileCacheBytes ?? 0, 0)

        let clearEnv = PendingSettingsSuiteConfirmation.clearEnvironmentCache(
            environmentID: "env-mbp-hub",
            label: "MacBook Pro (Hub)"
        )
        vm.requestConfirmation(clearEnv)
        await vm.executeConfirmedAction(clearEnv)
        XCTAssertEqual(vm.snapshot?.environmentCaches.first(where: { $0.id == "env-mbp-hub" })?.totalBytes, 0)
        XCTAssertGreaterThan(vm.snapshot?.totalVolatileCacheBytes ?? 0, 0)

        vm.requestConfirmation(.clearAllClientCaches)
        await vm.executeConfirmedAction(.clearAllClientCaches)
        XCTAssertEqual(vm.snapshot?.totalVolatileCacheBytes, 0)
        XCTAssertEqual(vm.snapshot?.preservedCredentialsCount, initialCredentials)
    }

    func testSignOutAndSignBackInAndSessionRevoke() async {
        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()

        let initialSessions = vm.snapshot?.account.activeSessions.count ?? 0
        let revokeSession = PendingSettingsSuiteConfirmation.revokeWebSession(
            sessionID: "sess-web-3",
            deviceLabel: "Safari on iPad"
        )
        vm.requestConfirmation(revokeSession)
        await vm.executeConfirmedAction(revokeSession)
        XCTAssertEqual(vm.snapshot?.account.activeSessions.count, initialSessions - 1)

        let signOut = PendingSettingsSuiteConfirmation.signOut(email: "jun@goat.dev")
        vm.requestConfirmation(signOut)
        await vm.executeConfirmedAction(signOut)
        XCTAssertEqual(vm.snapshot?.account.isSignedIn, false)

        await vm.signBackInAccount()
        XCTAssertEqual(vm.snapshot?.account.isSignedIn, true)
    }

    // MARK: - Fail-Closed Safety & Preserving Settings State on Errors

    func testDefaultViewModelInitializerFailsClosedWithoutPreviewFallback() async {
        let vm = SettingsSuiteViewModel()
        await vm.load()
        guard case .failed(let message) = vm.loadState else {
            return XCTFail("Default initializer must fail closed via UnconfiguredSettingsSuiteService")
        }
        XCTAssertTrue(message.contains("loadSnapshot"))
    }

    func testStaleAndCancelledMutationsAreDroppedAndOverlappingBusyStaysTrue() async {
        let service = DelayedLocaleService()
        let vm = SettingsSuiteViewModel(service: service)
        await vm.load()

        let firstTask = Task { @MainActor in
            await vm.setLocale(.de)
        }
        await service.waitUntilLocaleRequested(.de)
        XCTAssertTrue(vm.isMutating)

        let secondTask = Task { @MainActor in
            await vm.setLocale(.ko)
        }
        await service.waitUntilLocaleRequested(.ko)
        XCTAssertTrue(vm.isMutating)

        // Complete the newer write (.ko) first; busy must stay true while .de is still in-flight
        await service.completeLocale(.ko)
        await secondTask.value
        XCTAssertEqual(vm.snapshot?.locale, .ko)
        XCTAssertTrue(vm.isMutating, "isMutating must stay true until all overlapping mutations finish")

        // Now complete the older stale write (.de); it must NOT overwrite .ko
        await service.completeLocale(.de)
        await firstTask.value
        XCTAssertEqual(vm.snapshot?.locale, .ko, "Stale write must not overwrite newer committed locale")
        XCTAssertFalse(vm.isMutating)

        // Cancelled task must not apply its result
        let cancelledTask = Task { @MainActor in
            await vm.setLocale(.ja)
        }
        await service.waitUntilLocaleRequested(.ja)
        cancelledTask.cancel()
        await service.completeLocale(.ja)
        await cancelledTask.value
        XCTAssertEqual(vm.snapshot?.locale, .ko, "Cancelled mutation must not overwrite snapshot")
    }

    func testPreCancelledAccountDeletionNeverCallsServiceAndCancelledInitialLoadResetsToIdle() async {
        // 1. Pre-cancelled submitAccountDeletion must never invoke deleteAccount on the service
        let spy = DeletionInvocationSpyService()
        let vm = SettingsSuiteViewModel(service: spy)
        await vm.load()
        vm.deletionForm.acknowledged = true
        vm.deletionForm.typedEmail = "jun@goat.dev"
        vm.deletionForm.typedPhrase = AccountDeletionFormState.requiredPhrase

        let cancelledTask = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return await vm.submitAccountDeletion()
        }
        let result = await cancelledTask.value
        XCTAssertFalse(result)
        let invocations = await spy.deleteInvocationCount
        XCTAssertEqual(invocations, 0, "Pre-cancelled account deletion must never hit the backend")
        XCTAssertEqual(vm.snapshot?.account.isSignedIn, true)

        // 2. Cancelled initial load must return to .idle (never stranded in .loading)
        let slowLoadService = CancellableLoadService()
        let loadingVM = SettingsSuiteViewModel(service: slowLoadService)
        let loadTask = Task { @MainActor in
            await loadingVM.load()
        }
        await slowLoadService.waitUntilLoadStarted()
        XCTAssertEqual(loadingVM.loadState, .loading)
        loadTask.cancel()
        await slowLoadService.resumeLoad()
        await loadTask.value
        XCTAssertEqual(loadingVM.loadState, .idle, "Cancelled initial load must reset to .idle so UI can retry")
    }

    func testSameTurnDialogDismissalPreservesAuthorizedConfirmationAndBlocksEmptyHashDraftApproval() async throws {
        // 1. Simulate SwiftUI .confirmationDialog tapping Confirm followed synchronously by isPresented=false dismissal
        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()
        let confirmation = PendingSettingsSuiteConfirmation.revokeMeshDevice(
            deviceID: "dev-ipad-pro",
            deviceName: "Jun's iPad Pro"
        )
        vm.requestConfirmation(confirmation)
        let authorized = try XCTUnwrap(vm.authorizeConfirmation(confirmation))
        // SwiftUI dismissal binding runs synchronously on the same turn:
        vm.cancelConfirmation()
        // Queued async task executes on the next hop and MUST still succeed:
        await vm.runAuthorizedConfirmation(authorized)
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == "dev-ipad-pro" })?.isRevoked, true)

        // 1b. Nonce replay on the same VM (even after restoring the device) MUST be blocked
        await vm.restoreMeshDevice(deviceID: "dev-ipad-pro")
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == "dev-ipad-pro" })?.isRevoked, false)
        await vm.runAuthorizedConfirmation(authorized)
        XCTAssertEqual(vm.snapshot?.meshDevices.first(where: { $0.id == "dev-ipad-pro" })?.isRevoked, false)

        // 1c. Token minted on vm MUST be rejected by another VM instance
        let otherVM = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await otherVM.load()
        vm.requestConfirmation(confirmation)
        let freshToken = try XCTUnwrap(vm.authorizeConfirmation(confirmation))
        await otherVM.runAuthorizedConfirmation(freshToken)
        XCTAssertEqual(otherVM.snapshot?.meshDevices.first(where: { $0.id == "dev-ipad-pro" })?.isRevoked, false)

        // 2. Approving without a loaded preview MUST fail closed without hitting service
        let unloadedVM = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await unloadedVM.resolveToolApproval(
            approvalID: "appr-draft-1",
            approvalHash: "sha256:9c4d2e7a8b1f0e3d",
            approved: true
        )
        XCTAssertEqual(unloadedVM.loadState, .idle)
        XCTAssertNotNil(unloadedVM.actionErrorMessage)

        // 3. Structured sample draft has From/To/Cc/Bcc/Subject/Body/Attachments
        let sampleDraft = try XCTUnwrap(SettingsSuiteSnapshot.sample().pendingToolApprovals.first)
        XCTAssertEqual(sampleDraft.draftFrom, "jun@goat.dev")
        XCTAssertFalse(sampleDraft.draftCc.isEmpty)
        XCTAssertFalse(sampleDraft.draftBcc.isEmpty)
        XCTAssertFalse(sampleDraft.draftAttachments.isEmpty)
        XCTAssertTrue(sampleDraft.canApprove)

        // 4. Empty-hash or preview-less Draft-to-Send approval is strictly rejected on Approve
        var malformedSnapshot = SettingsSuiteSnapshot.sample()
        malformedSnapshot.pendingToolApprovals = [
            SettingsPendingToolApproval(
                id: "appr-malformed",
                approvalHash: "",
                connectorName: "Gmail",
                actionTitle: "Opaque draft",
                summary: "Missing hash and preview",
                requestedByLabel: "GOAT Bot",
                isDraftToSend: true,
                draftRecipients: [],
                draftSubject: nil,
                draftBodyPreview: nil
            ),
        ]
        let malformedVM = SettingsSuiteViewModel(service: PreviewSettingsSuiteService(initial: malformedSnapshot))
        await malformedVM.load()
        let item = try XCTUnwrap(malformedVM.snapshot?.pendingToolApprovals.first)
        XCTAssertFalse(item.canApprove)

        await malformedVM.resolveToolApproval(approvalID: item.id, approvalHash: "", approved: true)
        XCTAssertEqual(malformedVM.snapshot?.pendingToolApprovals.count, 1)
        XCTAssertNotNil(malformedVM.actionErrorMessage)

        // User can still Deny a malformed request to clear it safely
        await malformedVM.resolveToolApproval(approvalID: item.id, approvalHash: "", approved: false)
        XCTAssertTrue(malformedVM.snapshot?.pendingToolApprovals.isEmpty == true)
    }

    func testMutationFailurePreservesCurrentSnapshotAndShowsErrorBanner() async {
        let service = PreviewSettingsSuiteService()
        let vm = SettingsSuiteViewModel(service: service)
        await vm.load()
        let before = vm.snapshot

        await service.setInjectedMutationError(.offline(message: "Paired host unreachable over Pen relay."))
        await vm.setLocale(.ko)

        XCTAssertEqual(vm.snapshot, before, "Mutation failure must preserve existing settings state")
        XCTAssertEqual(vm.actionErrorMessage, "Paired host unreachable over Pen relay.")

        await service.setInjectedMutationError(nil)
        await vm.setLocale(.ko)
        XCTAssertEqual(vm.snapshot?.locale, .ko)
        XCTAssertNil(vm.actionErrorMessage)
    }

    // MARK: - Agents, Integrations, Navigation & System Domain Coverage

    func testProvidersChannelsConnectorsScheduledTasksAndMemoryV2Menus() async throws {
        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()

        // All 7 providers present
        XCTAssertEqual(
            vm.snapshot?.providerAccounts.map(\.id),
            [.codex, .claude, .cursor, .grok, .antigravity, .openCode, .pi]
        )
        await vm.signInProvider(.grok)
        XCTAssertEqual(vm.snapshot?.providerAccounts.first(where: { $0.id == .grok })?.authState, .signedIn)

        // Backup model reorder
        let secondBackupID = vm.snapshot?.backupModels[1].id ?? ""
        await vm.moveBackupModel(id: secondBackupID, direction: -1)
        XCTAssertEqual(vm.snapshot?.backupModels.first?.id, secondBackupID)

        // Channels (Slack, Discord, Telegram)
        XCTAssertEqual(vm.snapshot?.channels.map(\.id), [.slack, .discord, .telegram])
        await vm.connectChannel(.telegram)
        XCTAssertEqual(vm.snapshot?.channels.first(where: { $0.id == .telegram })?.isConnected, true)
        let disconnectTelegram = PendingSettingsSuiteConfirmation.disconnectChannel(
            platform: .telegram,
            workspaceLabel: "@goat_ops_bot"
        )
        vm.requestConfirmation(disconnectTelegram)
        await vm.executeConfirmedAction(disconnectTelegram)
        XCTAssertEqual(vm.snapshot?.channels.first(where: { $0.id == .telegram })?.isConnected, false)

        // Connectors & Draft-to-Send approval (requires matching approvalHash + structured draft preview)
        await vm.setConnectorAccess(connectorID: "conn-figma", level: .askEveryTime)
        XCTAssertEqual(vm.snapshot?.connectors.first(where: { $0.id == "conn-figma" })?.accessLevel, .askEveryTime)
        let draftApproval = try XCTUnwrap(vm.snapshot?.pendingToolApprovals.first)
        XCTAssertFalse(draftApproval.draftRecipients.isEmpty)
        XCTAssertNotNil(draftApproval.draftSubject)
        XCTAssertNotNil(draftApproval.draftBodyPreview)

        // Mismatched hash fails closed and keeps approval pending
        await vm.resolveToolApproval(approvalID: draftApproval.id, approvalHash: "sha256:tampered", approved: true)
        XCTAssertEqual(vm.snapshot?.pendingToolApprovals.count, 1)
        XCTAssertNotNil(vm.actionErrorMessage)

        // Matching hash resolves approval cleanly
        await vm.resolveToolApproval(
            approvalID: draftApproval.id,
            approvalHash: draftApproval.approvalHash,
            approved: true
        )
        XCTAssertTrue(vm.snapshot?.pendingToolApprovals.isEmpty == true)

        // Scheduled tasks enable/pause/run
        await vm.setScheduledTaskPaused(taskID: "task-disk", paused: false)
        XCTAssertEqual(vm.snapshot?.scheduledTasks.first(where: { $0.id == "task-disk" })?.isPaused, false)
        await vm.runScheduledTaskNow(taskID: "task-webhook")
        XCTAssertEqual(vm.snapshot?.scheduledTasks.first(where: { $0.id == "task-webhook" })?.isEnabled, true)

        // Memory V2 pure menu configuration
        await vm.updateMemoryV2(
            retention: .ninetyDays,
            captureScope: .botOnly,
            model: .gptAstra,
            conflictStrategy: .preferNewest
        )
        XCTAssertEqual(vm.snapshot?.memoryRetention, .ninetyDays)
        XCTAssertEqual(vm.snapshot?.memoryCaptureScope, .botOnly)
        XCTAssertEqual(vm.snapshot?.memoryModel, .gptAstra)
        XCTAssertEqual(vm.snapshot?.memoryConflictStrategy, .preferNewest)

        // Navigation & Server Controls (Remote Live Access remains strictly read-only per #4818)
        let initialRemoteLiveAccess = vm.snapshot?.remoteLiveAccess
        await vm.setProjectGrouping(.byFolder)
        XCTAssertEqual(vm.snapshot?.projectGrouping, .byFolder)
        await vm.updateServerControls(
            workspaceMode: .local,
            runtimeMode: .workspaceWrite,
            autoPull: false,
            includeCoAuthors: true,
            streamingMode: .settledBlocks
        )
        XCTAssertEqual(vm.snapshot?.remoteLiveAccess, initialRemoteLiveAccess)
        XCTAssertEqual(vm.snapshot?.hubValueSummary(for: .serverControls), "Live access shared")
    }

    // MARK: - Opt-in 2x Light & Dark ImageRenderer Visual Proof

    func testWriteWave10GSettingsSuiteVisualProofSnapshots() async throws {
        guard let outputPath = ProcessInfo.processInfo.environment["GOAT_SNAPSHOT_DIR"], !outputPath.isEmpty else {
            throw XCTSkip("Set GOAT_SNAPSHOT_DIR to render 2x Light & Dark Settings Suite visual proof PNGs")
        }

        let directory = URL(fileURLWithPath: outputPath, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()

        var writtenFiles: [String] = []
        let themes: [(String, GoatColorPalette, ColorScheme)] = [
            ("light", .light, .light),
            ("dark", .dark, .dark),
        ]

        for (themeName, palette, scheme) in themes {
            let shots: [(String, CGSize, AnyView)] = [
                (
                    "settings-hub",
                    CGSize(width: 390, height: 844),
                    AnyView(SnapshotSettingsHubRenderView(viewModel: vm))
                ),
                (
                    "settings-appearance-language",
                    CGSize(width: 390, height: 844),
                    AnyView(SnapshotAppearanceAndLanguageRenderView(viewModel: vm))
                ),
                (
                    "settings-providers-channels",
                    CGSize(width: 390, height: 844),
                    AnyView(SnapshotProvidersAndChannelsRenderView(viewModel: vm))
                ),
            ]

            for (name, size, view) in shots {
                let target = directory.appendingPathComponent("wave10g-\(name)-\(themeName)@2x.png")
                let wrapped = view
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .background(palette.screen.color)
                    .environment(\.goatPalette, palette)
                    .environment(\.colorScheme, scheme)

                let renderer = ImageRenderer(content: wrapped)
                renderer.scale = 2.0
                renderer.proposedSize = ProposedViewSize(size)
                guard let cgImage = renderer.cgImage else {
                    XCTFail("ImageRenderer produced nil CGImage for \(name)-\(themeName)")
                    continue
                }
                try writePNG(cgImage: cgImage, to: target)
                writtenFiles.append(target.lastPathComponent)
            }
        }

        XCTAssertEqual(writtenFiles.count, 6)
    }

    private func writePNG(cgImage: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "Wave10GSnapshot", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot create PNG destination"])
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "Wave10GSnapshot", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to finalize PNG"])
        }
    }
}

// MARK: - ImageRenderer-Safe Snapshot Harnesses (No NavigationStack/ScrollView Collapse)

private struct SnapshotHeaderBar: View {
    @Environment(\.goatPalette) private var palette
    let title: String
    let showBack: Bool

    var body: some View {
        HStack(spacing: 8) {
            if showBack {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.icon.color)
            }
            Text(title)
                .font(.system(size: showBack ? 17 : 28, weight: .semibold))
                .foregroundStyle(palette.foreground.color)
            Spacer()
        }
        .padding(.horizontal, SettingsSuiteMetrics.horizontalInset)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
}

private struct SnapshotSettingsHubRenderView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable var viewModel: SettingsSuiteViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SnapshotHeaderBar(title: "Settings", showBack: false)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.iconMuted.color)
                Text("Search settings")
                    .font(SettingsSuiteMetrics.rowLabelFont)
                    .foregroundStyle(palette.foregroundMuted.color)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(palette.card.color)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, SettingsSuiteMetrics.horizontalInset)

            if let snapshot = viewModel.snapshot {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(viewModel.filteredSections) { filtered in
                        SettingsSuiteSection(title: filtered.section.title) {
                            ForEach(Array(filtered.routes.prefix(4).enumerated()), id: \.element.id) { index, route in
                                if index > 0 {
                                    SettingsSuiteDivider()
                                }
                                SettingsSuiteNavigationRow(
                                    symbolName: route.sfSymbol,
                                    title: route.title,
                                    trailingValue: snapshot.hubValueSummary(for: route),
                                    isAttentionValue: route == .providerAccounts && snapshot.providersNeedingAttentionCount > 0
                                ) {}
                            }
                        }
                    }
                }
                .padding(.horizontal, SettingsSuiteMetrics.horizontalInset)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct SnapshotAppearanceAndLanguageRenderView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable var viewModel: SettingsSuiteViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SnapshotHeaderBar(title: "Appearance & Language", showBack: true)

            if let snapshot = viewModel.snapshot {
                VStack(alignment: .leading, spacing: 18) {
                    SettingsSuiteSection(title: "Color Scheme") {
                        ForEach(Array(AppearancePreference.allCases.enumerated()), id: \.element.id) { index, mode in
                            if index > 0 { SettingsSuiteDivider(leadingInset: 16) }
                            SettingsSuiteChoiceRow(title: mode.rawValue, isSelected: snapshot.appearanceMode == mode) {}
                        }
                    }

                    SettingsSuiteSection(title: "Palette") {
                        ForEach(Array(SettingsThemePaletteID.allCases.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { SettingsSuiteDivider(leadingInset: 58) }
                            let spec = item.spec
                            HStack(spacing: 12) {
                                HStack(spacing: -6) {
                                    Circle().fill(spec.lightCanvas.color).frame(width: 20, height: 20)
                                        .overlay(Circle().fill(spec.lightAccent.color).frame(width: 7, height: 7))
                                        .overlay(Circle().strokeBorder(palette.border.color, lineWidth: 0.5))
                                    Circle().fill(spec.darkCanvas.color).frame(width: 20, height: 20)
                                        .overlay(Circle().fill(spec.darkAccent.color).frame(width: 7, height: 7))
                                        .overlay(Circle().strokeBorder(palette.border.color, lineWidth: 0.5))
                                }
                                Text(item.displayName)
                                    .font(SettingsSuiteMetrics.rowLabelFont)
                                    .foregroundStyle(palette.foreground.color)
                                Spacer()
                                if snapshot.selectedPalette == item {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(palette.foreground.color)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                    }

                    SettingsSuiteSection(title: "Language (9 Locales)") {
                        ForEach(Array([SettingsLocaleOption.system, .en, .ko, .ja, .zh].enumerated()), id: \.element.id) { index, locale in
                            if index > 0 { SettingsSuiteDivider(leadingInset: 16) }
                            SettingsSuiteChoiceRow(
                                title: locale.nativeDisplayName,
                                subtitle: locale == .system ? locale.englishName : "\(locale.englishName) · \(locale.rawValue)",
                                isSelected: snapshot.locale == locale
                            ) {}
                        }
                    }
                }
                .padding(.horizontal, SettingsSuiteMetrics.horizontalInset)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct SnapshotProvidersAndChannelsRenderView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable var viewModel: SettingsSuiteViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SnapshotHeaderBar(title: "Providers & Channels", showBack: true)

            if let snapshot = viewModel.snapshot {
                VStack(alignment: .leading, spacing: 18) {
                    SettingsSuiteSection {
                        SettingsSuiteMetricStrip(items: [
                            (label: "Ready", value: "5/7"),
                            (label: "Attention", value: "\(snapshot.providersNeedingAttentionCount)"),
                            (label: "Channels", value: "\(snapshot.connectedChannelsCount)/3"),
                        ])
                    }

                    SettingsSuiteSection(title: "Provider Accounts") {
                        ForEach(Array(snapshot.providerAccounts.enumerated()), id: \.element.id) { index, provider in
                            if index > 0 { SettingsSuiteDivider(leadingInset: 54) }
                            HStack(spacing: 12) {
                                Text(provider.id.badgeGlyph)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(palette.primaryForeground.color)
                                    .frame(width: 28, height: 28)
                                    .background(Circle().fill(palette.primary.color))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(provider.id.displayName)
                                        .font(SettingsSuiteMetrics.rowLabelFont)
                                        .foregroundStyle(palette.foreground.color)
                                    Text("\(provider.defaultModelLabel) · \(provider.accountLabel)")
                                        .font(SettingsSuiteMetrics.rowValueFont)
                                        .foregroundStyle(palette.foregroundMuted.color)
                                }
                                Spacer()
                                if let exception = provider.authState.exceptionLabel {
                                    Text(exception)
                                        .font(SettingsSuiteMetrics.rowCaptionFont)
                                        .foregroundStyle(
                                            provider.authState == .needsSignIn ? palette.danger.color : palette.warning.color
                                        )
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                        }
                    }

                    SettingsSuiteSection(title: "Messaging Channels") {
                        ForEach(Array(snapshot.channels.enumerated()), id: \.element.id) { index, channel in
                            if index > 0 { SettingsSuiteDivider() }
                            HStack(spacing: 12) {
                                Image(systemName: channel.id.sfSymbol)
                                    .font(.system(size: 17))
                                    .foregroundStyle(channel.isConnected ? palette.icon.color : palette.iconMuted.color)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(channel.id.displayName)
                                        .font(SettingsSuiteMetrics.rowLabelFont)
                                        .foregroundStyle(palette.foreground.color)
                                    Text("\(channel.workspaceLabel) · \(channel.transportSummary)")
                                        .font(SettingsSuiteMetrics.rowValueFont)
                                        .foregroundStyle(palette.foregroundMuted.color)
                                }
                                Spacer()
                                Text(channel.isConnected ? "Disconnect" : "Connect")
                                    .font(SettingsSuiteMetrics.rowValueFont)
                                    .foregroundStyle(channel.isConnected ? palette.danger.color : palette.foreground.color)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                        }
                    }
                }
                .padding(.horizontal, SettingsSuiteMetrics.horizontalInset)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Deterministic Test Doubles for Fail-Closed Concurrency & Partial Deletion

private actor StubPartialDeletionService: SettingsSuiteServiceProtocol {
    enum Mode: Sendable {
        case deletionPending
        case stillSignedIn
    }

    private let mode: Mode
    private let base = PreviewSettingsSuiteService()

    init(mode: Mode) {
        self.mode = mode
    }

    func loadSnapshot() async throws -> SettingsSuiteSnapshot { try await base.loadSnapshot() }
    func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async throws -> SettingsSuiteSnapshot { try await base.updateAppearance(mode: mode, palette: palette) }
    func setSyncComputerTheme(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setSyncComputerTheme(enabled) }
    func setFontScale(_ scale: SettingsFontScalePreset) async throws -> SettingsSuiteSnapshot { try await base.setFontScale(scale) }
    func setLocale(_ locale: SettingsLocaleOption) async throws -> SettingsSuiteSnapshot { try await base.setLocale(locale) }
    func moveNavigationTab(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveNavigationTab(id: id, direction: direction) }
    func toggleNavigationTabVisibility(id: String) async throws -> SettingsSuiteSnapshot { try await base.toggleNavigationTabVisibility(id: id) }
    func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async throws -> SettingsSuiteSnapshot { try await base.setProjectGrouping(mode) }
    func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async throws -> SettingsSuiteSnapshot { try await base.setReturnKeyBehavior(behavior) }
    func setHostPromptSuggestions(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setHostPromptSuggestions(enabled) }
    func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async throws -> SettingsSuiteSnapshot { try await base.setVoiceSettings(mode: mode, bluetoothHandsFree: bluetoothHandsFree) }
    func setDecisionAndFollowUp(privacy: NotificationPrivacyMode, decisionPush: Bool, followUp: SettingsFollowUpBehavior, autoSettle: Bool, toolVisibility: SettingsToolCallVisibility) async throws -> SettingsSuiteSnapshot { try await base.setDecisionAndFollowUp(privacy: privacy, decisionPush: decisionPush, followUp: followUp, autoSettle: autoSettle, toolVisibility: toolVisibility) }
    func signInProvider(_ provider: SettingsProviderKind) async throws -> SettingsSuiteSnapshot { try await base.signInProvider(provider) }
    func moveBackupModel(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveBackupModel(id: id, direction: direction) }
    func updateGoatBot(homeHostID: String, proactiveCadence: SettingsBotProactiveCadence, alertLevel: SettingsBotAlertLevel) async throws -> SettingsSuiteSnapshot { try await base.updateGoatBot(homeHostID: homeHostID, proactiveCadence: proactiveCadence, alertLevel: alertLevel) }
    func resetBotMemory() async throws -> SettingsSuiteSnapshot { try await base.resetBotMemory() }
    func connectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.connectChannel(platform) }
    func disconnectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.disconnectChannel(platform) }
    func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async throws -> SettingsSuiteSnapshot { try await base.setConnectorAccess(connectorID: connectorID, level: level) }
    func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async throws -> SettingsSuiteSnapshot { try await base.resolveToolApproval(approvalID: approvalID, approvalHash: approvalHash, approved: approved) }
    func setScheduledTaskEnabled(taskID: String, enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskEnabled(taskID: taskID, enabled: enabled) }
    func setScheduledTaskPaused(taskID: String, paused: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskPaused(taskID: taskID, paused: paused) }
    func runScheduledTaskNow(taskID: String) async throws -> SettingsSuiteSnapshot { try await base.runScheduledTaskNow(taskID: taskID) }
    func updateMemoryV2(retention: SettingsMemoryRetentionPolicy, captureScope: SettingsMemoryCaptureScope, model: SettingsMemoryModelOption, conflictStrategy: SettingsMemoryConflictStrategy) async throws -> SettingsSuiteSnapshot { try await base.updateMemoryV2(retention: retention, captureScope: captureScope, model: model, conflictStrategy: conflictStrategy) }
    func clearMemoryV2() async throws -> SettingsSuiteSnapshot { try await base.clearMemoryV2() }
    func setDefaultExecutionHost(hostID: String) async throws -> SettingsSuiteSnapshot { try await base.setDefaultExecutionHost(hostID: hostID) }
    func revokeMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeMeshDevice(deviceID: deviceID) }
    func restoreMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.restoreMeshDevice(deviceID: deviceID) }
    func updateServerControls(workspaceMode: SettingsWorkspaceEnvMode, runtimeMode: SettingsDefaultRuntimeMode, autoPull: Bool, includeCoAuthors: Bool, streamingMode: SettingsResponseStreamingMode) async throws -> SettingsSuiteSnapshot { try await base.updateServerControls(workspaceMode: workspaceMode, runtimeMode: runtimeMode, autoPull: autoPull, includeCoAuthors: includeCoAuthors, streamingMode: streamingMode) }
    func clearEnvironmentCache(environmentID: String) async throws -> SettingsSuiteSnapshot { try await base.clearEnvironmentCache(environmentID: environmentID) }
    func clearAllClientCaches() async throws -> SettingsSuiteSnapshot { try await base.clearAllClientCaches() }
    func checkForAppUpdate() async throws -> SettingsSuiteSnapshot { try await base.checkForAppUpdate() }
    func revokeWebSession(sessionID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeWebSession(sessionID: sessionID) }
    func signOutAccount() async throws -> SettingsSuiteSnapshot { try await base.signOutAccount() }
    func signBackInAccount() async throws -> SettingsSuiteSnapshot { try await base.signBackInAccount() }
    func unbindMesh() async throws -> SettingsSuiteSnapshot { try await base.unbindMesh() }

    func deleteAccount(confirmEmail: String, confirmPhrase: String) async throws -> SettingsSuiteSnapshot {
        var snapshot = try await base.loadSnapshot()
        let current = snapshot.account
        switch mode {
        case .deletionPending:
            snapshot.account = SettingsSuiteAccountProfile(
                isSignedIn: false,
                displayName: current.displayName,
                email: current.email,
                authProviderLabel: current.authProviderLabel,
                accountID: current.accountID,
                planTierLabel: current.planTierLabel,
                relayHostLabel: current.relayHostLabel,
                meshBound: true,
                activeRunsCount: 0,
                deletionPending: true,
                activeSessions: [],
                deletionSteps: [
                    AccountDeletionStep(id: "cloud_account", label: "Cloud account", status: "Done"),
                    AccountDeletionStep(id: "mesh_unbind", label: "Mesh binding", status: "Pending"),
                ]
            )
        case .stillSignedIn:
            snapshot.account = current
        }
        return snapshot
    }
}

private actor DelayedLocaleService: SettingsSuiteServiceProtocol {
    private let base = PreviewSettingsSuiteService()
    private var startedLocales: Set<SettingsLocaleOption> = []
    private var startWaiters: [SettingsLocaleOption: CheckedContinuation<Void, Never>] = [:]
    private var releaseWaiters: [SettingsLocaleOption: CheckedContinuation<SettingsSuiteSnapshot, Never>] = [:]

    func waitUntilLocaleRequested(_ locale: SettingsLocaleOption) async {
        if startedLocales.contains(locale) { return }
        await withCheckedContinuation { continuation in
            startWaiters[locale] = continuation
        }
    }

    func completeLocale(_ locale: SettingsLocaleOption) async {
        var snapshot = (try? await base.loadSnapshot()) ?? .sample()
        snapshot.locale = locale
        if let continuation = releaseWaiters.removeValue(forKey: locale) {
            continuation.resume(returning: snapshot)
        }
    }

    func setLocale(_ locale: SettingsLocaleOption) async throws -> SettingsSuiteSnapshot {
        startedLocales.insert(locale)
        if let waiter = startWaiters.removeValue(forKey: locale) {
            waiter.resume()
        }
        return await withCheckedContinuation { continuation in
            releaseWaiters[locale] = continuation
        }
    }

    func loadSnapshot() async throws -> SettingsSuiteSnapshot { try await base.loadSnapshot() }
    func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async throws -> SettingsSuiteSnapshot { try await base.updateAppearance(mode: mode, palette: palette) }
    func setSyncComputerTheme(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setSyncComputerTheme(enabled) }
    func setFontScale(_ scale: SettingsFontScalePreset) async throws -> SettingsSuiteSnapshot { try await base.setFontScale(scale) }
    func moveNavigationTab(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveNavigationTab(id: id, direction: direction) }
    func toggleNavigationTabVisibility(id: String) async throws -> SettingsSuiteSnapshot { try await base.toggleNavigationTabVisibility(id: id) }
    func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async throws -> SettingsSuiteSnapshot { try await base.setProjectGrouping(mode) }
    func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async throws -> SettingsSuiteSnapshot { try await base.setReturnKeyBehavior(behavior) }
    func setHostPromptSuggestions(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setHostPromptSuggestions(enabled) }
    func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async throws -> SettingsSuiteSnapshot { try await base.setVoiceSettings(mode: mode, bluetoothHandsFree: bluetoothHandsFree) }
    func setDecisionAndFollowUp(privacy: NotificationPrivacyMode, decisionPush: Bool, followUp: SettingsFollowUpBehavior, autoSettle: Bool, toolVisibility: SettingsToolCallVisibility) async throws -> SettingsSuiteSnapshot { try await base.setDecisionAndFollowUp(privacy: privacy, decisionPush: decisionPush, followUp: followUp, autoSettle: autoSettle, toolVisibility: toolVisibility) }
    func signInProvider(_ provider: SettingsProviderKind) async throws -> SettingsSuiteSnapshot { try await base.signInProvider(provider) }
    func moveBackupModel(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveBackupModel(id: id, direction: direction) }
    func updateGoatBot(homeHostID: String, proactiveCadence: SettingsBotProactiveCadence, alertLevel: SettingsBotAlertLevel) async throws -> SettingsSuiteSnapshot { try await base.updateGoatBot(homeHostID: homeHostID, proactiveCadence: proactiveCadence, alertLevel: alertLevel) }
    func resetBotMemory() async throws -> SettingsSuiteSnapshot { try await base.resetBotMemory() }
    func connectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.connectChannel(platform) }
    func disconnectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.disconnectChannel(platform) }
    func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async throws -> SettingsSuiteSnapshot { try await base.setConnectorAccess(connectorID: connectorID, level: level) }
    func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async throws -> SettingsSuiteSnapshot { try await base.resolveToolApproval(approvalID: approvalID, approvalHash: approvalHash, approved: approved) }
    func setScheduledTaskEnabled(taskID: String, enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskEnabled(taskID: taskID, enabled: enabled) }
    func setScheduledTaskPaused(taskID: String, paused: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskPaused(taskID: taskID, paused: paused) }
    func runScheduledTaskNow(taskID: String) async throws -> SettingsSuiteSnapshot { try await base.runScheduledTaskNow(taskID: taskID) }
    func updateMemoryV2(retention: SettingsMemoryRetentionPolicy, captureScope: SettingsMemoryCaptureScope, model: SettingsMemoryModelOption, conflictStrategy: SettingsMemoryConflictStrategy) async throws -> SettingsSuiteSnapshot { try await base.updateMemoryV2(retention: retention, captureScope: captureScope, model: model, conflictStrategy: conflictStrategy) }
    func clearMemoryV2() async throws -> SettingsSuiteSnapshot { try await base.clearMemoryV2() }
    func setDefaultExecutionHost(hostID: String) async throws -> SettingsSuiteSnapshot { try await base.setDefaultExecutionHost(hostID: hostID) }
    func revokeMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeMeshDevice(deviceID: deviceID) }
    func restoreMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.restoreMeshDevice(deviceID: deviceID) }
    func updateServerControls(workspaceMode: SettingsWorkspaceEnvMode, runtimeMode: SettingsDefaultRuntimeMode, autoPull: Bool, includeCoAuthors: Bool, streamingMode: SettingsResponseStreamingMode) async throws -> SettingsSuiteSnapshot { try await base.updateServerControls(workspaceMode: workspaceMode, runtimeMode: runtimeMode, autoPull: autoPull, includeCoAuthors: includeCoAuthors, streamingMode: streamingMode) }
    func clearEnvironmentCache(environmentID: String) async throws -> SettingsSuiteSnapshot { try await base.clearEnvironmentCache(environmentID: environmentID) }
    func clearAllClientCaches() async throws -> SettingsSuiteSnapshot { try await base.clearAllClientCaches() }
    func checkForAppUpdate() async throws -> SettingsSuiteSnapshot { try await base.checkForAppUpdate() }
    func revokeWebSession(sessionID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeWebSession(sessionID: sessionID) }
    func signOutAccount() async throws -> SettingsSuiteSnapshot { try await base.signOutAccount() }
    func signBackInAccount() async throws -> SettingsSuiteSnapshot { try await base.signBackInAccount() }
    func unbindMesh() async throws -> SettingsSuiteSnapshot { try await base.unbindMesh() }
    func deleteAccount(confirmEmail: String, confirmPhrase: String) async throws -> SettingsSuiteSnapshot { try await base.deleteAccount(confirmEmail: confirmEmail, confirmPhrase: confirmPhrase) }
}

private actor DeletionInvocationSpyService: SettingsSuiteServiceProtocol {
    private let base = PreviewSettingsSuiteService()
    private(set) var deleteInvocationCount = 0

    func loadSnapshot() async throws -> SettingsSuiteSnapshot { try await base.loadSnapshot() }
    func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async throws -> SettingsSuiteSnapshot { try await base.updateAppearance(mode: mode, palette: palette) }
    func setSyncComputerTheme(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setSyncComputerTheme(enabled) }
    func setFontScale(_ scale: SettingsFontScalePreset) async throws -> SettingsSuiteSnapshot { try await base.setFontScale(scale) }
    func setLocale(_ locale: SettingsLocaleOption) async throws -> SettingsSuiteSnapshot { try await base.setLocale(locale) }
    func moveNavigationTab(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveNavigationTab(id: id, direction: direction) }
    func toggleNavigationTabVisibility(id: String) async throws -> SettingsSuiteSnapshot { try await base.toggleNavigationTabVisibility(id: id) }
    func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async throws -> SettingsSuiteSnapshot { try await base.setProjectGrouping(mode) }
    func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async throws -> SettingsSuiteSnapshot { try await base.setReturnKeyBehavior(behavior) }
    func setHostPromptSuggestions(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setHostPromptSuggestions(enabled) }
    func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async throws -> SettingsSuiteSnapshot { try await base.setVoiceSettings(mode: mode, bluetoothHandsFree: bluetoothHandsFree) }
    func setDecisionAndFollowUp(privacy: NotificationPrivacyMode, decisionPush: Bool, followUp: SettingsFollowUpBehavior, autoSettle: Bool, toolVisibility: SettingsToolCallVisibility) async throws -> SettingsSuiteSnapshot { try await base.setDecisionAndFollowUp(privacy: privacy, decisionPush: decisionPush, followUp: followUp, autoSettle: autoSettle, toolVisibility: toolVisibility) }
    func signInProvider(_ provider: SettingsProviderKind) async throws -> SettingsSuiteSnapshot { try await base.signInProvider(provider) }
    func moveBackupModel(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveBackupModel(id: id, direction: direction) }
    func updateGoatBot(homeHostID: String, proactiveCadence: SettingsBotProactiveCadence, alertLevel: SettingsBotAlertLevel) async throws -> SettingsSuiteSnapshot { try await base.updateGoatBot(homeHostID: homeHostID, proactiveCadence: proactiveCadence, alertLevel: alertLevel) }
    func resetBotMemory() async throws -> SettingsSuiteSnapshot { try await base.resetBotMemory() }
    func connectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.connectChannel(platform) }
    func disconnectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.disconnectChannel(platform) }
    func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async throws -> SettingsSuiteSnapshot { try await base.setConnectorAccess(connectorID: connectorID, level: level) }
    func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async throws -> SettingsSuiteSnapshot { try await base.resolveToolApproval(approvalID: approvalID, approvalHash: approvalHash, approved: approved) }
    func setScheduledTaskEnabled(taskID: String, enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskEnabled(taskID: taskID, enabled: enabled) }
    func setScheduledTaskPaused(taskID: String, paused: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskPaused(taskID: taskID, paused: paused) }
    func runScheduledTaskNow(taskID: String) async throws -> SettingsSuiteSnapshot { try await base.runScheduledTaskNow(taskID: taskID) }
    func updateMemoryV2(retention: SettingsMemoryRetentionPolicy, captureScope: SettingsMemoryCaptureScope, model: SettingsMemoryModelOption, conflictStrategy: SettingsMemoryConflictStrategy) async throws -> SettingsSuiteSnapshot { try await base.updateMemoryV2(retention: retention, captureScope: captureScope, model: model, conflictStrategy: conflictStrategy) }
    func clearMemoryV2() async throws -> SettingsSuiteSnapshot { try await base.clearMemoryV2() }
    func setDefaultExecutionHost(hostID: String) async throws -> SettingsSuiteSnapshot { try await base.setDefaultExecutionHost(hostID: hostID) }
    func revokeMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeMeshDevice(deviceID: deviceID) }
    func restoreMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.restoreMeshDevice(deviceID: deviceID) }
    func updateServerControls(workspaceMode: SettingsWorkspaceEnvMode, runtimeMode: SettingsDefaultRuntimeMode, autoPull: Bool, includeCoAuthors: Bool, streamingMode: SettingsResponseStreamingMode) async throws -> SettingsSuiteSnapshot { try await base.updateServerControls(workspaceMode: workspaceMode, runtimeMode: runtimeMode, autoPull: autoPull, includeCoAuthors: includeCoAuthors, streamingMode: streamingMode) }
    func clearEnvironmentCache(environmentID: String) async throws -> SettingsSuiteSnapshot { try await base.clearEnvironmentCache(environmentID: environmentID) }
    func clearAllClientCaches() async throws -> SettingsSuiteSnapshot { try await base.clearAllClientCaches() }
    func checkForAppUpdate() async throws -> SettingsSuiteSnapshot { try await base.checkForAppUpdate() }
    func revokeWebSession(sessionID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeWebSession(sessionID: sessionID) }
    func signOutAccount() async throws -> SettingsSuiteSnapshot { try await base.signOutAccount() }
    func signBackInAccount() async throws -> SettingsSuiteSnapshot { try await base.signBackInAccount() }
    func unbindMesh() async throws -> SettingsSuiteSnapshot { try await base.unbindMesh() }
    func deleteAccount(confirmEmail: String, confirmPhrase: String) async throws -> SettingsSuiteSnapshot {
        deleteInvocationCount += 1
        return try await base.deleteAccount(confirmEmail: confirmEmail, confirmPhrase: confirmPhrase)
    }
}

private actor CancellableLoadService: SettingsSuiteServiceProtocol {
    private let base = PreviewSettingsSuiteService()
    private var loadStarted = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var loadContinuation: CheckedContinuation<SettingsSuiteSnapshot, any Error>?

    func waitUntilLoadStarted() async {
        if loadStarted { return }
        await withCheckedContinuation { continuation in
            startWaiter = continuation
        }
    }

    func resumeLoad() {
        loadContinuation?.resume(throwing: CancellationError())
        loadContinuation = nil
    }

    func loadSnapshot() async throws -> SettingsSuiteSnapshot {
        loadStarted = true
        startWaiter?.resume()
        startWaiter = nil
        return try await withCheckedThrowingContinuation { continuation in
            loadContinuation = continuation
        }
    }

    func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async throws -> SettingsSuiteSnapshot { try await base.updateAppearance(mode: mode, palette: palette) }
    func setSyncComputerTheme(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setSyncComputerTheme(enabled) }
    func setFontScale(_ scale: SettingsFontScalePreset) async throws -> SettingsSuiteSnapshot { try await base.setFontScale(scale) }
    func setLocale(_ locale: SettingsLocaleOption) async throws -> SettingsSuiteSnapshot { try await base.setLocale(locale) }
    func moveNavigationTab(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveNavigationTab(id: id, direction: direction) }
    func toggleNavigationTabVisibility(id: String) async throws -> SettingsSuiteSnapshot { try await base.toggleNavigationTabVisibility(id: id) }
    func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async throws -> SettingsSuiteSnapshot { try await base.setProjectGrouping(mode) }
    func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async throws -> SettingsSuiteSnapshot { try await base.setReturnKeyBehavior(behavior) }
    func setHostPromptSuggestions(_ enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setHostPromptSuggestions(enabled) }
    func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async throws -> SettingsSuiteSnapshot { try await base.setVoiceSettings(mode: mode, bluetoothHandsFree: bluetoothHandsFree) }
    func setDecisionAndFollowUp(privacy: NotificationPrivacyMode, decisionPush: Bool, followUp: SettingsFollowUpBehavior, autoSettle: Bool, toolVisibility: SettingsToolCallVisibility) async throws -> SettingsSuiteSnapshot { try await base.setDecisionAndFollowUp(privacy: privacy, decisionPush: decisionPush, followUp: followUp, autoSettle: autoSettle, toolVisibility: toolVisibility) }
    func signInProvider(_ provider: SettingsProviderKind) async throws -> SettingsSuiteSnapshot { try await base.signInProvider(provider) }
    func moveBackupModel(id: String, direction: Int) async throws -> SettingsSuiteSnapshot { try await base.moveBackupModel(id: id, direction: direction) }
    func updateGoatBot(homeHostID: String, proactiveCadence: SettingsBotProactiveCadence, alertLevel: SettingsBotAlertLevel) async throws -> SettingsSuiteSnapshot { try await base.updateGoatBot(homeHostID: homeHostID, proactiveCadence: proactiveCadence, alertLevel: alertLevel) }
    func resetBotMemory() async throws -> SettingsSuiteSnapshot { try await base.resetBotMemory() }
    func connectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.connectChannel(platform) }
    func disconnectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot { try await base.disconnectChannel(platform) }
    func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async throws -> SettingsSuiteSnapshot { try await base.setConnectorAccess(connectorID: connectorID, level: level) }
    func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async throws -> SettingsSuiteSnapshot { try await base.resolveToolApproval(approvalID: approvalID, approvalHash: approvalHash, approved: approved) }
    func setScheduledTaskEnabled(taskID: String, enabled: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskEnabled(taskID: taskID, enabled: enabled) }
    func setScheduledTaskPaused(taskID: String, paused: Bool) async throws -> SettingsSuiteSnapshot { try await base.setScheduledTaskPaused(taskID: taskID, paused: paused) }
    func runScheduledTaskNow(taskID: String) async throws -> SettingsSuiteSnapshot { try await base.runScheduledTaskNow(taskID: taskID) }
    func updateMemoryV2(retention: SettingsMemoryRetentionPolicy, captureScope: SettingsMemoryCaptureScope, model: SettingsMemoryModelOption, conflictStrategy: SettingsMemoryConflictStrategy) async throws -> SettingsSuiteSnapshot { try await base.updateMemoryV2(retention: retention, captureScope: captureScope, model: model, conflictStrategy: conflictStrategy) }
    func clearMemoryV2() async throws -> SettingsSuiteSnapshot { try await base.clearMemoryV2() }
    func setDefaultExecutionHost(hostID: String) async throws -> SettingsSuiteSnapshot { try await base.setDefaultExecutionHost(hostID: hostID) }
    func revokeMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeMeshDevice(deviceID: deviceID) }
    func restoreMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot { try await base.restoreMeshDevice(deviceID: deviceID) }
    func updateServerControls(workspaceMode: SettingsWorkspaceEnvMode, runtimeMode: SettingsDefaultRuntimeMode, autoPull: Bool, includeCoAuthors: Bool, streamingMode: SettingsResponseStreamingMode) async throws -> SettingsSuiteSnapshot { try await base.updateServerControls(workspaceMode: workspaceMode, runtimeMode: runtimeMode, autoPull: autoPull, includeCoAuthors: includeCoAuthors, streamingMode: streamingMode) }
    func clearEnvironmentCache(environmentID: String) async throws -> SettingsSuiteSnapshot { try await base.clearEnvironmentCache(environmentID: environmentID) }
    func clearAllClientCaches() async throws -> SettingsSuiteSnapshot { try await base.clearAllClientCaches() }
    func checkForAppUpdate() async throws -> SettingsSuiteSnapshot { try await base.checkForAppUpdate() }
    func revokeWebSession(sessionID: String) async throws -> SettingsSuiteSnapshot { try await base.revokeWebSession(sessionID: sessionID) }
    func signOutAccount() async throws -> SettingsSuiteSnapshot { try await base.signOutAccount() }
    func signBackInAccount() async throws -> SettingsSuiteSnapshot { try await base.signBackInAccount() }
    func unbindMesh() async throws -> SettingsSuiteSnapshot { try await base.unbindMesh() }
    func deleteAccount(confirmEmail: String, confirmPhrase: String) async throws -> SettingsSuiteSnapshot { try await base.deleteAccount(confirmEmail: confirmEmail, confirmPhrase: confirmPhrase) }
}
