import Foundation
import XCTest
@testable import GoatMobileiOSCore

private struct Wave7FStubBiometricAuthorizer: BiometricApprovalAuthorizer {
    let outcome: BiometricAuthorizationOutcome
    func authorizeApproval(reason: String) async -> BiometricAuthorizationOutcome { outcome }
}

final class Wave7FM4CControlSurfacesQualityTests: XCTestCase {
    // MARK: - P0-1: DiagnosticsRedactor Secret Leak Coverage

    func testDiagnosticsRedactorScrubsPairCodesSignaturesKeysInJSONQueryAndText() throws {
        let rawInput = """
        {"code": "PAIR-112233", "pair_code": "PC-445566", "pairCode": "PC-778899", "sig": "sig_raw_001", "signature": "signature_raw_002", "key": "raw_key_003", "secret": "raw_sec_004", "token": "raw_tok_005", "password": "raw_pw_006", "cookie": "raw_ck_007"}
        {"pair_code": 849201, "code": 774411}
        url=https://host.goat.si/pair?pair_code=QP_111&pairCode=QP_222&code=QP_333&sig=QP_444&signature=QP_555&key=QP_666&ok=true
        encoded=https%3A%2F%2Fhost.goat.si%2Fpair%3Fpair_code%3DENC_PC_1%26pairCode%3DENC_PC_2%26sig%3DENC_SIG_3%26signature%3DENC_SIG_4
        text pair_code=TXT_PC_1 pairCode=TXT_PC_2 code: TXT_CODE_3 sig=TXT_SIG_4 signature: TXT_SIG_5 key=TXT_KEY_6
        """

        let redacted = try DiagnosticsRedactor.safeRedactedExport(rawInput)
        XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(redacted))

