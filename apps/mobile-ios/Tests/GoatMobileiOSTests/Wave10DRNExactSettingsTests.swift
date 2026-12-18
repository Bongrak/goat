import Foundation
import SwiftUI
import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
import ImageIO
import UniformTypeIdentifiers
#endif
@testable import GoatMobileiOSCore

final class Wave10DRNExactSettingsTests: XCTestCase {
    // MARK: - RN-Exact Palette & WCAG 2.2 AA Contrast Verification

    func testRNInsetGroupedPaletteMatchesExactHexTokensInLightAndDark() {
        let light = RNInsetGroupedPalette.resolved(for: .light)
        XCTAssertEqual(light.sheetFloor.hexString, "#F1F2F4")
        XCTAssertEqual(light.groupedSection.hexString, "#FDFDFE")
        XCTAssertEqual(light.foreground.hexString, "#15171B")
        XCTAssertEqual(light.foregroundMuted.hexString, "#555E6B")
        XCTAssertEqual(light.healthyInk.hexString, "#0F6D43")
        XCTAssertNotEqual(light.healthyInk.hexString, "#43946C")

        let dark = RNInsetGroupedPalette.resolved(for: .dark)
        XCTAssertEqual(dark.sheetFloor.hexString, "#0B0B0D")
        XCTAssertEqual(dark.groupedSection.hexString, "#24262C")
        XCTAssertEqual(dark.foreground.hexString, "#F1F2F5")
        XCTAssertEqual(dark.foregroundMuted.hexString, "#9BA3B3")
        XCTAssertEqual(dark.healthyInk.hexString, "#6EE7B7")
    }

    func testAllSettingsAndDiagnosticsInksMeetWCAGAAFourPointFiveToOne() {
        let legacyFailingGreen = GoatHexColor(hex: 0x43946C)
        XCTAssertLessThan(
            legacyFailingGreen.contrastRatio(against: RNInsetGroupedPalette.light.groupedSection),
            4.5,
            "Legacy #43946C fails WCAG AA and must never be used on light grouped surfaces."
        )

        for (label, palette) in [("Light", RNInsetGroupedPalette.light), ("Dark", RNInsetGroupedPalette.dark)] {
            let surfaces = [
                ("sheetFloor", palette.sheetFloor),
                ("groupedSection", palette.groupedSection),
            ]
            let inks = [
                ("foreground", palette.foreground),
                ("foregroundSecondary", palette.foregroundSecondary),
                ("foregroundMuted", palette.foregroundMuted),
                ("icon", palette.icon),
                ("iconMuted", palette.iconMuted),
                ("healthyInk", palette.healthyInk),
                ("warningInk", palette.warningInk),
                ("dangerInk", palette.dangerInk),
            ]
            for (surfaceName, surface) in surfaces {
                for (inkName, ink) in inks {
                    let ratio = ink.contrastRatio(against: surface)
                    XCTAssertGreaterThanOrEqual(
                        ratio,
                        4.5,
                        "\(label) \(inkName) (\(ink.hexString)) on \(surfaceName) (\(surface.hexString)) contrast \(ratio) < 4.5:1"
                    )
                }
            }

            let primaryRatio = palette.primaryForeground.contrastRatio(against: palette.primary)
            XCTAssertGreaterThanOrEqual(primaryRatio, 4.5, "\(label) primaryForeground on primary must pass WCAG AA")
        }
    }

    // MARK: - RN-Exact Inset-Grouped Geometry Metrics

