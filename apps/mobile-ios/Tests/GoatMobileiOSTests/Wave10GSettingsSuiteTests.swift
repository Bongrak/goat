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

        // Default form cannot submit
        XCTAssertFalse(vm.deletionForm.canSubmit(profile: initialProfile))
        let blocked = await vm.submitAccountDeletion()
        XCTAssertFalse(blocked)
        XCTAssertTrue(vm.snapshot?.account.isSignedIn == true)
        XCTAssertNotNil(vm.actionErrorMessage)

        // Wrong email blocks submission
        vm.deletionForm.acknowledged = true
        vm.deletionForm.typedEmail = "wrong@goat.dev"
        vm.deletionForm.typedPhrase = AccountDeletionFormState.requiredPhrase
        XCTAssertFalse(vm.deletionForm.canSubmit(profile: initialProfile))

        // Lowercase phrase blocks submission (must be exact)
        vm.deletionForm.typedEmail = "JUN@GOAT.DEV"
        vm.deletionForm.typedPhrase = "delete my account"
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

        // Cancel leaves state intact
        vm.cancelConfirmation()
        XCTAssertNil(vm.pendingConfirmation)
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

        await vm.executeConfirmedAction(.clearEnvironmentCache(environmentID: "env-mbp-hub", label: "MacBook Pro (Hub)"))
        XCTAssertEqual(vm.snapshot?.environmentCaches.first(where: { $0.id == "env-mbp-hub" })?.totalBytes, 0)
        XCTAssertGreaterThan(vm.snapshot?.totalVolatileCacheBytes ?? 0, 0)

        await vm.executeConfirmedAction(.clearAllClientCaches)
        XCTAssertEqual(vm.snapshot?.totalVolatileCacheBytes, 0)
        XCTAssertEqual(vm.snapshot?.preservedCredentialsCount, initialCredentials)
    }

    func testSignOutAndSignBackInAndSessionRevoke() async {
        let vm = SettingsSuiteViewModel(service: PreviewSettingsSuiteService())
        await vm.load()

        let initialSessions = vm.snapshot?.account.activeSessions.count ?? 0
        await vm.executeConfirmedAction(.revokeWebSession(sessionID: "sess-web-3", deviceLabel: "Safari on iPad"))
        XCTAssertEqual(vm.snapshot?.account.activeSessions.count, initialSessions - 1)

        await vm.executeConfirmedAction(.signOut(email: "jun@goat.dev"))
        XCTAssertEqual(vm.snapshot?.account.isSignedIn, false)

        await vm.signBackInAccount()
        XCTAssertEqual(vm.snapshot?.account.isSignedIn, true)
    }

    // MARK: - Fail-Closed Safety & Preserving Settings State on Errors

    func testUnconfiguredServiceFailsClosed() async {
        let vm = SettingsSuiteViewModel(service: UnconfiguredSettingsSuiteService())
        await vm.load()
        guard case .failed(let message) = vm.loadState else {
            return XCTFail("Expected fail-closed .failed state")
        }
        XCTAssertTrue(message.contains("loadSnapshot"))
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

    func testProvidersChannelsConnectorsScheduledTasksAndMemoryV2Menus() async {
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
        await vm.executeConfirmedAction(.disconnectChannel(platform: .telegram, workspaceLabel: "@goat_ops_bot"))
        XCTAssertEqual(vm.snapshot?.channels.first(where: { $0.id == .telegram })?.isConnected, false)

        // Connectors & Draft-to-Send approval
        await vm.setConnectorAccess(connectorID: "conn-figma", level: .askEveryTime)
        XCTAssertEqual(vm.snapshot?.connectors.first(where: { $0.id == "conn-figma" })?.accessLevel, .askEveryTime)
        await vm.resolveToolApproval(approvalID: "appr-draft-1", approved: true)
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

        // Navigation & Server Controls
        await vm.setProjectGrouping(.byFolder)
        XCTAssertEqual(vm.snapshot?.projectGrouping, .byFolder)
        await vm.updateServerControls(
            workspaceMode: .local,
            runtimeMode: .workspaceWrite,
            autoPull: false,
            includeCoAuthors: true,
            streamingMode: .settledBlocks,
            remoteLiveAccess: true
        )
        XCTAssertEqual(vm.snapshot?.remoteLiveAccessEnabled, true)
        XCTAssertEqual(vm.snapshot?.hubValueSummary(for: .serverControls), "Live access on")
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
