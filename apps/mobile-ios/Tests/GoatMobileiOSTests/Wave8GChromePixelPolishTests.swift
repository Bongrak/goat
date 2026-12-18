import Foundation
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

/// Wave 8G-iOS regression and contract suite locking the 6 systemic pixel-defect fixes
/// in `GoatChromeComponents.swift`:
/// 1. Plain `TextField` + accessible placeholder contrast in `GoatSearchField`
/// 2. Single-layer capsule fill + `strokeBorder` + `.buttonStyle(.plain)` (zero clip/rect ghost lines)
/// 3. High-contrast disabled button/icon states (`>= 3.0:1` WCAG UI floor, `>= 4.5:1` AA ink)
/// 4. Single-line non-wrapping capsule pills (`GoatRouteBadge`, `GoatFilterChip`, buttons)
/// 5. Reusable `GoatHorizontalChipStrip` with 16pt trailing fade mask
/// 6. Typography floor (`>= 12pt`) and interactive touch-target floor (`>= 44pt`)
final class Wave8GChromePixelPolishTests: XCTestCase {
    private static var chromeComponentsURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // GoatMobileiOSTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apps/mobile-ios
            .appendingPathComponent("Sources/DesignSystem/GoatChromeComponents.swift")
    }

    private func loadChromeSource() throws -> String {
        try String(contentsOf: Self.chromeComponentsURL, encoding: .utf8)
    }

    // MARK: - 1. Programmatic WCAG 2.2 Contrast Assertions (Enabled & Disabled, Light & Dark)

    func testPrimaryButtonContrastEnabledAndDisabledInLightAndDark() {
        for (schemeName, palette) in [("light", GoatColorPalette.light), ("dark", GoatColorPalette.dark)] {
            let enabled = GoatChromeStyleResolver.primaryButton(palette: palette, isEnabled: true)
            let disabled = GoatChromeStyleResolver.primaryButton(palette: palette, isEnabled: false)

            let enabledRatio = enabled.foreground.contrastRatio(against: enabled.background)
            let disabledRatio = disabled.foreground.contrastRatio(against: disabled.background)

            XCTAssertGreaterThanOrEqual(
                enabledRatio, 4.5,
                "\(schemeName) enabled GoatPrimaryButton contrast \(enabledRatio) is below WCAG AA 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                disabledRatio, 3.0,
                "\(schemeName) disabled GoatPrimaryButton contrast \(disabledRatio) is below WCAG 3.0:1 UI floor"
            )
            XCTAssertGreaterThanOrEqual(
                disabledRatio, 4.5,
                "\(schemeName) disabled GoatPrimaryButton label contrast \(disabledRatio) should meet 4.5:1 AA readability"
            )
            // Disabled must be clearly distinguishable from enabled state.
            XCTAssertNotEqual(enabled.background, disabled.background, "\(schemeName) disabled primary fill must differ from enabled")
            XCTAssertNotEqual(enabled.foreground, disabled.foreground, "\(schemeName) disabled primary ink must differ from enabled")
            XCTAssertNotNil(disabled.border, "\(schemeName) disabled primary pill should carry a subtle recessed border")
        }
    }

    func testSecondaryButtonContrastEnabledDestructiveAndDisabledInLightAndDark() {
        for (schemeName, palette) in [("light", GoatColorPalette.light), ("dark", GoatColorPalette.dark)] {
            let enabled = GoatChromeStyleResolver.secondaryButton(palette: palette, isDestructive: false, isEnabled: true)
            let destructive = GoatChromeStyleResolver.secondaryButton(palette: palette, isDestructive: true, isEnabled: true)
            let disabled = GoatChromeStyleResolver.secondaryButton(palette: palette, isDestructive: false, isEnabled: false)
            let disabledDestructive = GoatChromeStyleResolver.secondaryButton(palette: palette, isDestructive: true, isEnabled: false)

            XCTAssertGreaterThanOrEqual(
                enabled.foreground.contrastRatio(against: enabled.background), 4.5,
                "\(schemeName) enabled GoatSecondaryButton below 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                destructive.foreground.contrastRatio(against: destructive.background), 4.5,
                "\(schemeName) destructive GoatSecondaryButton below 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                disabled.foreground.contrastRatio(against: disabled.background), 3.0,
                "\(schemeName) disabled GoatSecondaryButton below 3.0:1"
            )
            XCTAssertGreaterThanOrEqual(
                disabled.foreground.contrastRatio(against: disabled.background), 4.5,
                "\(schemeName) disabled GoatSecondaryButton label should meet 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                disabledDestructive.foreground.contrastRatio(against: disabledDestructive.background), 3.0,
                "\(schemeName) disabled destructive GoatSecondaryButton below 3.0:1"
            )
            XCTAssertNotEqual(enabled.foreground, disabled.foreground, "\(schemeName) disabled secondary ink must dim distinctly")
            XCTAssertNotEqual(enabled.background, disabled.background, "\(schemeName) disabled secondary fill must recess distinctly")
            XCTAssertNotNil(enabled.border, "\(schemeName) enabled secondary button requires a border")
            XCTAssertNotNil(disabled.border, "\(schemeName) disabled secondary button requires a border")
        }
    }

    func testIconButtonContrastEnabledDestructiveAndDisabledInLightAndDark() {
        for (schemeName, palette) in [("light", GoatColorPalette.light), ("dark", GoatColorPalette.dark)] {
            let enabled = GoatChromeStyleResolver.iconButton(palette: palette, isDestructive: false, isEnabled: true)
            let destructive = GoatChromeStyleResolver.iconButton(palette: palette, isDestructive: true, isEnabled: true)
            let disabled = GoatChromeStyleResolver.iconButton(palette: palette, isDestructive: false, isEnabled: false)

            XCTAssertGreaterThanOrEqual(
                enabled.foreground.contrastRatio(against: enabled.background), 4.5,
                "\(schemeName) enabled GoatIconButton below 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                destructive.foreground.contrastRatio(against: destructive.background), 4.5,
                "\(schemeName) destructive GoatIconButton below 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                disabled.foreground.contrastRatio(against: disabled.background), 3.0,
                "\(schemeName) disabled GoatIconButton below 3.0:1"
            )
            XCTAssertGreaterThanOrEqual(
                disabled.foreground.contrastRatio(against: disabled.background), 4.5,
                "\(schemeName) disabled GoatIconButton glyph should meet 4.5:1"
            )
            XCTAssertNotEqual(enabled.foreground, disabled.foreground, "\(schemeName) disabled icon ink must differ from enabled")
        }
    }

    func testSearchFieldPlaceholderAndTextContrastInLightAndDark() {
        for (schemeName, palette) in [("light", GoatColorPalette.light), ("dark", GoatColorPalette.dark)] {
            let enabled = GoatChromeStyleResolver.searchField(palette: palette, isEnabled: true)
            let disabled = GoatChromeStyleResolver.searchField(palette: palette, isEnabled: false)

            let textRatio = enabled.text.contrastRatio(against: enabled.background)
            let placeholderRatio = enabled.placeholder.contrastRatio(against: enabled.background)
            let iconRatio = enabled.icon.contrastRatio(against: enabled.background)
            let disabledPlaceholderRatio = disabled.placeholder.contrastRatio(against: disabled.background)

            XCTAssertGreaterThanOrEqual(textRatio, 4.5, "\(schemeName) search text contrast below 4.5:1")
            XCTAssertGreaterThanOrEqual(placeholderRatio, 4.5, "\(schemeName) search placeholder contrast below 4.5:1 (was 1.82:1)")
            XCTAssertGreaterThanOrEqual(iconRatio, 4.5, "\(schemeName) search icon contrast below 4.5:1")
            XCTAssertGreaterThanOrEqual(disabledPlaceholderRatio, 3.0, "\(schemeName) disabled search placeholder below 3.0:1")
            // Placeholder must remain visually softer than primary typed text.
            XCTAssertNotEqual(enabled.placeholder, enabled.text, "\(schemeName) placeholder ink must remain softer than typed text")
        }
    }

    func testFilterChipContrastSelectedUnselectedAndDisabledInLightAndDark() {
        for (schemeName, palette) in [("light", GoatColorPalette.light), ("dark", GoatColorPalette.dark)] {
            let selected = GoatChromeStyleResolver.filterChip(palette: palette, isSelected: true, isEnabled: true)
            let unselected = GoatChromeStyleResolver.filterChip(palette: palette, isSelected: false, isEnabled: true)
            let disabled = GoatChromeStyleResolver.filterChip(palette: palette, isSelected: false, isEnabled: false)

            XCTAssertGreaterThanOrEqual(
                selected.foreground.contrastRatio(against: selected.background), 4.5,
                "\(schemeName) selected GoatFilterChip below 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                unselected.foreground.contrastRatio(against: unselected.background), 4.5,
                "\(schemeName) unselected GoatFilterChip below 4.5:1"
            )
            XCTAssertGreaterThanOrEqual(
                disabled.foreground.contrastRatio(against: disabled.background), 3.0,
                "\(schemeName) disabled GoatFilterChip below 3.0:1"
            )
        }
    }

    // MARK: - 2. Metrics & Reusable Primitives API Contract

    func testChromeMetricsEnforceFloorsAndTrailingFadeWidth() {
        XCTAssertGreaterThanOrEqual(GoatChromeMetrics.minimumFontSize, 12)
        XCTAssertGreaterThanOrEqual(GoatChromeMetrics.minimumTouchTarget, 44)
        XCTAssertEqual(GoatChromeMetrics.chipStripTrailingFadeWidth, 16)
    }

    @MainActor
    func testBackwardCompatibleInitializersAndNewPrimitivesConstructCleanly() {
        let primary = GoatPrimaryButton("Take Control", systemImage: "cursorarrow.click", isFullWidth: true, isDisabled: true) {}
        let secondary = GoatSecondaryButton("Deny", systemImage: "xmark", isDestructive: true, isFullWidth: false, isDisabled: true) {}
        let icon = GoatIconButton(systemImage: "clock", accessibilityLabel: "Snooze", isDisabled: true) {}
        let chip = GoatFilterChip("Needs you", count: 3, isSelected: true) {}
        let badge = GoatRouteBadge(routeKind: .tailscaleDirect, latencyMillis: 19)
        let strip = GoatHorizontalChipStrip {
            chip
        }

        XCTAssertEqual(primary.title, "Take Control")
        XCTAssertEqual(secondary.title, "Deny")
        XCTAssertEqual(icon.systemImage, "clock")
        XCTAssertEqual(chip.title, "Needs you")
        XCTAssertEqual(badge.latencyMillis, 19)
        XCTAssertEqual(strip.trailingFadeWidth, 16)
    }

    // MARK: - 3. Source & Pixel-Defect Regression Contract Checks

    func testChromeSourceAppliesPlainStylesSingleCapsuleFillAndZeroLowOpacityDisabledHacks() throws {
        let source = try loadChromeSource()

        // P0 #1: TextField must always use .textFieldStyle(.plain) and custom high-contrast prompt
        XCTAssertTrue(source.contains(".textFieldStyle(.plain)"), "GoatSearchField must explicitly apply .textFieldStyle(.plain)")
        XCTAssertTrue(source.contains("prompt: Text(placeholder)"), "GoatSearchField must explicitly style prompt contrast")

        // P0 #2: Plain button style + single Capsule fill + single strokeBorder (no rect background + clipShape ghost lines)
        XCTAssertTrue(source.contains(".buttonStyle(.plain)"), "Buttons must explicitly apply .buttonStyle(.plain)")
        XCTAssertTrue(source.contains("Capsule(style: .continuous)"), "Capsule pills must use single-layer Capsule(style: .continuous)")
        XCTAssertTrue(source.contains(".strokeBorder("), "Borders must use inset strokeBorder")
        XCTAssertTrue(source.contains(".contentShape(Capsule"), "Capsule buttons must align hit shape to Capsule")
        XCTAssertFalse(
            source.contains(".clipShape(Capsule())"),
            "Avoid rectangular .background(Color) + .clipShape(Capsule()) which causes vertical edge ghost strokes"
        )

        // P0 #3: No low-opacity disabled hacks (0.35 / 0.4 / 0.45) and must read @Environment(\.isEnabled)
        XCTAssertTrue(source.contains("@Environment(\\.isEnabled)"), "Controls must observe @Environment(\\.isEnabled)")
        let lowOpacityRegex = try NSRegularExpression(pattern: #"\.opacity\(\s*isDisabled\s*\?"#)
        let fullRange = NSRange(source.startIndex..., in: source)
        XCTAssertNil(
            lowOpacityRegex.firstMatch(in: source, range: fullRange),
            "Disabled controls must use intentional high-contrast palette tokens, never .opacity(isDisabled ? ...)"
        )

        // P0 #4: Single-line enforcement on capsule pills and buttons
        XCTAssertTrue(source.contains(".lineLimit(1)"), "Capsule pills and badges must enforce .lineLimit(1)")
        XCTAssertTrue(
            source.contains(".fixedSize(horizontal: true, vertical: false)"),
            "Status/filter capsule pills must prevent 2-line wrapping via .fixedSize(horizontal: true, vertical: false)"
        )

        // P1 #5: Reusable GoatHorizontalChipStrip with trailing fade mask
        XCTAssertTrue(source.contains("public struct GoatHorizontalChipStrip"), "GoatHorizontalChipStrip must exist")
        XCTAssertTrue(source.contains(".mask"), "GoatHorizontalChipStrip must apply a trailing fade mask")
    }

    func testChromeSourceHasZeroFontsBelowTwelvePointFloor() throws {
        let source = try loadChromeSource()
        let regex = try NSRegularExpression(pattern: #"\.system\(\s*size:\s*([0-9]+(?:\.[0-9]+)?)"#)
        let lines = source.components(separatedBy: .newlines)
        var violations: [String] = []

        for (index, line) in lines.enumerated() {
            let range = NSRange(line.startIndex..., in: line)
            for match in regex.matches(in: line, range: range) {
                guard let sizeRange = Range(match.range(at: 1), in: line),
                      let size = Double(line[sizeRange]) else { continue }
                if size < 12.0 {
                    violations.append("line \(index + 1): font size \(size)pt < 12pt floor (\(line.trimmingCharacters(in: .whitespaces)))")
                }
            }
        }

        XCTAssertEqual(violations, [], "Found fonts below 12pt floor in GoatChromeComponents.swift:\n" + violations.joined(separator: "\n"))
    }
}
