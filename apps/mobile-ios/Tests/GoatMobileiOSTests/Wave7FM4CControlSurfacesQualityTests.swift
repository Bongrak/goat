import Foundation
import XCTest
@testable import GoatMobileiOSCore

private struct Wave7FStubBiometricAuthorizer: BiometricApprovalAuthorizer {
    let outcome: BiometricAuthorizationOutcome
    func authorizeApproval(reason: String) async -> BiometricAuthorizationOutcome { outcome }
}

private struct ClosureBackedBiometricAuthorizer: BiometricApprovalAuthorizer {
    let handler: @Sendable (String) async -> BiometricAuthorizationOutcome
    func authorizeApproval(reason: String) async -> BiometricAuthorizationOutcome {
        await handler(reason)
    }
}

private final class BoxedAuthPolicy: @unchecked Sendable {
    let outcome: BiometricAuthorizationOutcome
    init(outcome: BiometricAuthorizationOutcome) { self.outcome = outcome }
}

private struct ReferenceWrappingBiometricAuthorizer: BiometricApprovalAuthorizer {
    let policy: BoxedAuthPolicy
    func authorizeApproval(reason: String) async -> BiometricAuthorizationOutcome {
        policy.outcome
    }
}

private struct ExplicitIdentityClosureAuthorizer: BiometricApprovalAuthorizer, M4CRouteIdentityProviding {
    let m4cRouteIdentity: String
    let handler: @Sendable (String) async -> BiometricAuthorizationOutcome
    func authorizeApproval(reason: String) async -> BiometricAuthorizationOutcome {
        await handler(reason)
    }
}

/// Controllable Settings service allowing deterministic out-of-order response interleaving in tests.
private final class InterleavedSettingsService: SettingsServiceProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var snapshot: SettingsSnapshot
    private var appearanceContinuation: CheckedContinuation<SettingsSnapshot, any Error>?
    private var appearanceStartedContinuation: CheckedContinuation<Void, Never>?
    private var loadContinuation: CheckedContinuation<SettingsSnapshot, any Error>?
    private var loadStartedContinuation: CheckedContinuation<Void, Never>?
    private var delayNextLoad: Bool = false

    init(snapshot: SettingsSnapshot = PreviewSettingsService.defaultSnapshot) {
        self.snapshot = snapshot
    }

    func armDelayedLoad() {
        lock.withLock { delayNextLoad = true }
    }

    func waitForLoadToStart() async {
        await withCheckedContinuation { continuation in
            lock.withLock {
                if loadContinuation != nil {
                    continuation.resume()
                } else {
                    loadStartedContinuation = continuation
                }
            }
        }
    }

    func completeLoad(with staleSnapshot: SettingsSnapshot) {
        let cont = lock.withLock { () -> CheckedContinuation<SettingsSnapshot, any Error>? in
            let c = loadContinuation
            loadContinuation = nil
            return c
        }
        cont?.resume(returning: staleSnapshot)
    }

    func waitForAppearanceCallToStart() async {
        await withCheckedContinuation { continuation in
            lock.withLock {
                if appearanceContinuation != nil {
                    continuation.resume()
                } else {
                    appearanceStartedContinuation = continuation
                }
            }
        }
    }

    func completeAppearance(with staleSnapshot: SettingsSnapshot) {
        let cont = lock.withLock { () -> CheckedContinuation<SettingsSnapshot, any Error>? in
            let c = appearanceContinuation
            appearanceContinuation = nil
            return c
        }
        cont?.resume(returning: staleSnapshot)
    }

    func loadSettings() async throws -> SettingsSnapshot {
        let shouldDelay = lock.withLock { () -> Bool in
            let flag = delayNextLoad
            delayNextLoad = false
            return flag
        }
        if shouldDelay {
            return try await withCheckedThrowingContinuation { continuation in
                let waiter = lock.withLock { () -> CheckedContinuation<Void, Never>? in
                    loadContinuation = continuation
                    let w = loadStartedContinuation
                    loadStartedContinuation = nil
                    return w
                }
                waiter?.resume()
            }
        }
        return lock.withLock { snapshot }
    }

    func updateAppearance(_ preference: AppearancePreference) async throws -> SettingsSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            let waiter = lock.withLock { () -> CheckedContinuation<Void, Never>? in
                appearanceContinuation = continuation
                let w = appearanceStartedContinuation
                appearanceStartedContinuation = nil
                return w
            }
            waiter?.resume()
        }
    }

    func updateNotificationPrivacy(_ mode: NotificationPrivacyMode) async throws -> SettingsSnapshot {
        lock.withLock {
            snapshot = snapshot.updating(notificationPrivacy: mode)
            return snapshot
        }
    }

    func setPushNotificationsEnabled(_ enabled: Bool) async throws -> SettingsSnapshot {
        lock.withLock {
            snapshot = snapshot.updating(pushNotificationsEnabled: enabled)
            return snapshot
        }
    }

    func setQuietHoursEnabled(_ enabled: Bool) async throws -> SettingsSnapshot {
        lock.withLock {
            snapshot = snapshot.updating(quietHoursEnabled: enabled)
            return snapshot
        }
    }

    func setShowAgentCursor(_ enabled: Bool) async throws -> SettingsSnapshot {
        lock.withLock {
            snapshot = snapshot.updating(showAgentCursor: enabled)
            return snapshot
        }
    }

    func setRequireBiometricLock(_ enabled: Bool) async throws -> SettingsSnapshot {
        lock.withLock {
            snapshot = snapshot.updating(requireBiometricLock: enabled)
            return snapshot
        }
    }

    func setProtectedAppEnabled(appID: String, isProtected: Bool) async throws -> SettingsSnapshot {
        lock.withLock {
            let updated = snapshot.protectedApps.map { app in
                app.id == appID
                    ? ProtectedAppItem(
                        id: app.id,
                        name: app.name,
                        bundleIdentifier: app.bundleIdentifier,
                        categoryLabel: app.categoryLabel,
                        isProtected: isProtected
                    )
                    : app
            }
            snapshot = snapshot.updating(protectedApps: updated)
            return snapshot
        }
    }

    func signOut() async throws -> SettingsSnapshot { lock.withLock { snapshot } }
    func signBackIn() async throws -> SettingsSnapshot { lock.withLock { snapshot } }
}

