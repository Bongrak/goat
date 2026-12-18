import Foundation
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore
#if canImport(AppKit)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Wave 10C-iOS verification suite:
/// - RN `MOBILE_COMPOSER` 1:1 capsule geometry, surface hexes, border alphas, and opaque disabled contrast (`>= 3.0:1`).
/// - 1-row compact <-> 2-row expanded layout mode transitions.
/// - Quiet bottom rail phrase (Wave 7I SVGs, silent Standard, `⚡` Fast, `∞` Persistent, icon-only mode cue).
/// - `ComposerEffortSlider` single-step AX `"nan"` regression guard.
/// - Backward compatibility with `ThreadDetailView` + opt-in 2x Light & Dark `ImageRenderer` proof.
/// - Native iOS 26 Liquid Glass capsule path, frosted `.ultraThinMaterial` fallback, and >= 5.3:1 disabled CTA contrast.
final class Wave10CRNExactComposerTests: XCTestCase {
    func testCapsuleStyleMatchesRNExactSurfacesRadiusBordersAndOpaqueContrast() {
        let light = ComposerCapsuleStyle.resolved(for: .light)
        XCTAssertFalse(light.isDark)
        XCTAssertEqual(light.cornerRadius, 27)
        XCTAssertEqual(light.surface.hexString, "#FDFDFE")
        XCTAssertGreaterThanOrEqual(light.borderOpacity, 0.72)
        XCTAssertLessThanOrEqual(light.borderOpacity, 0.85)
        XCTAssertEqual(light.sendEnabledBackground.hexString, "#15171B")
        XCTAssertEqual(light.sendEnabledForeground.hexString, "#FFFFFF")
        XCTAssertEqual(light.stopBackground.hexString, "#15171B")
        XCTAssertEqual(light.stopForeground.hexString, "#FFFFFF")

        // Opaque disabled Send CTA must clear >= 3.0:1 both for icon-on-circle and circle-on-capsule.
        XCTAssertGreaterThanOrEqual(
            light.sendDisabledForeground.contrastRatio(against: light.sendDisabledBackground),
            3.0,
            "Light disabled Send arrow must have >= 3.0:1 contrast against its circle fill"
        )
        XCTAssertGreaterThanOrEqual(
            light.sendDisabledBackground.contrastRatio(against: light.surface),
            3.0,
            "Light disabled Send circle must have >= 3.0:1 contrast against the #FDFDFE capsule"
        )
        XCTAssertNotEqual(
            light.sendDisabledBackground,
            light.sendEnabledBackground,
            "Disabled Send CTA must be tonally distinct from enabled primary CTA"
        )

        let dark = ComposerCapsuleStyle.resolved(for: .dark)
        XCTAssertTrue(dark.isDark)
        XCTAssertEqual(dark.cornerRadius, 27)
        XCTAssertEqual(dark.surface.hexString, "#2B2E35")
        XCTAssertEqual(dark.borderOpacity, 0.68, accuracy: 0.001)
        XCTAssertEqual(dark.sendEnabledBackground.hexString, "#F1F2F5")
        XCTAssertEqual(dark.sendEnabledForeground.hexString, "#15171B")
        XCTAssertEqual(dark.stopBackground.hexString, "#F1F2F5")
        XCTAssertEqual(dark.stopForeground.hexString, "#15171B")

        XCTAssertGreaterThanOrEqual(
            dark.sendDisabledForeground.contrastRatio(against: dark.sendDisabledBackground),
            3.0,
            "Dark disabled Send arrow must have >= 3.0:1 contrast against its circle fill"
        )
        XCTAssertGreaterThanOrEqual(
            dark.sendDisabledBackground.contrastRatio(against: dark.surface),
            3.0,
            "Dark disabled Send circle must have >= 3.0:1 contrast against the #2B2E35 capsule"
        )
        XCTAssertNotEqual(
            dark.sendDisabledBackground,
            dark.sendEnabledBackground,
            "Dark disabled Send CTA must be tonally distinct from enabled primary CTA"
        )
    }