        let forbiddenSubstrings = [
            "PAIR-112233",
            "PC-445566",
            "PC-778899",
            "sig_raw_001",
            "signature_raw_002",
            "raw_key_003",
            "raw_sec_004",
            "raw_tok_005",
            "raw_pw_006",
            "raw_ck_007",
            "849201",
            "774411",
            "QP_111",
            "QP_222",
            "QP_333",
            "QP_444",
            "QP_555",
            "QP_666",
            "ENC_PC_1",
            "ENC_PC_2",
            "ENC_SIG_3",
            "ENC_SIG_4",
            "TXT_PC_1",
            "TXT_PC_2",
            "TXT_CODE_3",
            "TXT_SIG_4",
            "TXT_SIG_5",
            "TXT_KEY_6",
        ]
        for secret in forbiddenSubstrings {
            XCTAssertFalse(redacted.contains(secret), "Secret leaked after redaction: \(secret)")
        }
        // Safe non-secret parameters remain intact
        XCTAssertTrue(redacted.contains("ok=true"))
    }

    func testDiagnosticsRedactorScrubsSingleTokenURLUserinfo() throws {
        let rawInput = """
        dial https://single_secret_token_99@relay.goat.si/ws
        stream wss://ghp_SingleTokenUserinfo123456@host.local:8443/stream
        pair http://alice:secretpass@192.168.1.42:8443/api
        """

        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("https://leaked_single_token@relay.goat.si/ws"))

        let redacted = try DiagnosticsRedactor.safeRedactedExport(rawInput)
        XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(redacted))
        XCTAssertFalse(redacted.contains("single_secret_token_99"))
        XCTAssertFalse(redacted.contains("ghp_SingleTokenUserinfo123456"))
        XCTAssertFalse(redacted.contains("alice:secretpass"))
        XCTAssertTrue(redacted.contains("https://[REDACTED]@relay.goat.si/ws"))
        XCTAssertTrue(redacted.contains("wss://[REDACTED]@host.local:8443/stream"))
        XCTAssertTrue(redacted.contains("http://[REDACTED]:[REDACTED]@192.168.1.42:8443/api"))
    }

    func testDiagnosticsRedactorScrubsNonBearerAuthorizationHeaders() throws {
        let rawInput = """
        Authorization: Basic dXNlcjpwYXNzMTIz
        Authorization: Token tok_non_bearer_12345
        Authorization: Digest username="jun", realm="goat", nonce="dcd98b7102dd2f0e", response="6629fae49393a053"
        Authorization: ApiKey ak_secret_api_key_999
        Authorization: AWS4-HMAC-SHA256 Credential=AKIAIOSFODNN7EXAMPLE/20261219/us-east-1/s3/aws4_request
        Proxy-Authorization: CustomScheme custom_secret_val_42
        {"Authorization": "Token json_tok_secret_11", "Proxy-Authorization": "ApiKey json_ak_secret_22"}
        """

        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("Authorization: Token leaked_tok_abc123"))
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("Authorization: ApiKey leaked_ak_abc123"))
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("Authorization: Digest username=\"jun\", response=\"deadbeef\""))

        let redacted = try DiagnosticsRedactor.safeRedactedExport(rawInput)
        XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(redacted))

        let forbiddenSubstrings = [
            "dXNlcjpwYXNzMTIz",
            "tok_non_bearer_12345",
            "dcd98b7102dd2f0e",
            "6629fae49393a053",
            "ak_secret_api_key_999",
            "AKIAIOSFODNN7EXAMPLE",
            "custom_secret_val_42",
            "json_tok_secret_11",
            "json_ak_secret_22",
        ]
        for secret in forbiddenSubstrings {
            XCTAssertFalse(redacted.contains(secret), "Non-Bearer Authorization secret leaked: \(secret)")
        }
    }

    func testDiagnosticsRedactorScrubsVendorTailscaleGeminiOpenAIAnthropicGitHubAndGoatTokens() throws {
        let tokens = [
            "tskey-auth-k123456CNTRL-secretTailscaleKey99",
            "tskey-api-k987654CNTRL-anotherTailscaleKey",
            "AIzaSyDaGmWKa4JsXZ-HjGw7ISLn_3namBGewQe",
            "sk-ant-api03-secretAnthropicKey1234567890",
            "sk-proj-secretOpenAIKey1234567890",
            "ghp_SuperSecretGitHubToken1234567890",
            "github_pat_11ABCDEF0123456789_secretToken",
            "goat_live_secretToken987654321",
        ]

        for token in tokens {
            XCTAssertTrue(
                DiagnosticsRedactor.containsResidualSecret("leaked=\(token)"),
                "containsResidualSecret must detect vendor token: \(token)"
            )
            let redacted = try DiagnosticsRedactor.safeRedactedExport("event payload \(token) done")
            XCTAssertFalse(redacted.contains(token), "Vendor token leaked: \(token)")
            XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(redacted))
        }
    }

    func testDiagnosticsRedactorSanitizesExportedFilenamesAgainstTraversalAndSecrets() {
        XCTAssertEqual(
            DiagnosticsRedactor.sanitizeFilename("../../evil/diag-6448.txt"),
            "diag-6448.txt"
        )
        XCTAssertEqual(
            DiagnosticsRedactor.sanitizeFilename("..\\..\\windows\\secret.txt"),
            "secret.txt"
        )
        XCTAssertEqual(
            DiagnosticsRedactor.sanitizeFilename("%2e%2e%2fdiag.txt"),
            DiagnosticsRedactor.defaultExportFilename
        )
        XCTAssertEqual(
            DiagnosticsRedactor.sanitizeFilename(".hidden"),
            DiagnosticsRedactor.defaultExportFilename
        )
        XCTAssertEqual(
            DiagnosticsRedactor.sanitizeFilename(".."),
            DiagnosticsRedactor.defaultExportFilename
        )

        let secretFilename = "diag-tskey-auth-k123456CNTRL-secretTailscaleKey99-goat_live_secretToken9876.txt"
        let sanitized = DiagnosticsRedactor.sanitizeFilename(secretFilename)
        XCTAssertFalse(sanitized.contains("tskey-auth"))
        XCTAssertFalse(sanitized.contains("goat_live_secretToken9876"))
        XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(sanitized))

        let querySecretFilename = "diag.txt?token=raw_filename_tok_999#frag"
        let sanitizedQuery = DiagnosticsRedactor.sanitizeFilename(querySecretFilename)
        XCTAssertFalse(sanitizedQuery.contains("raw_filename_tok_999"))
        XCTAssertFalse(sanitizedQuery.contains("?"))
        XCTAssertFalse(sanitizedQuery.contains("#"))
    }

    // MARK: - P0-2: Pre-compiled Static Regexes & Fail-Closed Engine Guarantee

    func testDiagnosticsRedactorPrecompilesStaticRegexesAndFailsClosedOnRegexCompilationFailure() {
        XCTAssertFalse(DiagnosticsRedactor.hasCompilationFailure)
        XCTAssertGreaterThan(DiagnosticsRedactor.compiledRuleCount, 0)
        XCTAssertGreaterThan(DiagnosticsRedactor.compiledResidualPatternCount, 0)

        let brokenRule = DiagnosticsRedactor.CompiledRedactionRule(
            pattern: "[unclosed-regex-group",
            replacement: "[REDACTED]",
            options: []
        )
        let brokenResidual = DiagnosticsRedactor.CompiledResidualPattern(
            pattern: "[unclosed-residual",
            options: []
        )

        let rawSecret = "Authorization: Bearer super_secret_raw_token_12345"

        // redact must fail closed and NEVER return raw text when a rule failed compilation
        let failedRedaction = DiagnosticsRedactor.redact(rawSecret, using: [brokenRule])
        XCTAssertEqual(failedRedaction, DiagnosticsRedactor.failClosedRedactionMarker)
        XCTAssertFalse(failedRedaction.contains("super_secret_raw_token_12345"))

        // containsResidualSecret must fail closed (return true) when a residual regex failed compilation
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("clean text", using: [brokenResidual]))

        // safeRedactedExport must throw redactionFailed when either rule or residual regex fails
        XCTAssertThrowsError(
            try DiagnosticsRedactor.safeRedactedExport(
                rawSecret,
                usingRules: [brokenRule],
                residualPatterns: []
            )
        ) { error in
            guard case M4CServiceError.redactionFailed = error else {
                XCTFail("Expected M4CServiceError.redactionFailed, got \(error)")
                return
            }
        }

        XCTAssertThrowsError(
            try DiagnosticsRedactor.safeRedactedExport(
                "clean text",
                usingRules: [],
                residualPatterns: [brokenResidual]
            )
        ) { error in
            guard case M4CServiceError.redactionFailed = error else {
                XCTFail("Expected M4CServiceError.redactionFailed, got \(error)")
                return
            }
        }
    }

    // MARK: - P0-4: Protected App Unshield Confirmation + Biometric Gate

    @MainActor
    func testUnshieldingProtectedAppRequiresConfirmationAndBiometricAuthorizationFailClosed() async throws {
        let service = PreviewSettingsService()
        let failClosedVM = SettingsViewModel(
            service: service,
            biometricAuthorizer: FailClosedBiometricAuthorizer()
        )
        await failClosedVM.load()

        // 1Password starts shielded
        XCTAssertEqual(
            failClosedVM.snapshot?.protectedApps.first(where: { $0.id == "app-1password" })?.isProtected,
            true
        )

        // Calling toggleProtectedApp on a protected app MUST NOT unshield immediately; it must stage confirmation
        await failClosedVM.toggleProtectedApp(appID: "app-1password")
        XCTAssertEqual(
            failClosedVM.snapshot?.protectedApps.first(where: { $0.id == "app-1password" })?.isProtected,
            true
        )
        let pending = try XCTUnwrap(failClosedVM.pendingConfirmation)
        guard case .unshieldProtectedApp(let appID, let name, _) = pending else {
            XCTFail("Expected .unshieldProtectedApp confirmation, got \(pending)")
            return
        }
        XCTAssertEqual(appID, "app-1password")
        XCTAssertEqual(name, "1Password")

        // Confirming with FailClosedBiometricAuthorizer MUST FAIL CLOSED
        failClosedVM.cancelConfirmation()
        await failClosedVM.confirmPendingAction(pending)
        XCTAssertEqual(
            failClosedVM.snapshot?.protectedApps.first(where: { $0.id == "app-1password" })?.isProtected,
            true
        )
        XCTAssertNotNil(failClosedVM.actionErrorMessage)

        // Denied biometric also fails closed
        let deniedVM = SettingsViewModel(
            service: service,
            biometricAuthorizer: Wave7FStubBiometricAuthorizer(outcome: .denied("Face ID did not match"))
        )
        await deniedVM.load()
        await deniedVM.toggleProtectedApp(appID: "app-keychain")
        let keychainPending = try XCTUnwrap(deniedVM.pendingConfirmation)
        await deniedVM.confirmPendingAction(keychainPending)
        XCTAssertEqual(
            deniedVM.snapshot?.protectedApps.first(where: { $0.id == "app-keychain" })?.isProtected,
            true
        )
        XCTAssertNotNil(deniedVM.actionErrorMessage)

        // Authorized biometric succeeds after confirmation, and re-shielding works in one tap (reverse state)
        let authorizedVM = SettingsViewModel(
            service: service,
            biometricAuthorizer: Wave7FStubBiometricAuthorizer(outcome: .authorized)
        )
        await authorizedVM.load()
        await authorizedVM.toggleProtectedApp(appID: "app-banking")
        let bankingPending = try XCTUnwrap(authorizedVM.pendingConfirmation)
        authorizedVM.cancelConfirmation() // simulate SwiftUI dialog dismissal race
        await authorizedVM.confirmPendingAction(bankingPending)
        XCTAssertEqual(
            authorizedVM.snapshot?.protectedApps.first(where: { $0.id == "app-banking" })?.isProtected,
            false
        )
        XCTAssertNil(authorizedVM.actionErrorMessage)

        // Reverse state: re-shielding does not require destructive confirmation and restores protection immediately
        await authorizedVM.toggleProtectedApp(appID: "app-banking")
        XCTAssertNil(authorizedVM.pendingConfirmation)
        XCTAssertEqual(
            authorizedVM.snapshot?.protectedApps.first(where: { $0.id == "app-banking" })?.isProtected,
            true
        )
    }

    // MARK: - P0-4: FleetControl Run Now & Drain Confirmation + Reverse States

    @MainActor
    func testFleetRunNowAndDrainAgentRequireExplicitConfirmationWithReverseStates() async throws {
        let service = PreviewFleetControlService()
        let vm = FleetControlViewModel(service: service)
        await vm.load()

        // Run Now stages confirmation instead of firing immediately
        vm.requestTriggerRoutineNowConfirmation(routineID: "rtn-ci-digest")
        let runPending = try XCTUnwrap(vm.pendingConfirmation)
        guard case .triggerRoutineNow(let routineID, let name, _, _) = runPending else {
            XCTFail("Expected .triggerRoutineNow confirmation, got \(runPending)")
            return
        }
        XCTAssertEqual(routineID, "rtn-ci-digest")
        XCTAssertEqual(name, "Morning CI Digest")
        XCTAssertNotEqual(
            vm.snapshot?.routines.first(where: { $0.id == "rtn-ci-digest" })?.lastOutcomeLabel,
            "Triggered manually · Running"
        )

        // Cancel keeps routine untriggered
        vm.cancelConfirmation()
        XCTAssertNil(vm.pendingConfirmation)

        // Confirmed execution triggers routine (and survives dialog dismissal race)
        await vm.confirmPendingAction(runPending)
        XCTAssertNil(vm.actionErrorMessage)
        XCTAssertEqual(
            vm.snapshot?.routines.first(where: { $0.id == "rtn-ci-digest" })?.lastOutcomeLabel,
            "Triggered manually · Running"
        )

        // Requesting Run Now on a paused routine fails closed without staging confirmation
        vm.requestTriggerRoutineNowConfirmation(routineID: "rtn-device-soak")
        XCTAssertNil(vm.pendingConfirmation)
        XCTAssertTrue(vm.actionErrorMessage?.contains("Resume") == true)

        // Draining an active running agent stages confirmation and supports one-tap Resume reverse state
        vm.requestDrainAgentConfirmation(agentID: "bot-goat-lead")
        let drainPending = try XCTUnwrap(vm.pendingConfirmation)
        guard case .drainAgent(let agentID, _, _, _) = drainPending else {
            XCTFail("Expected .drainAgent confirmation, got \(drainPending)")
            return
        }
        XCTAssertEqual(agentID, "bot-goat-lead")
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .running
        )

        vm.cancelConfirmation()
        await vm.confirmPendingAction(drainPending)
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .paused
        )

        // Reverse state: resume restores .running
        await vm.toggleAgentPaused(agentID: "bot-goat-lead")
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .running
        )
    }

    // MARK: - P1: PHIL-02 / PHIL-07 State Invariants

    func testPHILSilentDefaultAndOverviewMetricsInvariants() {
        // PHIL-02: Normal states stay silent; only exception states surface status indicators
        let machines = PreviewMachinesService.defaultSnapshot
        XCTAssertFalse(machines.hosts[0].showsExceptionStatusBadge) // .online
        XCTAssertTrue(machines.hosts[2].showsExceptionStatusBadge)  // .degraded
        XCTAssertTrue(machines.hosts[3].showsExceptionStatusBadge)  // .offline

        // PHIL-07: Overview metrics available before machine list
        XCTAssertEqual(machines.onlineCount, 2)
        XCTAssertEqual(machines.directRouteCount, 3)
        XCTAssertEqual(machines.attentionCount, 2) // 1 degraded + 1 offline

        let fleet = PreviewFleetControlService.defaultSnapshot
        XCTAssertFalse(fleet.agents[0].showsExceptionStatusBadge)   // .running
        XCTAssertTrue(fleet.agents[1].showsExceptionStatusBadge)    // .needsAttention
        XCTAssertTrue(fleet.agents[2].showsExceptionStatusBadge)    // .paused
        XCTAssertFalse(fleet.routines[0].showsExceptionStatusBadge) // .active
        XCTAssertTrue(fleet.routines[2].showsExceptionStatusBadge)  // .paused

        XCTAssertFalse(DiagnosticsHealthLevel.healthy.showsExceptionBadge)
        XCTAssertTrue(DiagnosticsHealthLevel.degraded.showsExceptionBadge)
        XCTAssertTrue(DiagnosticsHealthLevel.critical.showsExceptionBadge)
    }

    // MARK: - P1: Stale Route Container Identity & PreviewService Thread Safety

    func testM4CServiceContainerIdentityKeyTracksServiceAndIdentityChangesWithoutSpuriousResets() {
        let sharedSettings = PreviewSettingsService()
        let sharedMachines = PreviewMachinesService()
        let sharedFleet = PreviewFleetControlService()
        let sharedNotifications = PreviewNotificationsService()
        let sharedDiagnostics = PreviewDiagnosticsService()
        let authA = FailClosedBiometricAuthorizer()

        let container1 = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: authA,
            identity: .preview
        )
        let container1Copy = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: authA,
            identity: .preview
        )

        // Same service instances & identity -> identical key (preserves @State across SwiftUI body re-renders)
        for route in M4CRoute.allCases {
            XCTAssertEqual(
                container1.serviceIdentityKey(for: route),
                container1Copy.serviceIdentityKey(for: route)
            )
        }

        // Swapping to different service instances or unconfigured container -> distinct key (prevents stale @State!)
        let container2 = M4CServiceContainer.preview(identity: .preview)
        let unconfigured = M4CServiceContainer.unconfigured(identity: .preview)
        let differentIdentity = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: authA,
            identity: .productionCutover
        )

        for route in M4CRoute.allCases {
            XCTAssertNotEqual(
                container1.serviceIdentityKey(for: route),
                container2.serviceIdentityKey(for: route),
                "New service instance for \(route) must invalidate stale route container state"
            )
            XCTAssertNotEqual(
                container1.serviceIdentityKey(for: route),
                unconfigured.serviceIdentityKey(for: route),
                "Transition between unconfigured and live service for \(route) must invalidate stale route container state"
            )
        }
        XCTAssertNotEqual(
            container1.serviceIdentityKey(for: .diagnostics),
            differentIdentity.serviceIdentityKey(for: .diagnostics),
            "Identity change must invalidate Diagnostics route container"
        )
    }

    func testPreviewServicesSynchronizeForcedErrorUnderConcurrentAccess() async {
        let settings = PreviewSettingsService()
        let machines = PreviewMachinesService()
        let fleet = PreviewFleetControlService()
        let notifications = PreviewNotificationsService()
        let diagnostics = PreviewDiagnosticsService()

        await withTaskGroup(of: Void.self) { group in
            for i in 0..<40 {
                group.addTask {
                    let err: M4CServiceError? = (i % 2 == 0) ? .offline(message: "offline-\(i)") : nil
                    settings.forcedError = err
                    machines.forcedError = err
                    fleet.forcedError = err
                    notifications.forcedError = err
                    diagnostics.forcedError = err
                    _ = try? await settings.loadSettings()
                    _ = try? await machines.loadMachines()
                    _ = try? await fleet.loadFleetSnapshot()
                    _ = try? await notifications.loadNotifications()
                    _ = try? await diagnostics.loadDiagnostics(identity: .preview)
                }
            }
        }

        settings.forcedError = nil
        machines.forcedError = nil
        fleet.forcedError = nil
        notifications.forcedError = nil
        diagnostics.forcedError = nil

        let loadedSettings = try? await settings.loadSettings()
        XCTAssertNotNil(loadedSettings)
    }
}