final class Wave7FM4CControlSurfacesQualityTests: XCTestCase {
    // MARK: - P0-1: DiagnosticsRedactor Secret Leak, Escaped JSON, Residual & Idempotency Coverage

    func testDiagnosticsRedactorScrubsPairCodesSignaturesKeysInJSONQueryAndText() throws {
        let rawInput = """
        {"code": "PAIR-112233", "pair_code": "PC-445566", "pairCode": "PC-778899", "sig": "sig_raw_001", "signature": "signature_raw_002", "key": "raw_key_003", "secret": "raw_sec_004", "token": "raw_tok_005", "password": "raw_pw_006", "cookie": "raw_ck_007"}
        {"pair_code": 849201, "code": 774411}
        url=https://host.goat.si/pair?pair_code=QP_111&pairCode=QP_222&code=QP_333&sig=QP_444&signature=QP_555&key=QP_666&ok=true&status_code=200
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
        // Safe non-secret parameters and status_code remain intact
        XCTAssertTrue(redacted.contains("ok=true"))
        XCTAssertTrue(redacted.contains("status_code=200"))

        // P2-1: Redaction must be strictly idempotent (repeated redaction must not corrupt markers)
        let redactedTwice = DiagnosticsRedactor.redact(redacted)
        XCTAssertEqual(redactedTwice, redacted)
        XCTAssertFalse(redactedTwice.contains("[REDACTED]]"))
    }

    func testDiagnosticsRedactorHandlesEscapedJSONStringsStructuredJSONAndIndependentResidualChecks() throws {
        // Standalone JSON payload with escaped quotes and nested objects
        let structuredJSON = #"{"outer":{"secret":"abc\"def_leaked_1","pair_code":849201,"sig":"sig\"tail_leaked_2"},"safe":"keep_me"}"#
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret(structuredJSON))
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret(#"{"code": 774411}"#))
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("pair_code=RAW_CODE_99"))
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("sig=raw_signature_99"))

        let scrubbedJSON = try DiagnosticsRedactor.safeRedactedExport(structuredJSON)
        XCTAssertFalse(scrubbedJSON.contains("abc"))
        XCTAssertFalse(scrubbedJSON.contains("def_leaked_1"))
        XCTAssertFalse(scrubbedJSON.contains("849201"))
        XCTAssertFalse(scrubbedJSON.contains("tail_leaked_2"))
        XCTAssertTrue(scrubbedJSON.contains("keep_me"))
        XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(scrubbedJSON))
        XCTAssertEqual(DiagnosticsRedactor.redact(scrubbedJSON), scrubbedJSON)

        // Mixed log line containing embedded escaped JSON string + benign HTTP status code
        let embeddedLine = #"event payload={"secret":"first\"second_leaked","token":"tok\"tail_leaked"} HTTP status code: 404 status_code=200"#
        let scrubbedLine = try DiagnosticsRedactor.safeRedactedExport(embeddedLine)
        XCTAssertFalse(scrubbedLine.contains("second_leaked"))
        XCTAssertFalse(scrubbedLine.contains("tail_leaked"))
        XCTAssertTrue(scrubbedLine.contains("HTTP status code: 404"))
        XCTAssertTrue(scrubbedLine.contains("status_code=200"))
        XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(scrubbedLine))
        XCTAssertEqual(DiagnosticsRedactor.redact(scrubbedLine), scrubbedLine)

        // JSON with non-sensitive keys whose decoded string leaves contain URL userinfo / auth headers
        let leafJSON = #"{"url":"https://leaf_secret_token@relay.goat.si/ws","note":"Authorization: Token leaf_tok_99","safe":"ok"}"#
        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret(leafJSON))
        let scrubbedLeafJSON = try DiagnosticsRedactor.safeRedactedExport(leafJSON)
        XCTAssertFalse(scrubbedLeafJSON.contains("leaf_secret_token"))
        XCTAssertFalse(scrubbedLeafJSON.contains("leaf_tok_99"))
        XCTAssertTrue(scrubbedLeafJSON.contains("https://[REDACTED]@relay.goat.si/ws"))
        XCTAssertFalse(DiagnosticsRedactor.containsResidualSecret(scrubbedLeafJSON))
        XCTAssertEqual(DiagnosticsRedactor.redact(scrubbedLeafJSON), scrubbedLeafJSON)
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
        XCTAssertEqual(DiagnosticsRedactor.redact(redacted), redacted)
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
        XCTAssertEqual(DiagnosticsRedactor.redact(redacted), redacted)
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

        let failedRedaction = DiagnosticsRedactor.redact(rawSecret, using: [brokenRule])
        XCTAssertEqual(failedRedaction, DiagnosticsRedactor.failClosedRedactionMarker)
        XCTAssertFalse(failedRedaction.contains("super_secret_raw_token_12345"))

        XCTAssertTrue(DiagnosticsRedactor.containsResidualSecret("clean text", using: [brokenResidual]))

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

    // MARK: - P0-3 & P0-4: Single-Use Confirmation Invalidation + Biometric Gate for Protected Apps

    @MainActor
    func testUnshieldingProtectedAppRequiresSingleUseConfirmationAndBiometricAuthorizationFailClosed() async throws {
        let service = PreviewSettingsService()
        let failClosedVM = SettingsViewModel(
            service: service,
            biometricAuthorizer: FailClosedBiometricAuthorizer()
        )
        await failClosedVM.load()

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

        // P0-3: Cancelling confirmation MUST invalidate the captured confirmation value
        failClosedVM.cancelConfirmation()
        XCTAssertNil(failClosedVM.pendingConfirmation)
        await failClosedVM.confirmPendingAction(pending)
        XCTAssertEqual(
            failClosedVM.snapshot?.protectedApps.first(where: { $0.id == "app-1password" })?.isProtected,
            true
        )
        XCTAssertNil(failClosedVM.actionErrorMessage) // No-op because confirmation was cancelled

        // Re-requesting and confirming with FailClosedBiometricAuthorizer MUST FAIL CLOSED
        await failClosedVM.toggleProtectedApp(appID: "app-1password")
        let pendingAgain = try XCTUnwrap(failClosedVM.pendingConfirmation)
        await failClosedVM.confirmPendingAction(pendingAgain)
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

        // Authorized biometric succeeds via synchronous single-use claim (survives subsequent dialog dismissal)
        let authorizedVM = SettingsViewModel(
            service: service,
            biometricAuthorizer: Wave7FStubBiometricAuthorizer(outcome: .authorized)
        )
        await authorizedVM.load()
        await authorizedVM.toggleProtectedApp(appID: "app-banking")
        let claimed = try XCTUnwrap(authorizedVM.claimPendingConfirmation())
        XCTAssertNil(authorizedVM.claimPendingConfirmation()) // Single-use: second claim rejected
        authorizedVM.cancelConfirmation() // Harmless dismissal after claim
        await authorizedVM.executeClaimedConfirmation(claimed)
        XCTAssertEqual(
            authorizedVM.snapshot?.protectedApps.first(where: { $0.id == "app-banking" })?.isProtected,
            false
        )
        XCTAssertNil(authorizedVM.actionErrorMessage)

        // Reverse state: re-shielding restores protection immediately without destructive dialog
        await authorizedVM.toggleProtectedApp(appID: "app-banking")
        XCTAssertNil(authorizedVM.pendingConfirmation)
        XCTAssertEqual(
            authorizedVM.snapshot?.protectedApps.first(where: { $0.id == "app-banking" })?.isProtected,
            true
        )

        // P0-2: Re-executing the already-consumed claimed ticket MUST be rejected (strict single-use!)
        await authorizedVM.executeClaimedConfirmation(claimed)
        XCTAssertEqual(
            authorizedVM.snapshot?.protectedApps.first(where: { $0.id == "app-banking" })?.isProtected,
            true
        )
    }

    // MARK: - P0-2, P0-3, P0-4: FleetControl Run Now & Active-Agent Drain Confirmation

    @MainActor
    func testFleetRunNowAndDrainAgentRequireSingleUseConfirmationWithReverseStates() async throws {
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
        XCTAssertTrue(runPending.message.contains("cannot be cancelled"))

        // P0-3: Cancelling confirmation invalidates captured value so it cannot execute
        vm.cancelConfirmation()
        XCTAssertNil(vm.pendingConfirmation)
        await vm.confirmPendingAction(runPending)
        XCTAssertNotEqual(
            vm.snapshot?.routines.first(where: { $0.id == "rtn-ci-digest" })?.lastOutcomeLabel,
            "Triggered manually · Running"
        )

        // Re-request + synchronous single-use claim executes cleanly
        vm.requestTriggerRoutineNowConfirmation(routineID: "rtn-ci-digest")
        let claimedRun = try XCTUnwrap(vm.claimPendingConfirmation())
        XCTAssertNil(vm.claimPendingConfirmation()) // Single-use
        vm.cancelConfirmation()
        await vm.executeClaimedConfirmation(claimedRun)
        XCTAssertNil(vm.actionErrorMessage)
        XCTAssertEqual(
            vm.snapshot?.routines.first(where: { $0.id == "rtn-ci-digest" })?.lastOutcomeLabel,
            "Triggered manually · Running"
        )

        // Requesting Run Now on a paused routine fails closed without staging confirmation
        vm.requestTriggerRoutineNowConfirmation(routineID: "rtn-device-soak")
        XCTAssertNil(vm.pendingConfirmation)
        XCTAssertTrue(vm.actionErrorMessage?.contains("Resume") == true)

        // P0-2: ViewModel enforces Drain confirmation directly in toggleAgentPaused for active agents
        await vm.toggleAgentPaused(agentID: "bot-goat-lead")
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .running
        )
        let drainPending = try XCTUnwrap(vm.pendingConfirmation)
        guard case .drainAgent(let agentID, _, _, _) = drainPending else {
            XCTFail("Expected .drainAgent confirmation, got \(drainPending)")
            return
        }
        XCTAssertEqual(agentID, "bot-goat-lead")

        // Cancelled drain does not execute
        vm.cancelConfirmation()
        await vm.confirmPendingAction(drainPending)
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .running
        )

        // Confirmed drain pauses active agent; one-tap Resume restores .running
        await vm.toggleAgentPaused(agentID: "bot-goat-lead")
        let claimedDrain = try XCTUnwrap(vm.claimPendingConfirmation())
        await vm.executeClaimedConfirmation(claimedDrain)
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .paused
        )
        await vm.toggleAgentPaused(agentID: "bot-goat-lead")
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .running
        )

        // P0-2: Re-executing the already-consumed claimedDrain ticket MUST be rejected (strict single-use!)
        await vm.executeClaimedConfirmation(claimedDrain)
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-goat-lead" })?.status,
            .running
        )

        // Idle agent (0 active runs) pauses immediately without requiring Drain confirmation
        await vm.toggleAgentPaused(agentID: "bot-docs-sync")
        XCTAssertNil(vm.pendingConfirmation)
        XCTAssertEqual(
            vm.snapshot?.agents.first(where: { $0.id == "bot-docs-sync" })?.status,
            .paused
        )
    }

    // MARK: - P1-2: Out-of-Order Concurrent Settings Mutations Do Not Revert Protection State

    @MainActor
    func testDelayedSettingsPreferenceResponseDoesNotOverwriteNewerProtectedAppState() async {
        let interleaved = InterleavedSettingsService()
        let vm = SettingsViewModel(
            service: interleaved,
            biometricAuthorizer: Wave7FStubBiometricAuthorizer(outcome: .authorized)
        )
        await vm.load()
        let staleBaselineWithDark = try! XCTUnwrap(vm.snapshot).updating(appearance: .dark)
        XCTAssertEqual(vm.snapshot?.protectedAppCount, 3)

        // Start a slow appearance change (will return a stale snapshot with protectedAppCount == 3)
        let slowAppearanceTask = Task {
            await vm.updateAppearance(.dark)
        }
        await interleaved.waitForAppearanceCallToStart()

        // While appearance RPC is still in flight, shield "Messages" (protectedAppCount becomes 4)
        await vm.toggleProtectedApp(appID: "app-messages")
        XCTAssertEqual(vm.snapshot?.protectedAppCount, 4)

        // Now complete the delayed appearance RPC with the STALE snapshot (protectedAppCount == 3)
        interleaved.completeAppearance(with: staleBaselineWithDark)
        _ = await slowAppearanceTask.value

        // Both mutations must be preserved: appearance is .dark AND protectedAppCount stayed 4!
        XCTAssertEqual(vm.snapshot?.appearance, .dark)
        XCTAssertEqual(vm.snapshot?.protectedAppCount, 4)

        // P1-2: Refresh interleaved with a protection mutation must NOT drop or revert the write
        let staleBeforeRefresh = try! XCTUnwrap(vm.snapshot)
        interleaved.armDelayedLoad()
        let refreshTask = Task { await vm.load() }
        await interleaved.waitForLoadToStart()

        await vm.setQuietHoursEnabled(true)
        XCTAssertEqual(vm.snapshot?.quietHoursEnabled, true)

        interleaved.completeLoad(with: staleBeforeRefresh.updating(quietHoursEnabled: false))
        await refreshTask.value
        XCTAssertEqual(vm.snapshot?.quietHoursEnabled, true)
        XCTAssertEqual(vm.snapshot?.protectedAppCount, 4)
    }

    // MARK: - P1: PHIL-02 / PHIL-07 State Invariants

    func testPHILSilentDefaultAndOverviewMetricsInvariants() {
        let machines = PreviewMachinesService.defaultSnapshot
        XCTAssertFalse(machines.hosts[0].showsExceptionStatusBadge) // .online
        XCTAssertTrue(machines.hosts[2].showsExceptionStatusBadge)  // .degraded
        XCTAssertTrue(machines.hosts[3].showsExceptionStatusBadge)  // .offline

        XCTAssertEqual(machines.onlineCount, 2)
        XCTAssertEqual(machines.directRouteCount, 3)
        XCTAssertEqual(machines.attentionCount, 2)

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

    // MARK: - P1-1: Complete Route Container Identity Key (Services, Value Authorizers & Full AppIdentity)

    func testM4CServiceContainerIdentityKeyTracksServiceValueAuthorizerAndFullIdentityChanges() {
        let sharedSettings = PreviewSettingsService()
        let sharedMachines = PreviewMachinesService()
        let sharedFleet = PreviewFleetControlService()
        let sharedNotifications = PreviewNotificationsService()
        let sharedDiagnostics = PreviewDiagnosticsService()
        let authAuthorized = Wave7FStubBiometricAuthorizer(outcome: .authorized)
        let authDenied = Wave7FStubBiometricAuthorizer(outcome: .denied("Denied"))

        let container1 = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: authAuthorized,
            identity: .preview
        )
        let container1Copy = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: Wave7FStubBiometricAuthorizer(outcome: .authorized),
            identity: .preview
        )

        // Identical service instances & value-type authorizer config -> same key (preserves @State)
        for route in M4CRoute.allCases {
            XCTAssertEqual(
                container1.serviceIdentityKey(for: route),
                container1Copy.serviceIdentityKey(for: route)
            )
        }

        // Different value-type authorizer configuration MUST invalidate Settings route container!
        let containerDeniedAuth = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: authDenied,
            identity: .preview
        )
        XCTAssertNotEqual(
            container1.serviceIdentityKey(for: .settings),
            containerDeniedAuth.serviceIdentityKey(for: .settings),
            "Value-type authorizer with different configuration must produce distinct identity key"
        )

        // Changing urlScheme, keychainAccessGroup, or appGroupIdentifier MUST invalidate route containers!
        let identityVariants: [GoatAppIdentity] = [
            GoatAppIdentity(
                bundleIdentifier: GoatAppIdentity.preview.bundleIdentifier,
                displayName: GoatAppIdentity.preview.displayName,
                urlScheme: "goat2-custom-scheme",
                keychainAccessGroup: GoatAppIdentity.preview.keychainAccessGroup,
                appGroupIdentifier: GoatAppIdentity.preview.appGroupIdentifier,
                penChannel: GoatAppIdentity.preview.penChannel
            ),
            GoatAppIdentity(
                bundleIdentifier: GoatAppIdentity.preview.bundleIdentifier,
                displayName: GoatAppIdentity.preview.displayName,
                urlScheme: GoatAppIdentity.preview.urlScheme,
                keychainAccessGroup: "TEAM.different.keychain",
                appGroupIdentifier: GoatAppIdentity.preview.appGroupIdentifier,
                penChannel: GoatAppIdentity.preview.penChannel
            ),
            GoatAppIdentity(
                bundleIdentifier: GoatAppIdentity.preview.bundleIdentifier,
                displayName: GoatAppIdentity.preview.displayName,
                urlScheme: GoatAppIdentity.preview.urlScheme,
                keychainAccessGroup: GoatAppIdentity.preview.keychainAccessGroup,
                appGroupIdentifier: "group.different.appgroup",
                penChannel: GoatAppIdentity.preview.penChannel
            ),
        ]
        for variant in identityVariants {
            let variantContainer = M4CServiceContainer(
                settings: sharedSettings,
                machines: sharedMachines,
                fleetControl: sharedFleet,
                notifications: sharedNotifications,
                diagnostics: sharedDiagnostics,
                biometricAuthorizer: authAuthorized,
                identity: variant
            )
            XCTAssertNotEqual(
                container1.serviceIdentityKey(for: .diagnostics),
                variantContainer.serviceIdentityKey(for: .diagnostics)
            )
        }

        // Swapping class service instances or unconfigured services -> distinct key
        let container2 = M4CServiceContainer.preview(identity: .preview)
        let unconfigured = M4CServiceContainer.unconfigured(identity: .preview)
        for route in M4CRoute.allCases {
            XCTAssertNotEqual(container1.serviceIdentityKey(for: route), container2.serviceIdentityKey(for: route))
            XCTAssertNotEqual(container1.serviceIdentityKey(for: route), unconfigured.serviceIdentityKey(for: route))
        }

        // P1-1: Closure-backed value authorizers without explicit identity MUST NOT collide
        let closureA = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ClosureBackedBiometricAuthorizer { _ in .authorized },
            identity: .preview
        )
        let closureB = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ClosureBackedBiometricAuthorizer { _ in .denied("no") },
            identity: .preview
        )
        XCTAssertNotEqual(
            closureA.serviceIdentityKey(for: .settings),
            closureB.serviceIdentityKey(for: .settings)
        )

        // Closure-backed authorizers conforming to M4CRouteIdentityProviding share key when ID matches
        let explicitA1 = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ExplicitIdentityClosureAuthorizer(m4cRouteIdentity: "bio-v1") { _ in .authorized },
            identity: .preview
        )
        let explicitA2 = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ExplicitIdentityClosureAuthorizer(m4cRouteIdentity: "bio-v1") { _ in .authorized },
            identity: .preview
        )
        let explicitB = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ExplicitIdentityClosureAuthorizer(m4cRouteIdentity: "bio-v2") { _ in .denied("no") },
            identity: .preview
        )
        XCTAssertEqual(
            explicitA1.serviceIdentityKey(for: .settings),
            explicitA2.serviceIdentityKey(for: .settings)
        )
        XCTAssertNotEqual(
            explicitA1.serviceIdentityKey(for: .settings),
            explicitB.serviceIdentityKey(for: .settings)
        )

        // Exact 7-parameter M3-INT initializer reference remains 100% source-compatible
        let sevenArgInit: (
            any SettingsServiceProtocol,
            any MachinesServiceProtocol,
            any FleetControlServiceProtocol,
            any NotificationsServiceProtocol,
            any DiagnosticsServiceProtocol,
            any BiometricApprovalAuthorizer,
            GoatAppIdentity
        ) -> M4CServiceContainer = M4CServiceContainer.init(
            settings:machines:fleetControl:notifications:diagnostics:biometricAuthorizer:identity:
        )
        let builtViaOriginalInit = sevenArgInit(
            sharedSettings,
            sharedMachines,
            sharedFleet,
            sharedNotifications,
            sharedDiagnostics,
            authAuthorized,
            .preview
        )
        XCTAssertEqual(builtViaOriginalInit.identity, .preview)

        // Struct adapters wrapping different reference objects MUST produce distinct route keys;
        // wrapping the same reference object produces an equal route key.
        let policyObj1 = BoxedAuthPolicy(outcome: .unavailable("Policy 1"))
        let policyObj2 = BoxedAuthPolicy(outcome: .unavailable("Policy 2"))
        let wrapped1A = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ReferenceWrappingBiometricAuthorizer(policy: policyObj1),
            identity: .preview
        )
        let wrapped1B = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ReferenceWrappingBiometricAuthorizer(policy: policyObj1),
            identity: .preview
        )
        let wrapped2 = M4CServiceContainer(
            settings: sharedSettings,
            machines: sharedMachines,
            fleetControl: sharedFleet,
            notifications: sharedNotifications,
            diagnostics: sharedDiagnostics,
            biometricAuthorizer: ReferenceWrappingBiometricAuthorizer(policy: policyObj2),
            identity: .preview
        )
        XCTAssertEqual(
            wrapped1A.serviceIdentityKey(for: .settings),
            wrapped1B.serviceIdentityKey(for: .settings)
        )
        XCTAssertNotEqual(
            wrapped1A.serviceIdentityKey(for: .settings),
            wrapped2.serviceIdentityKey(for: .settings)
        )
    }

    // MARK: - P3-1: Strengthened Concurrent PreviewService Assertions

    func testPreviewServicesSynchronizeForcedErrorUnderConcurrentAccess() async throws {
        let settings = PreviewSettingsService()
        let machines = PreviewMachinesService()
        let fleet = PreviewFleetControlService()
        let notifications = PreviewNotificationsService()
        let diagnostics = PreviewDiagnosticsService()

        let unexpectedErrorCount = await withTaskGroup(of: Int.self) { group in
            for i in 0..<40 {
                group.addTask {
                    let err: M4CServiceError? = (i % 2 == 0) ? .offline(message: "offline-\(i)") : nil
                    settings.forcedError = err
                    machines.forcedError = err
                    fleet.forcedError = err
                    notifications.forcedError = err
                    diagnostics.forcedError = err

                    var unexpected = 0
                    func validate<T>(_ op: () async throws -> T) async {
                        do {
                            _ = try await op()
                        } catch let error as M4CServiceError {
                            if case .offline = error {} else { unexpected += 1 }
                        } catch {
                            unexpected += 1
                        }
                    }

                    await validate { try await settings.loadSettings() }
                    await validate { try await machines.loadMachines() }
                    await validate { try await fleet.loadFleetSnapshot() }
                    await validate { try await notifications.loadNotifications() }
                    await validate { try await diagnostics.loadDiagnostics(identity: .preview) }
                    return unexpected
                }
            }
            var total = 0
            for await count in group { total += count }
            return total
        }

        XCTAssertEqual(unexpectedErrorCount, 0)

        settings.forcedError = nil
        machines.forcedError = nil
        fleet.forcedError = nil
        notifications.forcedError = nil
        diagnostics.forcedError = nil

        let loadedSettings = try await settings.loadSettings()
        let loadedMachines = try await machines.loadMachines()
        let loadedFleet = try await fleet.loadFleetSnapshot()
        let loadedNotifications = try await notifications.loadNotifications()
        let loadedDiagnostics = try await diagnostics.loadDiagnostics(identity: .preview)

        XCTAssertEqual(loadedSettings.protectedApps.count, 4)
        XCTAssertEqual(loadedMachines.hosts.count, 4)
        XCTAssertEqual(loadedFleet.agents.count, 4)
        XCTAssertEqual(loadedNotifications.items.count, 4)
        XCTAssertEqual(loadedDiagnostics.recentLogs.count, 3)
    }
}