    func testCapsuleLayoutExpandsFromOneRowCompactToTwoRowForMultilineOrAttachments() {
        XCTAssertEqual(
            ComposerCapsuleLayoutMode.resolve(isMultilineDraft: false, hasStagedAttachments: false),
            .compactOneRow
        )
        XCTAssertEqual(
            ComposerCapsuleLayoutMode.resolve(isMultilineDraft: true, hasStagedAttachments: false),
            .expandedTwoRow
        )
        XCTAssertEqual(
            ComposerCapsuleLayoutMode.resolve(isMultilineDraft: false, hasStagedAttachments: true),
            .expandedTwoRow
        )
        XCTAssertEqual(
            ComposerCapsuleLayoutMode.resolve(isMultilineDraft: true, hasStagedAttachments: true),
            .expandedTwoRow
        )
        XCTAssertEqual(
            ComposerCapsuleLayoutMode.resolve(isMultilineDraft: false, hasStagedAttachments: false, hasWrappedCompactLine: true),
            .expandedTwoRow,
            "Measured compact-width wrap must expand to 2-row even when character count <= 44"
        )
        XCTAssertEqual(ComposerCapsuleStyle.compactRowHeight, 44)
        XCTAssertEqual(ComposerCapsuleStyle.verticalPadding, 2)

        // Hysteresis latch: compact wrap latches expansion, stays expanded after widening, clears on shorten/empty.
        let latched = ComposerCapsuleLayoutMode.updatedWrapLatch(
            currentLatch: nil,
            draftLength: 28,
            measuredEditorHeight: 58,
            wasExpanded: false
        )
        XCTAssertEqual(latched, 28)
        let heldAfterWiden = ComposerCapsuleLayoutMode.updatedWrapLatch(
            currentLatch: latched,
            draftLength: 28,
            measuredEditorHeight: 36,
            wasExpanded: true
        )
        XCTAssertEqual(heldAfterWiden, 28, "Widening the editor into 2-row must not trigger a collapse loop")
        let collapsedOnDelete = ComposerCapsuleLayoutMode.updatedWrapLatch(
            currentLatch: heldAfterWiden,
            draftLength: 27,
            measuredEditorHeight: 36,
            wasExpanded: true
        )
        XCTAssertNil(collapsedOnDelete)
        let clearedOnEmpty = ComposerCapsuleLayoutMode.updatedWrapLatch(
            currentLatch: latched,
            draftLength: 0,
            measuredEditorHeight: 58,
            wasExpanded: true
        )
        XCTAssertNil(clearedOnEmpty)
    }

    func testQuietBottomRailModeCueUsesIconOnlyMonochromeSymbolsAndSilentDefaults() {
        let autoConfig = ComposerConfiguration(
            modelID: "claude-opus-4-6",
            modelLabel: "Claude Opus 4.6",
            effort: .high,
            mode: .auto
        )
        let standardPhrase = ComposerRailPhrase(
            config: autoConfig,
            extras: ComposerPickerExtras(speed: .standard, isPersistent: false),
            supportsEffort: true,
            providerLabel: "Anthropic"
        )
        XCTAssertEqual(standardPhrase.boltCount, 0)
        XCTAssertEqual(standardPhrase.effortLabel, "High")
        XCTAssertNil(standardPhrase.modeLabel)
        XCTAssertTrue(ComposerModeCue.isDefaultMode(standardPhrase.modeLabel))
        XCTAssertEqual(ComposerModeCue.symbolName(for: standardPhrase.modeLabel), "checkmark.shield")

        let fastPersistentPlan = ComposerRailPhrase(
            config: ComposerConfiguration(
                modelID: "gpt-6-3-astra",
                modelLabel: "GPT-6.3 Astra",
                effort: .high,
                mode: .plan
            ),
            extras: ComposerPickerExtras(speed: .fast, isPersistent: true),
            supportsEffort: true,
            providerLabel: "OpenAI"
        )
        XCTAssertEqual(fastPersistentPlan.boltCount, 1)
        XCTAssertEqual(fastPersistentPlan.effortLabel, "∞")
        XCTAssertFalse(ComposerModeCue.isDefaultMode(fastPersistentPlan.modeLabel))
        XCTAssertEqual(ComposerModeCue.symbolName(for: fastPersistentPlan.modeLabel), "list.bullet.clipboard")

        let askPhrase = ComposerRailPhrase(
            config: ComposerConfiguration(
                modelID: "gemini-4-neon",
                modelLabel: "Gemini 4 Neon",
                effort: .medium,
                mode: .ask
            ),
            supportsEffort: true,
            providerLabel: "Google"
        )
        XCTAssertFalse(ComposerModeCue.isDefaultMode(askPhrase.modeLabel))
        XCTAssertEqual(ComposerModeCue.symbolName(for: askPhrase.modeLabel), "lock.shield")
    }

