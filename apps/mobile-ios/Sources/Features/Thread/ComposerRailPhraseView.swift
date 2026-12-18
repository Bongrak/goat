import SwiftUI
import UniformTypeIdentifiers

/// Icon-only permission / execution mode cue for the closed composer rail (`PHIL-02`).
enum ComposerModeCue {
    static func symbolName(for modeLabel: String?) -> String {
        switch modeLabel {
        case AgentExecutionMode.plan.rawValue:
            return "list.bullet.clipboard"
        case AgentExecutionMode.ask.rawValue:
            return "lock.shield"
        default:
            return "checkmark.shield"
        }
    }

    static func isDefaultMode(_ modeLabel: String?) -> Bool {
        modeLabel == nil
    }
}

/// The closed composer rail's fused model phrase: `[⚡] [provider] Model Effort-or-∞ [mode icon] [▾]`.
/// Default values stay silent: no bolt at Standard speed, icon-only permission cue (`PHIL-02`, `PHIL-06`).
struct ComposerRailPhraseView: View {
    @Environment(\.goatPalette) private var palette
    let phrase: ComposerRailPhrase
    var iconOnly: Bool = false

    private var showsModeIcon: Bool {
        !iconOnly || !ComposerModeCue.isDefaultMode(phrase.modeLabel)
    }

    private var isNonDefaultMode: Bool {
        !ComposerModeCue.isDefaultMode(phrase.modeLabel)
    }

    var body: some View {
        HStack(spacing: iconOnly ? 4 : 5) {
            if phrase.boltCount > 0 {
                ComposerSpeedGlyph(level: phrase.boltCount >= 2 ? .ultrafast : .fast, size: 11)
            }
            if phrase.providerLabel != nil || iconOnly {
                GoatProviderGlyph(
                    provider: phrase.providerLabel,
                    size: iconOnly ? 16 : 14,
                    renderingMode: .monochrome,
                    decorative: true
                )
                .foregroundStyle(palette.icon.color)
            }
            if !iconOnly {
                Text(phrase.modelLabel)
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let effort = phrase.effortLabel {
                    Text(effort)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(1)
                }
            } else if phrase.isPersistent {
                Image(systemName: "infinity")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
            if showsModeIcon {
                Image(systemName: ComposerModeCue.symbolName(for: phrase.modeLabel))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isNonDefaultMode ? palette.icon.color : palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(palette.iconMuted.color)
        }
        .padding(.horizontal, iconOnly ? 6 : 8)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .contentShape(Rectangle())
    }
}