    func testRNInsetGroupedMetricsMatchIOSParitySpec() {
        XCTAssertEqual(RNInsetGroupedMetrics.sectionCornerRadius, 24)
        XCTAssertEqual(RNInsetGroupedMetrics.sectionHeaderHorizontalPadding, 20)
        XCTAssertEqual(RNInsetGroupedMetrics.sectionHorizontalInset, 16)
        XCTAssertGreaterThanOrEqual(RNInsetGroupedMetrics.rowMinHeight, 48)
        XCTAssertEqual(RNInsetGroupedMetrics.sectionHeaderFontSize, 13)
        XCTAssertEqual(RNInsetGroupedMetrics.rowTitleFontSize, 16)
        XCTAssertEqual(RNInsetGroupedMetrics.rowSubtitleFontSize, 14)
        XCTAssertGreaterThanOrEqual(RNInsetGroupedMetrics.monoLogFontSize, 12)
        XCTAssertEqual(RNInsetGroupedMetrics.headerActionDiameter, 38)
        XCTAssertEqual(RNInsetGroupedMetrics.headerActionDiameter, GoatTokens.Layout.headerActionButtonSize)
        XCTAssertGreaterThanOrEqual(RNInsetGroupedMetrics.keyValueMinGap, 20)
        XCTAssertEqual(RNInsetGroupedMetrics.hairlineHeight, 0.5)
    }

    // MARK: - Diagnostics User-Facing Copy Sanitizer (Zero Leaked Milestone IDs)

    func testDiagnosticsDisplayCopyStripsInternalMilestoneIDsWithoutCorruptingUserCopy() {
        let leakedCoreError = GoatCoreError.coreBindingNotAttached(operation: "loadDiagnostics").localizedDescription
        let sanitizedCoreError = DiagnosticsDisplayCopy.sanitizeUserFacingText(leakedCoreError)
        XCTAssertFalse(sanitizedCoreError.contains("M1-INT"))
        XCTAssertFalse(sanitizedCoreError.contains("M2-A"))
        XCTAssertTrue(sanitizedCoreError.contains("Connect the native core bridge"))

        let leakedCutover = DiagnosticsDisplayCopy.sanitizeUserFacingText("M1-INT: Completed (Protected Data Ready)")
        XCTAssertEqual(leakedCutover, "Completed (Protected Data Ready)")
        XCTAssertFalse(leakedCutover.contains("M1-INT"))

        let leakedLog = DiagnosticsDisplayCopy.sanitizeUserFacingText("M3-INT / M4-C route probe ok [REDACTED]")
        XCTAssertFalse(leakedLog.contains("M3-INT"))
        XCTAssertFalse(leakedLog.contains("M4-C"))
        XCTAssertTrue(leakedLog.contains("[REDACTED]"))

        // C-Gate R1 P2 edge cases: M1-H1, Korean particle boundary, parenthesized milestone, filename, and call() preservation
        let leakedH1 = DiagnosticsDisplayCopy.sanitizeUserFacingText("M1-H1: Hot shell ready")
        XCTAssertEqual(leakedH1, "Hot shell ready")
        XCTAssertFalse(leakedH1.contains("M1-H1"))

        let leakedKorean = DiagnosticsDisplayCopy.sanitizeUserFacingText("M1-INT에서 연결 실패")
        XCTAssertFalse(leakedKorean.contains("M1-INT"))
        XCTAssertTrue(leakedKorean.contains("연결 실패"))

        let leakedFilename = DiagnosticsDisplayCopy.sanitizeUserFacingText("goat2-M1-INT-diagnostics.txt")
        XCTAssertEqual(leakedFilename, "goat2-diagnostics.txt")
        XCTAssertFalse(leakedFilename.contains("M1-INT"))

        let parenthesized = DiagnosticsDisplayCopy.sanitizeUserFacingText("v2.0.0 (M1-INT)")
        XCTAssertEqual(parenthesized, "v2.0.0")

        // Legitimate empty parentheses without a milestone must NEVER be stripped
        XCTAssertEqual(
            DiagnosticsDisplayCopy.sanitizeUserFacingText("call() returned ok"),
            "call() returned ok"
        )

        // Clean user-facing diagnostics text stays completely untouched
        XCTAssertEqual(
            DiagnosticsDisplayCopy.sanitizeUserFacingText("Completed (Protected Data Ready)"),
            "Completed (Protected Data Ready)"
        )
        XCTAssertEqual(
            DiagnosticsDisplayCopy.sanitizeUserFacingText("WAL quiesced cleanly (0 leaks)"),
            "WAL quiesced cleanly (0 leaks)"
        )
    }