    func testEffortSliderAccessibilityNeverEmitsNaNForSingleStepEmptyOrOutOfBoundsIndex() {
        // Regression guard for iPhone 17e E2E P3 catch: single-step slider must never advertise adjustable or emit "nan".
        let singleStep = ComposerEffortSliderAccessibility.resolve(
            steps: [.high],
            index: 0,
            isInteractive: true,
            commitsCurrentStep: false
        )
        XCTAssertEqual(singleStep.value, "High")
        XCTAssertNotEqual(singleStep.value.lowercased(), "nan")
        XCTAssertFalse(singleStep.isAdjustable, "Single-step slider must not advertise adjustable trait")
        XCTAssertFalse(singleStep.isActivatable)

        // Single-step slider with commitsCurrentStep (leaving Persistent or fallback commit) preserves VoiceOver activate.
        let singleStepCommit = ComposerEffortSliderAccessibility.resolve(
            steps: [.high],
            index: 0,
            isInteractive: true,
            commitsCurrentStep: true
        )
        XCTAssertEqual(singleStepCommit.value, "High")
        XCTAssertFalse(singleStepCommit.isAdjustable)
        XCTAssertTrue(singleStepCommit.isActivatable, "Single-step commit fallback must remain VoiceOver-activatable")

        // Verify slider geometry also remains finite at stepCount == 1.
        let singleGeometry = ComposerEffortSliderGeometry(width: 280, stepCount: 1)
        XCTAssertTrue(singleGeometry.fraction(at: 0).isFinite)
        XCTAssertTrue(singleGeometry.stopCenter(at: 0).isFinite)
        XCTAssertTrue(singleGeometry.fillWidth(at: 0).isFinite)
        XCTAssertTrue(singleGeometry.thumbLeading(at: 0).isFinite)

        let emptySteps = ComposerEffortSliderAccessibility.resolve(
            steps: [],
            index: 0,
            isInteractive: true
        )
        XCTAssertEqual(emptySteps.value, "Not available")
        XCTAssertFalse(emptySteps.isAdjustable)

        let nilIndex = ComposerEffortSliderAccessibility.resolve(
            steps: ReasoningEffortLevel.allCases,
            index: nil,
            isInteractive: false
        )
        XCTAssertEqual(nilIndex.value, "Not available")
        XCTAssertFalse(nilIndex.isAdjustable)

        let outOfBounds = ComposerEffortSliderAccessibility.resolve(
            steps: [.low, .high],
            index: 99,
            isInteractive: true
        )
        XCTAssertEqual(outOfBounds.value, "Not available")
        XCTAssertFalse(outOfBounds.isAdjustable)

        let multiStepInteractive = ComposerEffortSliderAccessibility.resolve(
            steps: [.low, .medium, .high, .max],
            index: 2,
            isInteractive: true
        )
        XCTAssertEqual(multiStepInteractive.value, "High")
        XCTAssertTrue(multiStepInteractive.isAdjustable)

        let multiStepReadOnly = ComposerEffortSliderAccessibility.resolve(
            steps: [.low, .medium, .high, .max],
            index: 2,
            isInteractive: false
        )
        XCTAssertEqual(multiStepReadOnly.value, "High")
        XCTAssertFalse(multiStepReadOnly.isAdjustable)
    }

