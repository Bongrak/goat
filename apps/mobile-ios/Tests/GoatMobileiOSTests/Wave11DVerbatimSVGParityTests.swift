import CryptoKit
import Foundation
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore
#if canImport(AppKit)
import AppKit
#endif

/// Permanent Wave 11D-iOS SSOT drift lock & vector parity test suite.
///
/// Reads ONLY committed repository files relative to `#filePath` (zero `node_modules` dependency,
/// zero `XCTSkip`), and pins SHA-256 manifests for lockfile-pinned `@pierre/trees@1.0.0-beta.6` and
/// `@tabler/icons@3.44.0` geometry so `swift test` passes deterministically on every clean checkout.
final class Wave11DVerbatimSVGParityTests: XCTestCase {
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // GoatMobileiOSTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apps/mobile-ios
            .deletingLastPathComponent() // apps
            .deletingLastPathComponent() // repo root
    }

    private func readRepoFile(_ relativePath: String) throws -> String {
        let url = Self.repoRoot.appendingPathComponent(relativePath)
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: url.path),
            "Committed SSOT file missing at \(relativePath)"
        )
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func allRegexCaptures(
        _ pattern: String,
        in text: String,
        group: Int = 1,
        options: NSRegularExpression.Options = [.anchorsMatchLines]
    ) throws -> [String] {
        let regex = try NSRegularExpression(pattern: pattern, options: options)
        let nsRange = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: nsRange).compactMap { match in
            guard match.numberOfRanges > group,
                  let range = Range(match.range(at: group), in: text) else {
                return nil
            }
            return String(text[range])
        }
    }

    private func firstRegexCapture(
        _ pattern: String,
        in text: String,
        group: Int = 1,
        options: NSRegularExpression.Options = [.anchorsMatchLines]
    ) throws -> String {
        let matches = try allRegexCaptures(pattern, in: text, group: group, options: options)
        return try XCTUnwrap(matches.first, "Expected regex match for \(pattern)")
    }

    private func parseViewBoxString(_ vb: String) throws -> CGRect {
        let parts = vb.split(whereSeparator: { $0.isWhitespace }).compactMap { Double($0) }
        XCTAssertEqual(parts.count, 4, "Invalid viewBox: \(vb)")
        return CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
    }

    private func assertCGRectEqual(_ lhs: CGRect, _ rhs: CGRect, _ message: String) {
        XCTAssertEqual(lhs.origin.x, rhs.origin.x, accuracy: 0.001, message)
        XCTAssertEqual(lhs.origin.y, rhs.origin.y, accuracy: 0.001, message)
        XCTAssertEqual(lhs.size.width, rhs.size.width, accuracy: 0.001, message)
        XCTAssertEqual(lhs.size.height, rhs.size.height, accuracy: 0.001, message)
    }

    private func hexValue(_ hexString: String) throws -> UInt32 {
        let clean = hexString.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        return try XCTUnwrap(UInt32(clean, radix: 16), "Invalid hex: \(hexString)")
    }

    private func sha256Hex(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - 1. Providers, Channels & MobileBotSvgChips Verbatim SSOT Parity

    func testProviderOfficialSVGsAndDefsMatchVerbatimByteForByte() throws {
        // 1a. packages/provider-icons/src/assets/{claude,codex,opencode,pi}.svg
        let claudeSvg = try readRepoFile("packages/provider-icons/src/assets/claude.svg")
        let claudePaths = try allRegexCaptures(#"\bd="([^"]+)""#, in: claudeSvg)
        let claudeVB = try parseViewBoxString(try firstRegexCapture(#"viewBox="([^"]+)""#, in: claudeSvg))
        assertCGRectEqual(GoatProviderKind.claude.vectorAsset.viewBox, claudeVB, "claude.svg viewBox")
        XCTAssertEqual(GoatProviderKind.claude.vectorAsset.layers.compactMap(\.rawPathData), claudePaths)

        let codexSvg = try readRepoFile("packages/provider-icons/src/assets/codex.svg")
        let codexPaths = try allRegexCaptures(#"\bd="([^"]+)""#, in: codexSvg)
        let codexVB = try parseViewBoxString(try firstRegexCapture(#"viewBox="([^"]+)""#, in: codexSvg))
        assertCGRectEqual(GoatProviderKind.codex.vectorAsset.viewBox, codexVB, "codex.svg viewBox")
        XCTAssertEqual(GoatProviderKind.codex.vectorAsset.layers.compactMap(\.rawPathData), codexPaths)
        XCTAssertEqual(GoatProviderKind.codex.vectorAsset.layers.first?.fillRuleEvenOdd, true)
        XCTAssertEqual(
            GoatProviderKind.codex.vectorAsset.layers.first?.brandFill,
            .adaptive(lightHex: 0x000000, darkHex: 0xFFFFFF)
        )

        let opencodeSvg = try readRepoFile("packages/provider-icons/src/assets/opencode.svg")
        let opencodePaths = try allRegexCaptures(#"\bd="([^"]+)""#, in: opencodeSvg)
        let opencodeVB = try parseViewBoxString(try firstRegexCapture(#"viewBox="([^"]+)""#, in: opencodeSvg))
        assertCGRectEqual(GoatProviderKind.opencode.vectorAsset.viewBox, opencodeVB, "opencode.svg viewBox")
        XCTAssertEqual(GoatProviderKind.opencode.vectorAsset.layers.compactMap(\.rawPathData), opencodePaths)
        XCTAssertEqual(GoatProviderKind.opencode.vectorAsset.layers[1].fillRuleEvenOdd, false)

        let piSvg = try readRepoFile("packages/provider-icons/src/assets/pi.svg")
        let piPaths = try allRegexCaptures(#"\bd="([^"]+)""#, in: piSvg)
        let piVB = try parseViewBoxString(try firstRegexCapture(#"viewBox="([^"]+)""#, in: piSvg))
        assertCGRectEqual(GoatProviderKind.pi.vectorAsset.viewBox, piVB, "pi.svg viewBox")
        XCTAssertEqual(GoatProviderKind.pi.vectorAsset.layers.compactMap(\.rawPathData), piPaths)

        // 1b. packages/provider-icons/src/providerIconDefs.ts
        let defs = try readRepoFile("packages/provider-icons/src/providerIconDefs.ts")
        let defChecks: [(String, GoatProviderKind)] = [
            ("piIcon", .pi),
            ("opencodeIcon", .opencode),
            ("grokIcon", .grok),
            ("museIcon", .muse),
            ("cursorIcon", .cursor),
            ("fxIcon", .fx),
            ("omoIcon", .omo),
            ("mhcIcon", .mhc),
            ("devinCloudIcon", .devin),
        ]
        for (constName, kind) in defChecks {
            let block = try firstRegexCapture(
                #"export const "# + constName + #": ProviderIcon = \{([\s\S]*?)\n\s*\};"#,
                in: defs
            )
            let vb = try parseViewBoxString(try firstRegexCapture(#"viewBox:\s*"([^"]+)""#, in: block))
            let ds = try allRegexCaptures(#"\bd:\s*"([^"]+)""#, in: block)
            let asset = kind.vectorAsset
            assertCGRectEqual(asset.viewBox, vb, "\(constName) viewBox mismatch")
            XCTAssertEqual(asset.layers.compactMap(\.rawPathData), ds, "\(constName) verbatim path drift")
        }

        // Verify Muse official gradients & stops match providerIconDefs.ts verbatim
        let museLayers = GoatProviderKind.muse.vectorAsset.layers
        XCTAssertEqual(museLayers.count, 3)
        XCTAssertEqual(museLayers[0].brandFill, .fixed(hex: 0x0081FB))
        XCTAssertEqual(
            museLayers[1].brandFill,
            .linearGradient(
                start: CGPoint(x: 61, y: 117),
                end: CGPoint(x: 259, y: 127),
                stops: [
                    GoatVectorGradientStop(location: 0.0, hex: 0x0064E1),
                    GoatVectorGradientStop(location: 0.4, hex: 0x0064E1),
                    GoatVectorGradientStop(location: 0.83, hex: 0x0073EE),
                    GoatVectorGradientStop(location: 1.0, hex: 0x0082FB),
                ]
            )
        )
        XCTAssertEqual(
            museLayers[2].brandFill,
            .linearGradient(
                start: CGPoint(x: 45, y: 139),
                end: CGPoint(x: 45, y: 66),
                stops: [
                    GoatVectorGradientStop(location: 0.0, hex: 0x0082FB),
                    GoatVectorGradientStop(location: 1.0, hex: 0x0064E0),
                ]
            )
        )

        // 1c. packages/provider-icons/src/antigravityMark.ts (exact 3-layer rebuilt gradient arch)
        let agy = try readRepoFile("packages/provider-icons/src/antigravityMark.ts")
        let agyVB = try parseViewBoxString(try firstRegexCapture(#"viewBox:\s*"([^"]+)""#, in: agy))
        let agyD = try firstRegexCapture(#"\bd:\s*"([^"]+)""#, in: agy)
        let agyAsset = GoatProviderKind.antigravity.vectorAsset
        assertCGRectEqual(agyAsset.viewBox, agyVB, "antigravity viewBox")
        XCTAssertEqual(agyAsset.layers.count, 3)
        for layer in agyAsset.layers {
            XCTAssertEqual(layer.rawPathData, agyD, "antigravity layer path drift")
        }
        XCTAssertEqual(
            agyAsset.layers[0].brandFill,
            .linearGradient(
                start: CGPoint(x: 4, y: 0),
                end: CGPoint(x: 20, y: 0),
                stops: [
                    GoatVectorGradientStop(location: 0.0, hex: 0x00B95C),
                    GoatVectorGradientStop(location: 0.3, hex: 0xC8D932),
                    GoatVectorGradientStop(location: 0.5, hex: 0xFBBC04),
                    GoatVectorGradientStop(location: 0.66, hex: 0xF9772E),
                    GoatVectorGradientStop(location: 0.84, hex: 0xFC413D),
                ]
            )
        )
        XCTAssertEqual(
            agyAsset.layers[1].brandFill,
            .linearGradient(
                start: CGPoint(x: 12, y: 3.5),
                end: CGPoint(x: 12, y: 13.5),
                stops: [
                    GoatVectorGradientStop(location: 0.0, hex: 0x3186FF, opacity: 0.0),
                    GoatVectorGradientStop(location: 1.0, hex: 0x3186FF, opacity: 1.0),
                ]
            )
        )
        XCTAssertEqual(
            agyAsset.layers[2].brandFill,
            .radialGradient(
                center: CGPoint(x: 1, y: 23.5),
                radius: 6,
                stops: [
                    GoatVectorGradientStop(location: 0.0, hex: 0x749BFF, opacity: 1.0),
                    GoatVectorGradientStop(location: 1.0, hex: 0x749BFF, opacity: 0.0),
                ]
            )
        )

        // 1d. packages/goat2-client/src/provider-meta/clients.ts (acpRegistryClient)
        let clients = try readRepoFile("packages/goat2-client/src/provider-meta/clients.ts")
        let acpBlock = try firstRegexCapture(
            #"export const acpRegistryClient = \{([\s\S]*?)\} as const satisfies ProviderClientMeta;"#,
            in: clients
        )
        let acpVB = try parseViewBoxString(try firstRegexCapture(#"viewBox:\s*"([^"]+)""#, in: acpBlock))
        let acpPaths = try allRegexCaptures(#"\bd:\s*"([^"]+)""#, in: acpBlock)
        assertCGRectEqual(GoatProviderKind.acp.vectorAsset.viewBox, acpVB, "acp viewBox")
        XCTAssertEqual(GoatProviderKind.acp.vectorAsset.layers.compactMap(\.rawPathData), acpPaths)
        XCTAssertEqual(
            GoatProviderKind.acp.vectorAsset.layers.first?.brandFill,
            .adaptive(lightHex: 0x000000, darkHex: 0xFFFFFF)
        )

        // 1e. apps/web/src/components/chat/ProviderInstanceIcon.tsx (GeminiGlyph & hollow CpuSvgGlyph)
        let providerIconTsx = try readRepoFile("apps/web/src/components/chat/ProviderInstanceIcon.tsx")
        let geminiBlock = try firstRegexCapture(#"function GeminiGlyph[\s\S]*?return \(([\s\S]*?)\);"#, in: providerIconTsx)
        let geminiD = try firstRegexCapture(#"\bd="([^"]+)""#, in: geminiBlock)
        XCTAssertEqual(GoatProviderKind.gemini.vectorAsset.layers.compactMap(\.rawPathData), [geminiD])

        let cpuBlock = try firstRegexCapture(#"function CpuSvgGlyph[\s\S]*?return \(([\s\S]*?)\);"#, in: providerIconTsx)
        let cpuPinsD = try firstRegexCapture(#"\bd="([^"]+)""#, in: cpuBlock)
        let genericAsset = GoatProviderKind.generic.vectorAsset
        XCTAssertEqual(genericAsset.layers.count, 2, "CpuSvgGlyph must have rounded-rect + pin-strokes layers")
        XCTAssertEqual(genericAsset.layers[0].brandFill, .none, "CpuSvgGlyph body must NOT be filled")
        XCTAssertEqual(genericAsset.layers[0].stroke, GoatVectorStrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
        XCTAssertEqual(genericAsset.layers[1].rawPathData, cpuPinsD, "CpuSvgGlyph pin path drift")
        XCTAssertEqual(genericAsset.layers[1].brandFill, .none)
        XCTAssertEqual(genericAsset.layers[1].stroke, GoatVectorStrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
        // Directly assert hollow interior (never a solid filled tile).
        let cpuPath24 = GoatProviderGlyphShape(provider: .generic).path(in: CGRect(x: 0, y: 0, width: 24, height: 24))
        XCTAssertFalse(cpuPath24.contains(CGPoint(x: 12, y: 12)), "CpuSvgGlyph interior must remain hollow")
        XCTAssertTrue(cpuPath24.contains(CGPoint(x: 9, y: 4)), "CpuSvgGlyph top-left pin must be stroked")
    }

    func testChannelsAndAll23MobileBotSvgChipsMatchVerbatimSSOT() throws {
        let botChips = try readRepoFile("apps/mobile/src/features/goat-bot/MobileBotSvgChips.tsx")

        // Slack
        let slackBlock = try firstRegexCapture(#"const SLACK_MARK:[\s\S]*?=\s*\[([\s\S]*?)\];"#, in: botChips)
        let slackDs = try allRegexCaptures(#"\bd:\s*"([^"]+)""#, in: slackBlock)
        let slackFills = try allRegexCaptures(#"\bfill:\s*"([^"]+)""#, in: slackBlock).map(hexValue)
        XCTAssertEqual(GoatChannelKind.slack.vectorAsset.layers.compactMap(\.rawPathData), slackDs)
        XCTAssertEqual(GoatChannelKind.slack.vectorAsset.layers.map(\.brandFill), slackFills.map { .fixed(hex: $0) })

        // Discord (must preserve even-odd rule so eyes remain cut out)
        let discordBlock = try firstRegexCapture(#"export function MobileDiscordLogo[\s\S]*?return \(([\s\S]*?)\);"#, in: botChips)
        let discordD = try firstRegexCapture(#"\bd="([^"]+)""#, in: discordBlock)
        XCTAssertEqual(GoatChannelKind.discord.vectorAsset.layers.compactMap(\.rawPathData), [discordD])
        XCTAssertEqual(GoatChannelKind.discord.vectorAsset.layers.first?.fillRuleEvenOdd, true, "Discord eyes require even-odd fill")
        XCTAssertEqual(GoatChannelKind.discord.vectorAsset.layers.first?.brandFill, .fixed(hex: 0x5865F2))

        // Telegram
        let telegramBlock = try firstRegexCapture(#"export function MobileTelegramLogo[\s\S]*?return \(([\s\S]*?)\);"#, in: botChips)
        let telegramDs = try allRegexCaptures(#"\bd="([^"]+)""#, in: telegramBlock)
        XCTAssertEqual(GoatChannelKind.telegram.vectorAsset.layers.compactMap(\.rawPathData), telegramDs)
        XCTAssertNotNil(GoatChannelKind.telegram.vectorAsset.monochromeCutout)

        // All 23 MobileBotSvgChips ICON_PATHS (stroke-only 1.75 round/round)
        let iconPathsBlock = try firstRegexCapture(#"export const ICON_PATHS:[\s\S]*?=\s*\{([\s\S]*?)\n\};"#, in: botChips)
        XCTAssertEqual(GoatBotChipIconKind.allCases.count, 23)
        for kind in GoatBotChipIconKind.allCases {
            let escapedKey = NSRegularExpression.escapedPattern(for: kind.rawValue)
            let entryPattern = #"(?:""# + escapedKey + #""|"# + escapedKey + #"):\s*\[([\s\S]*?)\]"#
            let entry = try firstRegexCapture(entryPattern, in: iconPathsBlock)
            let expectedDs = try allRegexCaptures(#""([^"]+)""#, in: entry)
            let asset = kind.vectorAsset
            XCTAssertEqual(asset.layers.compactMap(\.rawPathData), expectedDs, "MobileBotSvgChips drift for \(kind.rawValue)")
            for layer in asset.layers {
                XCTAssertEqual(layer.brandFill, .none, "MobileBotSvgChips \(kind.rawValue) must be stroke-only")
                XCTAssertEqual(layer.stroke, GoatVectorStrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            }
        }
    }

    // MARK: - 2. Browser App & SurfaceUseIcons Verbatim SSOT Parity

    func testBrowserAppSurfaceUseEnginePillAndPinnedTablerParity() throws {
        // 2a. SurfaceUseIcons.tsx (mobile + web parity)
        let mobileSurface = try readRepoFile("apps/mobile/src/components/ui/SurfaceUseIcons.tsx")
        let webSurface = try readRepoFile("apps/web/src/components/icons/SurfaceUseIcons.tsx")
        let mobileComputerDs = try allRegexCaptures(#"\bd="([^"]+)""#, in: mobileSurface)
        let webComputerDs = try allRegexCaptures(#"\bd="([^"]+)""#, in: webSurface)
        XCTAssertEqual(mobileComputerDs, webComputerDs, "Mobile and web SurfaceUseIcons path lists should match")
        XCTAssertEqual(GoatBrowserAppKind.computer.vectorAsset.layers.compactMap(\.rawPathData), mobileComputerDs)
        XCTAssertEqual(GoatBrowserAppKind.browser.vectorAsset.layers.count, 8)
        XCTAssertEqual(GoatBrowserAppKind.browser.vectorAsset.layers[0].fillOpacity, 0.09, accuracy: 0.0001)
        XCTAssertEqual(GoatBrowserAppKind.computer.vectorAsset.layers[0].fillOpacity, 0.09, accuracy: 0.0001)
        XCTAssertEqual(GoatBrowserAppKind.phone.vectorAsset.layers[0].fillOpacity, 0.09, accuracy: 0.0001)

        // 2b. BrowserEnginePill.tsx (aside & ego)
        let enginePill = try readRepoFile("apps/web/src/browser/BrowserEnginePill.tsx")
        let engineDs = try allRegexCaptures(#"\bd="([^"]+)""#, in: enginePill)
        XCTAssertEqual(engineDs.count, 2)
        XCTAssertEqual(GoatBrowserAppKind.aside.vectorAsset.layers.compactMap(\.rawPathData), [engineDs[0]])
        XCTAssertEqual(GoatBrowserAppKind.ego.vectorAsset.layers.compactMap(\.rawPathData), [engineDs[1]])

        // 2c. Pinned @tabler/icons@3.44.0 browser marks manifest SHA-256 (runs on every host without node_modules)
        let tablerKinds: [GoatBrowserAppKind] = [.chrome, .safari, .arc, .edge, .firefox, .opera, .vivaldi]
        for kind in tablerKinds {
            let ds = kind.vectorAsset.layers.compactMap(\.rawPathData)
            XCTAssertFalse(ds.isEmpty, "\(kind) must define Tabler paths")
            XCTAssertFalse(ds.contains("M0 0h24v24H0z"), "\(kind) must strip empty Tabler bounding-box spacer path")
            for layer in kind.vectorAsset.layers {
                XCTAssertEqual(layer.brandFill, .none, "\(kind) Tabler outline must not be filled")
                XCTAssertEqual(layer.stroke, GoatVectorStrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
            }
        }
        let manifest = tablerKinds.map { kind in
            let ds = kind.vectorAsset.layers.compactMap(\.rawPathData).joined(separator: "||")
            return "\(kind.rawValue)|0 0 24 24|\(ds)"
        }.joined(separator: "\n")
        XCTAssertEqual(
            sha256Hex(manifest),
            "312d814ee8011504515b13c49293b966fd911bc56d7c2c11fb565bb6fdb10173",
            "Pinned @tabler/icons@3.44.0 browser outline manifest drifted"
        )
    }

    // MARK: - 3. File Entry (Pierre + Custom Sprite) & Context Chips Verbatim SSOT Parity

    func testFileEntryCustomSpriteColorsAndPinnedPierreBuiltInsParity() throws {
        // 3a. ALL 23 custom GOAT_FILE_ICON_SPRITE symbols in apps/web/src/pierre-icons.ts
        let pierreIconsTs = try readRepoFile("apps/web/src/pierre-icons.ts")
        let spriteBody = try firstRegexCapture(#"const GOAT_FILE_ICON_SPRITE = `([\s\S]*?)`;"#, in: pierreIconsTs)
        let symbolRegex = try NSRegularExpression(pattern: #"<symbol id="([^"]+)"([^>]*)>([\s\S]*?)</symbol>"#)
        let matches = symbolRegex.matches(in: spriteBody, range: NSRange(spriteBody.startIndex..., in: spriteBody))
        XCTAssertEqual(matches.count, 23, "Expected all 23 custom GOAT_FILE_ICON_SPRITE symbols")

        for match in matches {
            let id = String(spriteBody[Range(match.range(at: 1), in: spriteBody)!])
            let attrs = String(spriteBody[Range(match.range(at: 2), in: spriteBody)!])
            let body = String(spriteBody[Range(match.range(at: 3), in: spriteBody)!])
            let token = id
                .replacingOccurrences(of: "goat-file-icon-", with: "")
                .replacingOccurrences(of: "goat-tree-icon-", with: "")
            let kind = try XCTUnwrap(GoatFileEntryKind(rawValue: token), "Missing GoatFileEntryKind case for \(id)")
            let expectedVB = try parseViewBoxString(try firstRegexCapture(#"viewBox="([^"]+)""#, in: attrs))
            let expectedDs = try allRegexCaptures(#"\bd="([^"]+)""#, in: body)
            assertCGRectEqual(kind.vectorAsset.viewBox, expectedVB, "\(id) viewBox drift")
            XCTAssertEqual(kind.vectorAsset.layers.compactMap(\.rawPathData), expectedDs, "\(id) path drift")
        }

        // Verify mixed-paint pnpm mark (#f9ad00 + currentColor fallback)
        XCTAssertEqual(GoatFileEntryKind.pnpm.vectorAsset.layers[0].brandFill, .fixed(hex: 0xF9AD00))
        XCTAssertEqual(
            GoatFileEntryKind.pnpm.vectorAsset.layers[1].brandFill,
            .adaptive(lightHex: 0x84848A, darkHex: 0xADADB1)
        )

        // 3b. Verify ALL 52 ICON_COLORS in apps/web/src/components/chat/PierreEntryIcon.tsx + font -> default fallback
        let pierreEntryTsx = try readRepoFile("apps/web/src/components/chat/PierreEntryIcon.tsx")
        let colorsBlock = try firstRegexCapture(#"const ICON_COLORS:[\s\S]*?=\s*\{([\s\S]*?)\};"#, in: pierreEntryTsx)
        let colorRegex = try NSRegularExpression(
            pattern: #"^\s*([a-zA-Z0-9_]+):\s*\["(#[0-9a-fA-F]{6})",\s*"(#[0-9a-fA-F]{6})"\],"#,
            options: .anchorsMatchLines
        )
        let colorMatches = colorRegex.matches(in: colorsBlock, range: NSRange(colorsBlock.startIndex..., in: colorsBlock))
        XCTAssertEqual(colorMatches.count, 52, "Expected 52 ICON_COLORS entries in web PierreEntryIcon.tsx")

        for match in colorMatches {
            let token = String(colorsBlock[Range(match.range(at: 1), in: colorsBlock)!])
            let light = try hexValue(String(colorsBlock[Range(match.range(at: 2), in: colorsBlock)!]))
            let dark = try hexValue(String(colorsBlock[Range(match.range(at: 3), in: colorsBlock)!]))
            let kind = try XCTUnwrap(GoatFileEntryKind(rawValue: token), "Missing built-in file token \(token)")
            let firstFill = try XCTUnwrap(kind.vectorAsset.layers.first?.brandFill)
            XCTAssertEqual(
                firstFill,
                .adaptive(lightHex: light, darkHex: dark),
                "ICON_COLORS Light/Dark drift for \(token)"
            )
        }
        // `font` is absent from web ICON_COLORS and must fall through to `default` (#84848A / #ADADB1).
        XCTAssertEqual(
            GoatFileEntryKind.font.vectorAsset.layers.first?.brandFill,
            .adaptive(lightHex: 0x84848A, darkHex: 0xADADB1)
        )

        // 3c. Verify all 56 markdownFileIcons.generated.ts tokens exist in GoatFileEntryKind
        let mdGen = try readRepoFile("apps/mobile/src/lib/markdownFileIcons.generated.ts")
        let mdTokens = try allRegexCaptures(#"^\s*([a-zA-Z0-9_]+):\s*require\("#, in: mdGen)
        XCTAssertEqual(mdTokens.count, 56)
        for token in mdTokens {
            XCTAssertNotNil(GoatFileEntryKind(rawValue: token), "Missing markdownFileIcons token \(token)")
        }

        // 3d. Pinned @pierre/trees@1.0.0-beta.6 built-in 53 tokens SHA-256 lock (works without node_modules)
        let builtInKinds: [GoatFileEntryKind] = [
            .astro, .babel, .bash, .biome, .bootstrap, .browserslist, .bun, .c, .claude, .cpp,
            .css, .database, .default, .docker, .eslint, .font, .git, .go, .graphql, .html,
            .image, .javascript, .json, .markdown, .mcp, .nextjs, .npm, .oxc, .postcss, .prettier,
            .python, .react, .ruby, .rust, .sass, .stylelint, .svelte, .svg, .svgo, .swift,
            .table, .tailwind, .terraform, .text, .typescript, .vite, .vscode, .vue, .wasm, .webpack,
            .yml, .zig, .zip,
        ]
        XCTAssertEqual(builtInKinds.count, 53)
        let pierreManifest = builtInKinds.map { kind in
            let ds = kind.vectorAsset.layers.compactMap(\.rawPathData).joined(separator: "||")
            return "\(kind.rawValue)|0 0 16 16|\(ds)"
        }.joined(separator: "\n")
        XCTAssertEqual(
            sha256Hex(pierreManifest),
            "881e3bea1f650d4e45fea78310e95f3a840a8f15f97dffe7b6f4bd8c1340fc20",
            "Pinned @pierre/trees@1.0.0-beta.6 built-in 53-icon manifest drifted"
        )
    }

    func testContextChipsAndDirectoryFolderMatchCommittedSolarAndNodesSSOT() throws {
        // Verify 100% key coverage of apps/mobile/src/lib/contextChipIcons.generated.ts
        let chipGen = try readRepoFile("apps/mobile/src/lib/contextChipIcons.generated.ts")
        let keys = try allRegexCaptures(#"^\s*(?:"([^"]+)"|([a-zA-Z0-9_]+)):\s*require\("#, in: chipGen, group: 0)
        XCTAssertEqual(keys.count, 15, "Expected all 15 CONTEXT_CHIP_ICON_SOURCES keys")
        XCTAssertEqual(GoatContextChipIconKind.allCases.count, 15)

        let solarGen = try readRepoFile("apps/web/src/components/solar/solar.generated.ts")
        func solarPaths(for exportName: String) throws -> [String] {
            let line = try firstRegexCapture(#"export const "# + exportName + #": IconNode = ([^;]+);"#, in: solarGen)
            return try allRegexCaptures(#""d":"([^"]+)""#, in: line)
        }

        XCTAssertEqual(GoatFileEntryKind.directory.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "folder"))
        XCTAssertEqual(GoatContextChipIconKind.circleDashed.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "circleDashed"))
        XCTAssertEqual(GoatContextChipIconKind.film.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "clapperboardPlay"))
        XCTAssertEqual(GoatContextChipIconKind.gitMerge.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "gitGraph"))
        XCTAssertEqual(GoatContextChipIconKind.gitPullRequestArrow.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "gitPullRequest"))
        XCTAssertEqual(GoatContextChipIconKind.image.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "gallery"))
        XCTAssertEqual(GoatContextChipIconKind.messageCircle.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "chatRound"))
        XCTAssertEqual(GoatContextChipIconKind.messagesSquare.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "chatRoundDots"))
        XCTAssertEqual(GoatContextChipIconKind.mousePointerClick.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "cursorSquare"))
        XCTAssertEqual(GoatContextChipIconKind.skill.vectorAsset.layers.compactMap(\.rawPathData), try solarPaths(for: "box"))

        // Terminal prompt node from apps/web/src/components/solar/nodes.ts
        let nodesTs = try readRepoFile("apps/web/src/components/solar/nodes.ts")
        let termBlock = try firstRegexCapture(#"export const TERMINAL_PROMPT_NODE: IconNode = \[([\s\S]*?)\];"#, in: nodesTs)
        let termDs = try allRegexCaptures(#"\bd:\s*"([^"]+)""#, in: termBlock)
        XCTAssertEqual(GoatContextChipIconKind.terminal.vectorAsset.layers.compactMap(\.rawPathData), termDs)

        // Surface use context chips reuse exact BrowserAppIcon -> SurfaceUseIcons assets
        XCTAssertEqual(GoatContextChipIconKind.globe.vectorAsset, GoatBrowserAppKind.browser.vectorAsset)
        XCTAssertEqual(GoatContextChipIconKind.monitor.vectorAsset, GoatBrowserAppKind.computer.vectorAsset)
        XCTAssertEqual(GoatContextChipIconKind.smartphone.vectorAsset, GoatBrowserAppKind.phone.vectorAsset)
    }

    // MARK: - 4. Geometry, Bounds & Zero-Rect Safety Across ALL 145 Vector Glyphs

    func testAll145VectorGlyphsParseCleanlyProduceBoundedPathsAndSurviveZeroRect() {
        let sizes: [CGFloat] = [14, 16, 18, 20, 24]
        var totalChecked = 0

        func verify(_ name: String, asset: GoatSVGVectorAsset) {
            totalChecked += 1
            XCTAssertFalse(asset.layers.isEmpty, "\(name) has no layers")
            XCTAssertGreaterThan(asset.viewBox.width, 0, "\(name) invalid viewBox width")
            XCTAssertGreaterThan(asset.viewBox.height, 0, "\(name) invalid viewBox height")
            XCTAssertTrue(asset.parseIssues.isEmpty, "\(name) had SVG parse issues: \(asset.parseIssues)")
            XCTAssertTrue(asset.combinedMonochromePath(in: .zero).isEmpty, "\(name) zero-rect must be empty")

            for size in sizes {
                let rect = CGRect(x: 0, y: 0, width: size, height: size)
                let path = asset.combinedMonochromePath(in: rect)
                XCTAssertFalse(path.isEmpty, "\(name) path empty at \(size)pt")
                let bounds = path.boundingRect
                XCTAssertTrue(bounds.origin.x.isFinite && bounds.origin.y.isFinite)
                XCTAssertTrue(bounds.size.width.isFinite && bounds.size.height.isFinite)
                XCTAssertGreaterThan(bounds.width, size * 0.2, "\(name) unexpectedly tiny width at \(size)pt")
                XCTAssertGreaterThan(bounds.height, size * 0.2, "\(name) unexpectedly tiny height at \(size)pt")
                XCTAssertGreaterThanOrEqual(bounds.minX, -size * 0.2, "\(name) minX out of bounds at \(size)pt")
                XCTAssertGreaterThanOrEqual(bounds.minY, -size * 0.2, "\(name) minY out of bounds at \(size)pt")
                XCTAssertLessThanOrEqual(bounds.maxX, size * 1.2, "\(name) maxX out of bounds at \(size)pt")
                XCTAssertLessThanOrEqual(bounds.maxY, size * 1.2, "\(name) maxY out of bounds at \(size)pt")
            }
        }

        for kind in GoatProviderKind.allCases { verify("provider.\(kind.rawValue)", asset: kind.vectorAsset) }
        for kind in GoatChannelKind.allCases { verify("channel.\(kind.rawValue)", asset: kind.vectorAsset) }
        for kind in GoatBotChipIconKind.allCases { verify("botChip.\(kind.rawValue)", asset: kind.vectorAsset) }
        for kind in GoatBrowserAppKind.allCases { verify("browser.\(kind.rawValue)", asset: kind.vectorAsset) }
        for kind in GoatFileEntryKind.allCases { verify("file.\(kind.rawValue)", asset: kind.vectorAsset) }
        for kind in GoatContextChipIconKind.allCases { verify("chip.\(kind.rawValue)", asset: kind.vectorAsset) }

        XCTAssertEqual(totalChecked, 145, "Expected 15 providers + 3 channels + 23 bot chips + 12 browsers + 77 files + 15 chips = 145 glyphs")
    }

    // MARK: - 5. Resolver Tests (Browser, Pierre vs Markdown File Entry, Context Chips)

    func testBrowserAndFileEntryResolversMatchCanonicalRules() {
        // Browser & Surface resolution
        XCTAssertEqual(GoatBrowserAppKind.resolve("Google Chrome"), .chrome)
        XCTAssertEqual(GoatBrowserAppKind.resolve("com.google.Chrome"), .chrome)
        XCTAssertEqual(GoatBrowserAppKind.resolve("Safari"), .safari)
        XCTAssertEqual(GoatBrowserAppKind.resolve("com.apple.Safari"), .safari)
        XCTAssertEqual(GoatBrowserAppKind.resolve("Arc"), .arc)
        XCTAssertEqual(GoatBrowserAppKind.resolve("company.thebrowser.Browser"), .arc)
        XCTAssertEqual(GoatBrowserAppKind.resolve("Microsoft Edge"), .edge)
        XCTAssertEqual(GoatBrowserAppKind.resolve("Firefox"), .firefox)
        XCTAssertEqual(GoatBrowserAppKind.resolve("Opera"), .opera)
        XCTAssertEqual(GoatBrowserAppKind.resolve("Vivaldi"), .vivaldi)
        XCTAssertEqual(GoatBrowserAppKind.resolve("aside"), .aside)
        XCTAssertEqual(GoatBrowserAppKind.resolve("ego"), .ego)
        XCTAssertEqual(GoatBrowserAppKind.resolve("computer"), .computer)
        XCTAssertEqual(GoatBrowserAppKind.resolve("phone"), .phone)
        // Brave and unknown fall back cleanly to bespoke GOAT BrowserUseIcon (no fabricated SVG).
        XCTAssertEqual(GoatBrowserAppKind.resolve("Brave Browser"), .browser)
        XCTAssertEqual(GoatBrowserAppKind.resolve(nil), .browser)
        XCTAssertEqual(GoatBrowserAppKind.resolve("unknown-browser"), .browser)

        // Pierre resolver vs Markdown resolver explicit parity
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "Sources/DesignSystem", kind: .directory), .directory)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "apps/mobile-ios/Sources/App.swift:42:8"), .swift)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "Cargo.toml"), .toml)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "AGENTS.md"), .agents)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "pnpm-lock.yaml"), .pnpm)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "tsconfig.app.json"), .typescript)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "report.pdf"), .pdf)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "metrics.csv"), .spreadsheet)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "photo.heic"), .image)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "Main.kt"), .kotlin)
        XCTAssertEqual(GoatFileEntryKind.resolvePierre(path: "changes.patch"), .diff)

        XCTAssertEqual(GoatFileEntryKind.resolveMarkdown(path: "metrics.csv"), .table)
        XCTAssertEqual(GoatFileEntryKind.resolveMarkdown(path: "report.pdf"), .default)
        XCTAssertEqual(GoatFileEntryKind.resolveMarkdown(path: "photo.heic"), .default)
        XCTAssertEqual(GoatFileEntryKind.resolveMarkdown(path: "clip.mp4"), .video)
        XCTAssertEqual(GoatFileEntryKind.resolveMarkdown(path: "src/index.tsx"), .react)

        // Context chip resolver
        for kind in GoatContextChipIconKind.allCases {
            XCTAssertEqual(GoatContextChipIconKind.resolve(kind.rawValue), kind)
        }
        XCTAssertNil(GoatContextChipIconKind.resolve("nonexistent-chip"))
    }

    // MARK: - 6. Opt-In 2x Light & Dark Master SVG Contact Sheet (for visual inspection)

    @MainActor
    func testOptInRenderMasterSVGContactSheet() throws {
        guard let outputPath = ProcessInfo.processInfo.environment["GOAT_WAVE11D_CONTACT_SHEET_PATH"],
              !outputPath.isEmpty else {
            return
        }
        #if canImport(AppKit)
        let sheet = HStack(alignment: .top, spacing: 24) {
            masterColumn(title: "LIGHT — Verbatim Official SVG Pack (145 Glyphs)", palette: .light, scheme: .light)
            masterColumn(title: "DARK — Verbatim Official SVG Pack (145 Glyphs)", palette: .dark, scheme: .dark)
        }
        .padding(24)
        .background(GoatColorPalette.light.border.color)

        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else {
            XCTFail("ImageRenderer failed to produce CGImage for Master SVG Contact Sheet")
            return
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("Failed to encode Master SVG Contact Sheet PNG")
            return
        }
        let url = URL(fileURLWithPath: outputPath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: url)
        #endif
    }

    @MainActor
    private func masterColumn(title: String, palette: GoatColorPalette, scheme: ColorScheme) -> some View {
        let gridColumns = Array(repeating: GridItem(.fixed(82), spacing: 8), count: 7)
        return VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.foreground.color)

            sectionHeader("Providers (15 — Mono + Brand)", palette: palette)
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(GoatProviderKind.allCases, id: \.self) { kind in
                    cell(label: kind.displayName, palette: palette) {
                        HStack(spacing: 6) {
                            GoatProviderGlyph(kind: kind, size: 18, renderingMode: .monochrome)
                                .foregroundStyle(palette.icon.color)
                            GoatProviderGlyph(kind: kind, size: 18, renderingMode: .brand)
                        }
                    }
                }
            }

            sectionHeader("Channels (3 — Mono + Brand) & Browsers / Surfaces (12 — Mono + Brand)", palette: palette)
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(GoatChannelKind.allCases, id: \.self) { kind in
                    cell(label: kind.displayName, palette: palette) {
                        HStack(spacing: 6) {
                            GoatChannelGlyph(channel: kind, size: 18, renderingMode: .monochrome)
                                .foregroundStyle(palette.icon.color)
                            GoatChannelGlyph(channel: kind, size: 18, renderingMode: .brand)
                        }
                    }
                }
                ForEach(GoatBrowserAppKind.allCases, id: \.self) { kind in
                    cell(label: kind.displayName, palette: palette) {
                        HStack(spacing: 6) {
                            GoatBrowserAppGlyph(kind: kind, size: 18, renderingMode: .monochrome)
                                .foregroundStyle(palette.icon.color)
                            GoatBrowserAppGlyph(kind: kind, size: 18, renderingMode: .brand)
                        }
                    }
                }
            }

            sectionHeader("Context Chips (15) & MobileBotSvgChips (23)", palette: palette)
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(GoatContextChipIconKind.allCases, id: \.self) { kind in
                    cell(label: kind.displayName, palette: palette) {
                        GoatContextChipGlyph(kind: kind, size: 18, renderingMode: .monochrome)
                            .foregroundStyle(palette.icon.color)
                    }
                }
                ForEach(GoatBotChipIconKind.allCases, id: \.self) { kind in
                    cell(label: kind.displayName, palette: palette) {
                        GoatBotChipGlyph(kind: kind, size: 18, renderingMode: .monochrome)
                            .foregroundStyle(palette.icon.color)
                    }
                }
            }

            sectionHeader("File & Directory Entries (77 — Mono + Brand Pierre)", palette: palette)
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(GoatFileEntryKind.allCases, id: \.self) { kind in
                    cell(label: kind.displayName, palette: palette) {
                        HStack(spacing: 6) {
                            GoatFileEntryGlyph(kind: kind, size: 16, renderingMode: .monochrome)
                                .foregroundStyle(palette.icon.color)
                            GoatFileEntryGlyph(kind: kind, size: 16, renderingMode: .brand)
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 660)
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .environment(\.goatPalette, palette)
        .environment(\.colorScheme, scheme)
    }

    @MainActor
    private func sectionHeader(_ text: String, palette: GoatColorPalette) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(palette.foregroundMuted.color)
    }

    @MainActor
    private func cell<Content: View>(
        label: String,
        palette: GoatColorPalette,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 4) {
            content()
                .frame(height: 22)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(palette.foregroundMuted.color)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(width: 82, height: 42)
        .background(palette.groupedCard.color)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