    // MARK: - Public API Compatibility Across All Settings & Diagnostics Views

    @MainActor
    func testSettingsAndDiagnosticsPublicInitializersRemainSourceCompatible() async {
        let settingsVM = SettingsViewModel(service: PreviewSettingsService())
        await settingsVM.load()
        let settingsSnapshot = try! XCTUnwrap(settingsVM.snapshot)

        _ = SettingsScreenView(viewModel: settingsVM, onNavigateBack: {}, onAppearanceApplied: { _ in })
        _ = SettingsAppearanceCard(selected: settingsSnapshot.appearance, onSelect: { _ in })
        _ = SettingsNotificationPrefsCard(
            snapshot: settingsSnapshot,
            onTogglePush: { _ in },
            onToggleQuietHours: { _ in },
            onSelectPrivacy: { _ in }
        )
        _ = SettingsPrivacySecurityCard(
            snapshot: settingsSnapshot,
            isBusy: false,
            onToggleAgentCursor: { _ in },
            onToggleBiometricLock: { _ in },
            onToggleProtectedApp: { _ in }
        )
        _ = SettingsAccountCard(
            account: settingsSnapshot.account,
            isBusy: false,
            onRequestSignOut: {},
            onSignBackIn: {}
        )
        // Exact 5-parameter SettingsToggleRow initializer reference must remain 100% Swift 6 source-compatible
        let fiveArgToggleInit: (String, String, Bool, Bool, @escaping (Bool) -> Void) -> SettingsToggleRow =
            SettingsToggleRow.init(title:subtitle:isOn:isDisabled:onToggle:)
        _ = fiveArgToggleInit("Test", "Subtitle", true, false, { _ in })
        _ = SettingsToggleRow(title: "Test", subtitle: "Subtitle", isOn: true, onToggle: { _ in })
        _ = SettingsToggleRow(title: "Test", subtitle: "Subtitle", isOn: true, isDisabled: true, onToggle: { _ in })
        _ = SettingsToggleRow(title: "Test", subtitle: "Subtitle", isOn: true, systemImage: "bell.badge", onToggle: { _ in })

        let diagnosticsVM = DiagnosticsViewModel(service: PreviewDiagnosticsService(), identity: .preview)
        await diagnosticsVM.load()
        let diagnosticsSnapshot = try! XCTUnwrap(diagnosticsVM.snapshot)

        _ = DiagnosticsScreenView(viewModel: diagnosticsVM, onNavigateBack: {}, onExportReady: { _ in })
        _ = DiagnosticsRuntimeCardView(snapshot: diagnosticsSnapshot)
        _ = DiagnosticsCacheHealthCardView(storage: diagnosticsSnapshot.storage, isBusy: false, onRequestClearCache: {})
        _ = DiagnosticsExportCardView(
            logs: diagnosticsSnapshot.recentLogs,
            lastExport: nil,
            isBusy: false,
            onCopyBundle: {},
            onExportBundle: {}
        )
    }

    // MARK: - 2x Light & Dark ImageRenderer Visual Proof & Pixel Floor Verification

    #if canImport(CoreGraphics)
    @MainActor
    func testRender2xLightAndDarkSettingsAndDiagnosticsProofImages() async throws {
        let settingsVM = SettingsViewModel(service: PreviewSettingsService())
        await settingsVM.load()
        let settingsSnapshot = try XCTUnwrap(settingsVM.snapshot)

        let diagnosticsVM = DiagnosticsViewModel(service: PreviewDiagnosticsService(), identity: .preview)
        await diagnosticsVM.load()
        let diagnosticsSnapshot = try XCTUnwrap(diagnosticsVM.snapshot)

        let snapshotDir = ProcessInfo.processInfo.environment["GOAT_WAVE10D_SNAPSHOT_DIR"]

        let settingsScreen = SettingsScreenView(viewModel: settingsVM, onNavigateBack: {})
        let diagnosticsScreen = DiagnosticsScreenView(viewModel: diagnosticsVM, onNavigateBack: {})

        struct SnapshotHarness<Content: View>: View {
            let palette: GoatColorPalette
            let scheme: ColorScheme
            let width: CGFloat
            let content: Content

            var body: some View {
                content
                    .frame(width: width, alignment: .top)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.goatPalette, palette)
                    .environment(\.colorScheme, scheme)
            }
        }