    func testComposerSourceUsesPlainTextFieldPlusAttachIconAndZeroMurkySendOpacity() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Features/Thread/ThreadComposerComponents.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertTrue(source.contains(".textFieldStyle(.plain)"), "Composer TextField must use .textFieldStyle(.plain)")
        XCTAssertTrue(source.contains("ComposerCapsuleLayout("), "Composer must keep a single mounted TextField via ComposerCapsuleLayout")
        XCTAssertTrue(source.contains("OpaqueComposerActionButtonStyle"), "Send/Stop CTA must use opaque button style without disabled alpha-mul")
        XCTAssertTrue(source.contains(#"Image(systemName: "plus")"#), "Leading attach trigger must use monochrome plus symbol")
        XCTAssertFalse(source.contains(#"Image(systemName: "paperclip")"#), "Legacy paperclip attach icon must not remain")
        XCTAssertFalse(source.contains(".opacity(viewModel.canSendDraft ? 1.0 : 0.45)"), "Murky 0.45 opacity disabled CTA must not remain")
    }

    func testCapsuleMaterialResolvesLiquidGlassOnIOS26AndFrostedFallbackElsewhere() {
        // Pure resolver: native glass wins whenever the OS ships it (the system adapts it for Reduce Transparency).
        XCTAssertEqual(
            ComposerCapsuleMaterial.resolve(supportsNativeLiquidGlass: true, reduceTransparency: false),
            .liquidGlass
        )
        XCTAssertEqual(
            ComposerCapsuleMaterial.resolve(supportsNativeLiquidGlass: true, reduceTransparency: true),
            .liquidGlass
        )
        XCTAssertEqual(
            ComposerCapsuleMaterial.resolve(supportsNativeLiquidGlass: false, reduceTransparency: false),
            .frostedFallback
        )
        XCTAssertEqual(
            ComposerCapsuleMaterial.resolve(supportsNativeLiquidGlass: false, reduceTransparency: true),
            .opaqueReducedTransparency
        )

        // Platform path actually taken by this test process.
        #if os(iOS)
        if #available(iOS 26.0, *) {
            XCTAssertTrue(ComposerCapsuleMaterial.platformSupportsNativeLiquidGlass)
            XCTAssertEqual(ComposerCapsuleMaterial.current(reduceTransparency: false), .liquidGlass)
            XCTAssertEqual(ComposerCapsuleMaterial.current(reduceTransparency: true), .liquidGlass)
        } else {
            XCTAssertFalse(ComposerCapsuleMaterial.platformSupportsNativeLiquidGlass)
            XCTAssertEqual(ComposerCapsuleMaterial.current(reduceTransparency: false), .frostedFallback)
        }
        #else
        XCTAssertFalse(
            ComposerCapsuleMaterial.platformSupportsNativeLiquidGlass,
            "macOS SwiftPM builds must take the frosted fallback, never glassEffect"
        )
        XCTAssertEqual(ComposerCapsuleMaterial.current(reduceTransparency: false), .frostedFallback)
        XCTAssertEqual(ComposerCapsuleMaterial.current(reduceTransparency: true), .opaqueReducedTransparency)
        #endif
    }

    func testFrostedFallbackUsesRNGlassSurfaceL3ShadowWashAndSpecularRim() {
        let light = ComposerCapsuleStyle.resolved(for: .light)
        let dark = ComposerCapsuleStyle.resolved(for: .dark)

        for style in [light, dark] {
            XCTAssertEqual(style.cornerRadius, 27, "Glass and fallback keep the exact 27pt continuous capsule")
            // RN GlassSurface.tsx iOS fallback L3 floating shadow: radius 16, offset y 8.
            XCTAssertEqual(style.shadowRadius, 16)
            XCTAssertEqual(style.shadowYOffset, 8)
            // Translucent tinted wash over .ultraThinMaterial (RN --color-glass-surface alpha 0.74).
            XCTAssertEqual(style.glassSurfaceWashOpacity, 0.74, accuracy: 0.001)
            XCTAssertLessThan(style.glassSurfaceWashOpacity, 1.0, "Wash must stay translucent so the material reads as glass")
            XCTAssertGreaterThanOrEqual(style.specularBorderWidth, 0.5)
            XCTAssertLessThanOrEqual(style.specularBorderWidth, 1.0)
        }

        XCTAssertEqual(light.shadowOpacity, 0.08, accuracy: 0.001)
        XCTAssertEqual(dark.shadowOpacity, 0.36, accuracy: 0.001)
        XCTAssertEqual(light.backdrop.hexString, "#F1F2F4")
        XCTAssertEqual(dark.backdrop.hexString, "#0B0B0D")
        // Specular rim highlight comes from palette tokens (no literals): porcelain card / obsidian-mode ink.
        XCTAssertEqual(light.specularHighlight.hexString, "#FDFDFE")
        XCTAssertEqual(dark.specularHighlight.hexString, "#F1F2F5")
        XCTAssertGreaterThan(light.specularHighlightOpacity, dark.specularHighlightOpacity)
        XCTAssertLessThanOrEqual(dark.specularHighlightOpacity, 0.2, "Dark rim highlight stays a subtle sheen")

        // Effective frosted surface is the wash composited over the bar floor (sRGB source-over).
        XCTAssertEqual(light.frostedEffectiveSurface.hexString, "#FAFAFB")
        XCTAssertEqual(dark.frostedEffectiveSurface.hexString, "#23252B")
    }

    func testDisabledCTAContrastStaysAtLeast5_3InLightAndDarkAcrossGlassBackdrops() {
        let floor = ComposerCapsuleStyle.minimumDisabledCTAContrast
        XCTAssertEqual(floor, 5.3, accuracy: 0.001)

        let styles = [("Light", ComposerCapsuleStyle.resolved(for: .light)), ("Dark", ComposerCapsuleStyle.resolved(for: .dark))]
        for (name, style) in styles {
            // Glyph on circle (opaque CTA; never attenuated by OpaqueComposerActionButtonStyle).
            XCTAssertGreaterThanOrEqual(
                style.sendDisabledForeground.contrastRatio(against: style.sendDisabledBackground), floor,
                "\(name) disabled Send arrow on its circle"
            )
            XCTAssertGreaterThanOrEqual(
                style.stopForeground.contrastRatio(against: style.stopPendingBackground), floor,
                "\(name) pending Stop square on its circle"
            )
            XCTAssertGreaterThanOrEqual(
                style.sendEnabledForeground.contrastRatio(against: style.sendEnabledBackground), 7.0,
                "\(name) enabled Send arrow on its circle"
            )
            // Circle against every surface the glass can resolve to: opaque surface, bar floor, frosted wash.
            let backdrops = [
                ("surface", style.surface),
                ("backdrop", style.backdrop),
                ("frosted wash", style.frostedEffectiveSurface),
            ]
            for (backdropName, backdrop) in backdrops {
                XCTAssertGreaterThanOrEqual(
                    style.sendDisabledBackground.contrastRatio(against: backdrop), floor,
                    "\(name) disabled Send circle against \(backdropName) \(backdrop.hexString)"
                )
                XCTAssertGreaterThanOrEqual(
                    style.stopPendingBackground.contrastRatio(against: backdrop), floor,
                    "\(name) pending Stop circle against \(backdropName) \(backdrop.hexString)"
                )
            }
        }
    }

    func testComposerSourceGatesNativeGlassEffectBehindIOS26Availability() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Features/Thread/ThreadComposerComponents.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        let modifierStart = try XCTUnwrap(
            source.range(of: "private struct ComposerCapsuleGlassBackground: ViewModifier"),
            "Capsule glass must live in one ViewModifier"
        )
        let modifier = String(source[modifierStart.lowerBound...])
        let iosGate = try XCTUnwrap(modifier.range(of: "#if os(iOS)"))
        let availability = try XCTUnwrap(
            modifier.range(of: "if material == .liquidGlass, #available(iOS 26.0, *) {"),
            "Native glass must be read from the single resolver and gated on iOS 26"
        )
        let glass = try XCTUnwrap(
            modifier.range(of: ".glassEffect(.regular.interactive(), in: shape)"),
            "iOS 26 path must use native interactive regular Liquid Glass in the capsule shape"
        )
        let elseFallback = try XCTUnwrap(modifier.range(of: "#else"))
        XCTAssertLessThan(iosGate.lowerBound, availability.lowerBound)
        XCTAssertLessThan(availability.lowerBound, glass.lowerBound)
        XCTAssertLessThan(glass.lowerBound, elseFallback.lowerBound, "glassEffect must sit inside the iOS-only branch")

        XCTAssertTrue(modifier.contains(".background(.ultraThinMaterial, in: shape)"), "Fallback must be frosted material")
        XCTAssertTrue(source.contains("ComposerCapsuleMaterial.current(reduceTransparency: reduceTransparency)"))
        XCTAssertTrue(source.contains("ComposerCapsuleGlassBackground(\n                style: style,"), "composerCapsule must render through the glass modifier")
        XCTAssertFalse(source.contains(".background(style.surface.color)"), "Flat opaque capsule slab must not remain")
    }

    @MainActor
    func testThreadComposerBarViewRetainsExactPublicInitCompatibleWithThreadDetailView() async {
        let client = PreviewGoatCoreClient()
        let vm = ThreadDetailViewModel(threadID: "thr-ios-scaffold", machineID: "mac-studio", client: client)
        await vm.load()

        // Exact 2-parameter trailing-closure call shape used by ThreadDetailView.swift.
        let bar = ThreadComposerBarView(viewModel: vm) {}
        XCTAssertEqual(bar.viewModel.threadID, "thr-ios-scaffold")

        // Single-argument ComposerRailPhraseView call shape used by existing snapshot tests.
        let phraseView = ComposerRailPhraseView(
            phrase: ComposerRailPhrase(
                config: vm.composerConfig,
                supportsEffort: true,
                providerLabel: "Anthropic"
            )
        )
        XCTAssertFalse(phraseView.iconOnly)
    }

    @MainActor
    func testOptInRenderWave10CComposerCapsuleProofSheet() async throws {
        guard let outputPath = ProcessInfo.processInfo.environment["GOAT_WAVE10C_PREVIEW_PATH"],
              !outputPath.isEmpty else {
            return
        }

        let emptyVM = await makeLoadedViewModel(
            draft: "",
            streaming: false,
            config: ComposerConfiguration(modelID: "claude-opus-4-6", modelLabel: "Claude Opus 4.6", effort: .high, mode: .auto)
        )
        let typingVM = await makeLoadedViewModel(
            draft: "Fix slider AX nan guard",
            streaming: false,
            config: ComposerConfiguration(modelID: "gpt-6-3-astra", modelLabel: "GPT-6.3 Astra", effort: .high, mode: .auto)
        )
        let multilineVM = await makeLoadedViewModel(
            draft: "Verify 1:1 RN composer capsule geometry\nwith quiet bottom rail and provider SVG",
            streaming: false,
            config: ComposerConfiguration(modelID: "gpt-6-3-astra", modelLabel: "GPT-6.3 Astra", effort: .high, mode: .auto)
        )
        let persistentPlanVM = await makeLoadedViewModel(
            draft: "Audit stacked PR changes across Light and Dark\nand capture 2x ImageRenderer proofs",
            streaming: false,
            config: ComposerConfiguration(modelID: "claude-opus-4-6", modelLabel: "Claude Opus 4.6", effort: .max, mode: .plan)
        )
        let streamingVM = await makeLoadedViewModel(
            draft: "",
            streaming: true,
            config: ComposerConfiguration(modelID: "gemini-4-neon", modelLabel: "Gemini 4 Neon", effort: .medium, mode: .auto)
        )

        let lightColumn = proofColumn(
            title: "Light (#F1F2F4 / #FDFDFE)",
            palette: .light,
            scheme: .light,
            emptyVM: emptyVM,
            typingVM: typingVM,
            multilineVM: multilineVM,
            persistentPlanVM: persistentPlanVM,
            streamingVM: streamingVM
        )
        let darkColumn = proofColumn(
            title: "Dark (#0B0B0D / #2B2E35)",
            palette: .dark,
            scheme: .dark,
            emptyVM: emptyVM,
            typingVM: typingVM,
            multilineVM: multilineVM,
            persistentPlanVM: persistentPlanVM,
            streamingVM: streamingVM
        )

        let url = URL(fileURLWithPath: outputPath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        #if canImport(AppKit)
        _ = NSApplication.shared
        let lightImage = try renderHostedMacColumn(lightColumn, width: 390, scheme: .light)
        let darkImage = try renderHostedMacColumn(darkColumn, width: 390, scheme: .dark)
        let combined = try compositeProofColumns(light: lightImage, dark: darkImage, scale: 2)
        let rep = NSBitmapImageRep(cgImage: combined)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]), "Failed to encode PNG")
        try png.write(to: url)
        #elseif canImport(UIKit)
        // ImageRenderer cannot draw materials or Liquid Glass; snapshot a real on-screen window instead.
        let lightImage = try renderHostedIOSColumn(lightColumn, width: 390, scheme: .light)
        let darkImage = try renderHostedIOSColumn(darkColumn, width: 390, scheme: .dark)
        let combined = try compositeProofColumns(light: lightImage, dark: darkImage, scale: 2)
        let png = try XCTUnwrap(UIImage(cgImage: combined).pngData(), "Failed to encode PNG")
        try png.write(to: url)
        #else
        throw XCTSkip("Proof rendering requires AppKit or UIKit")
        #endif
    }

    #if canImport(AppKit)
    /// Renders through a real `NSHostingView` inside an offscreen `NSWindow` so `TextField` draws
    /// actual placeholder/draft typography (instead of SwiftUI `ImageRenderer`'s yellow placeholder).
    @MainActor
    private func renderHostedMacColumn<V: View>(
        _ view: V,
        width: CGFloat,
        scheme: ColorScheme
    ) throws -> CGImage {
        let hosting = NSHostingView(rootView: view)
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        hosting.appearance = appearance
        hosting.wantsLayer = true
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: 800)
        hosting.layoutSubtreeIfNeeded()
        let fittedHeight = max(620, ceil(hosting.fittingSize.height))
        let size = CGSize(width: width, height: fittedHeight)
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        hosting.layoutSubtreeIfNeeded()

        let scale = 2
        let rep = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width) * scale,
                pixelsHigh: Int(size.height) * scale,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )
        )
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.orderOut(nil)
        return try XCTUnwrap(rep.cgImage, "NSHostingView cacheDisplay failed to produce CGImage")
    }
    #endif

    #if canImport(UIKit) && !canImport(AppKit)
    /// Renders through a real `UIHostingController` in an on-screen `UIWindow` so native Liquid Glass
    /// (`glassEffect`) and materials composite for real before `drawHierarchy` captures the pixels.
    @MainActor
    private func renderHostedIOSColumn<V: View>(
        _ view: V,
        width: CGFloat,
        scheme: ColorScheme
    ) throws -> CGImage {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            throw XCTSkip("No UIWindowScene in this test process; Liquid Glass needs an on-screen window to render")
        }
        let controller = UIHostingController(rootView: view)
        let style: UIUserInterfaceStyle = scheme == .dark ? .dark : .light
        controller.overrideUserInterfaceStyle = style
        let fitted = controller.sizeThatFits(in: CGSize(width: width, height: 2000))
        let size = CGSize(width: width, height: max(620, ceil(fitted.height)))

        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = style
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = controller
        window.isHidden = false
        controller.view.frame = window.bounds
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        return try XCTUnwrap(image.cgImage, "drawHierarchy failed to produce CGImage")
    }
    #endif

    private func compositeProofColumns(light: CGImage, dark: CGImage, scale: Int) throws -> CGImage {
        let pad = 24 * scale
        let gap = 24 * scale
        let totalWidth = pad * 2 + light.width + gap + dark.width
        let contentHeight = max(light.height, dark.height)
        let totalHeight = pad * 2 + contentHeight
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = try XCTUnwrap(
            CGContext(
                data: nil,
                width: totalWidth,
                height: totalHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        // Neutral border backdrop separating the Light and Dark 390pt panels.
        ctx.setFillColor(red: 220.0 / 255.0, green: 223.0 / 255.0, blue: 229.0 / 255.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: totalWidth, height: totalHeight))
        ctx.draw(light, in: CGRect(x: pad, y: totalHeight - pad - light.height, width: light.width, height: light.height))
        ctx.draw(dark, in: CGRect(x: pad + light.width + gap, y: totalHeight - pad - dark.height, width: dark.width, height: dark.height))
        return try XCTUnwrap(ctx.makeImage(), "Failed to composite Light and Dark proof columns")
    }

    @MainActor
    private func makeLoadedViewModel(
        draft: String,
        streaming: Bool,
        config: ComposerConfiguration
    ) async -> ThreadDetailViewModel {
        let client = PreviewGoatCoreClient()
        let vm = ThreadDetailViewModel(threadID: "thr-ios-scaffold", machineID: "mac-studio", client: client)
        await vm.load()
        if !streaming {
            await vm.stopActiveRun()
        }
        await vm.updateComposerConfiguration(config)
        vm.draftText = draft
        return vm
    }

    @MainActor
    private func proofColumn(
        title: String,
        palette: GoatColorPalette,
        scheme: ColorScheme,
        emptyVM: ThreadDetailViewModel,
        typingVM: ThreadDetailViewModel,
        multilineVM: ThreadDetailViewModel,
        persistentPlanVM: ThreadDetailViewModel,
        streamingVM: ThreadDetailViewModel
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.foreground.color)
                .padding(.horizontal, 12)
                .padding(.top, 12)

            proofSection("1. Empty (1-row compact, disabled CTA >= 5.3:1)", palette: palette) {
                ThreadComposerBarView(viewModel: emptyVM) {}
            }
            proofSection("2. Typing (1-row compact, solid primary Send CTA)", palette: palette) {
                ThreadComposerBarView(viewModel: typingVM) {}
            }
            proofSection("3. Multiline (2-row expanded, Fast ⚡ + OpenAI SVG + Auto)", palette: palette) {
                ThreadComposerBarView(
                    viewModel: multilineVM,
                    extras: ComposerPickerExtras(speed: .fast, isPersistent: false)
                ) {}
            }
            proofSection("4. Multiline (2-row expanded, Persistent ∞ + Claude SVG + Plan)", palette: palette) {
                ThreadComposerBarView(
                    viewModel: persistentPlanVM,
                    extras: ComposerPickerExtras(speed: .standard, isPersistent: true)
                ) {}
            }
            proofSection("5. Streaming (1-row compact, solid Stop square CTA)", palette: palette) {
                ThreadComposerBarView(viewModel: streamingVM) {}
            }
        }
        .padding(.bottom, 12)
        .frame(width: 390)
        .background(palette.screen.color)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .environment(\.goatPalette, palette)
        .environment(\.colorScheme, scheme)
    }

    @MainActor
    private func proofSection<Content: View>(
        _ label: String,
        palette: GoatColorPalette,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.foregroundMuted.color)
                .padding(.horizontal, 12)
            content()
        }
    }
}