        let specs: [(name: String, palette: GoatColorPalette, scheme: ColorScheme, width: CGFloat, view: AnyView)] = [
            (
                "settings-light@2x.png",
                .light,
                .light,
                390,
                AnyView(SnapshotHarness(palette: .light, scheme: .light, width: 390, content: settingsScreen.snapshotRenderableView(for: settingsSnapshot, palette: .light)))
            ),
            (
                "settings-dark@2x.png",
                .dark,
                .dark,
                390,
                AnyView(SnapshotHarness(palette: .dark, scheme: .dark, width: 390, content: settingsScreen.snapshotRenderableView(for: settingsSnapshot, palette: .dark)))
            ),
            (
                "diagnostics-light@2x.png",
                .light,
                .light,
                390,
                AnyView(SnapshotHarness(palette: .light, scheme: .light, width: 390, content: diagnosticsScreen.snapshotRenderableView(for: diagnosticsSnapshot, palette: .light)))
            ),
            (
                "diagnostics-dark@2x.png",
                .dark,
                .dark,
                390,
                AnyView(SnapshotHarness(palette: .dark, scheme: .dark, width: 390, content: diagnosticsScreen.snapshotRenderableView(for: diagnosticsSnapshot, palette: .dark)))
            ),
        ]

        for spec in specs {
            let renderer = ImageRenderer(content: spec.view)
            renderer.scale = 2.0
            renderer.isOpaque = true

            let cgImage = try XCTUnwrap(renderer.cgImage, "Failed to render \(spec.name)")
            XCTAssertEqual(cgImage.width, Int(spec.width * 2), "Expected 2x width for \(spec.name)")
            XCTAssertGreaterThan(cgImage.height, 1400, "Expected full vertical height for \(spec.name)")

            // Verify outer margin pixel matches the RN-exact sheet floor (#F1F2F4 Light / #0B0B0D Dark)
            let expectedPalette = RNInsetGroupedPalette.resolved(for: spec.palette)
            let expectedFloor = expectedPalette.sheetFloor
            let sampledFloor = try XCTUnwrap(sampleRGBPixel(from: cgImage, x: 4, y: 240))
            XCTAssertLessThanOrEqual(
                abs(Int(sampledFloor.r) - Int(expectedFloor.red)),
                4,
                "\(spec.name) sheet floor R channel mismatch: got \(sampledFloor.r), expected \(expectedFloor.red)"
            )
            XCTAssertLessThanOrEqual(
                abs(Int(sampledFloor.g) - Int(expectedFloor.green)),
                4,
                "\(spec.name) sheet floor G channel mismatch: got \(sampledFloor.g), expected \(expectedFloor.green)"
            )
            XCTAssertLessThanOrEqual(
                abs(Int(sampledFloor.b) - Int(expectedFloor.blue)),
                4,
                "\(spec.name) sheet floor B channel mismatch: got \(sampledFloor.b), expected \(expectedFloor.blue)"
            )

            // Verify an interior card margin pixel matches the RN-exact grouped section (#FDFDFE Light / #24262C Dark)
            let expectedCard = expectedPalette.groupedSection
            let sampledCard = try XCTUnwrap(sampleRGBPixel(from: cgImage, x: 390, y: 210))
            XCTAssertLessThanOrEqual(
                abs(Int(sampledCard.r) - Int(expectedCard.red)),
                4,
                "\(spec.name) grouped section R channel mismatch: got \(sampledCard.r), expected \(expectedCard.red)"
            )
            XCTAssertLessThanOrEqual(
                abs(Int(sampledCard.g) - Int(expectedCard.green)),
                4,
                "\(spec.name) grouped section G channel mismatch: got \(sampledCard.g), expected \(expectedCard.green)"
            )
            XCTAssertLessThanOrEqual(
                abs(Int(sampledCard.b) - Int(expectedCard.blue)),
                4,
                "\(spec.name) grouped section B channel mismatch: got \(sampledCard.b), expected \(expectedCard.blue)"
            )

            // Verify rendered image contains actual foreground ink/control pixels (not just flat background fills)
            let foregroundInkPixels = countNonBackgroundPixels(
                in: cgImage,
                floor: expectedFloor,
                card: expectedCard
            )
            XCTAssertGreaterThan(
                foregroundInkPixels,
                1000,
                "\(spec.name) rendered too few foreground ink/control pixels (\(foregroundInkPixels))"
            )

            if let snapshotDir, !snapshotDir.isEmpty {
                try writePNG(cgImage: cgImage, directory: snapshotDir, filename: spec.name)
            }
        }
    }

    @MainActor
    func testDiagnosticsRowsStackCleanlyAtAccessibilityDynamicTypeWithoutOverflow() async throws {
        let diagnosticsVM = DiagnosticsViewModel(service: PreviewDiagnosticsService(), identity: .preview)
        await diagnosticsVM.load()
        let snapshot = try XCTUnwrap(diagnosticsVM.snapshot)

        let stackedView = VStack(spacing: RNInsetGroupedMetrics.sectionSpacing) {
            DiagnosticsRuntimeCardView(snapshot: snapshot)
            DiagnosticsCacheHealthCardView(storage: snapshot.storage, isBusy: false, onRequestClearCache: {})
        }
        .padding(.vertical, 16)
        .frame(width: 390, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .background(RNInsetGroupedPalette.light.sheetFloor.color)
        .environment(\.goatPalette, .light)
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .accessibility4)

        let renderer = ImageRenderer(content: stackedView)
        renderer.scale = 2.0
        renderer.isOpaque = true

        let cgImage = try XCTUnwrap(renderer.cgImage, "Failed rendering AX4 diagnostics")
        XCTAssertEqual(cgImage.width, 780, "Accessibility Diagnostics rows must never overflow 390pt (780px @2x)")
        XCTAssertLessThan(
            cgImage.height,
            4000,
            "Accessibility Diagnostics rows should stack cleanly instead of squeezing into narrow single-word columns"
        )
    }

    private func countNonBackgroundPixels(
        in image: CGImage,
        floor: GoatHexColor,
        card: GoatHexColor
    ) -> Int {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return 0
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var count = 0
        // Stride by 4 pixels in X and Y for fast deterministic coverage across the entire bitmap
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                let offset = y * bytesPerRow + x * 4
                let r = Int(buffer[offset])
                let g = Int(buffer[offset + 1])
                let b = Int(buffer[offset + 2])
                let matchesFloor = abs(r - Int(floor.red)) <= 6
                    && abs(g - Int(floor.green)) <= 6
                    && abs(b - Int(floor.blue)) <= 6
                let matchesCard = abs(r - Int(card.red)) <= 6
                    && abs(g - Int(card.green)) <= 6
                    && abs(b - Int(card.blue)) <= 6
                if !matchesFloor && !matchesCard {
                    count += 1
                }
            }
        }
        return count
    }

    private func sampleRGBPixel(from image: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8)? {
        guard x >= 0, y >= 0, x < image.width, y < image.height else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.draw(
            image,
            in: CGRect(x: -CGFloat(x), y: -CGFloat(image.height - 1 - y), width: CGFloat(image.width), height: CGFloat(image.height))
        )
        return (pixel[0], pixel[1], pixel[2])
    }

    private func writePNG(cgImage: CGImage, directory: String, filename: String) throws {
        #if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
        let dirURL = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let fileURL = dirURL.appendingPathComponent(filename)
        guard let destination = CGImageDestinationCreateWithURL(
            fileURL as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            XCTFail("Could not create PNG destination at \(fileURL.path)")
            return
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination), "Failed writing PNG \(fileURL.path)")
        #endif
    }
    #endif
}
