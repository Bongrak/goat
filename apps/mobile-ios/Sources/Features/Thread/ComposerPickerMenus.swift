import SwiftUI

/// Speed choices as one native menu with two-line rows; the flat menu row marks its choice with `✓` (`PHIL-05`).
struct ComposerSpeedMenu<Label: View>: View {
    @Binding var state: ComposerPickerState
    @ViewBuilder let label: () -> Label

    var body: some View {
        Menu {
            ForEach(state.availableSpeeds) { level in
                Toggle(isOn: Binding(get: { state.extras.speed == level }, set: { if $0 { state.setSpeed(level) } })) {
                    Text(level.rawValue)
                    Text(level.subtitle)
                }
            }
        } label: {
            label()
        }
        .menuOrder(.fixed)
    }
}

/// Execution mode as one native menu with two-line rows; the flat menu row marks its choice with `✓`.
struct ComposerModeMenu<Label: View>: View {
    @Binding var state: ComposerPickerState
    @ViewBuilder let label: () -> Label

    var body: some View {
        Menu {
            ForEach(AgentExecutionMode.allCases) { mode in
                Toggle(isOn: Binding(get: { state.config.mode == mode }, set: { if $0 { state.setMode(mode) } })) {
                    Text(mode.rawValue)
                    Text(mode.subtitle)
                }
            }
        } label: {
            label()
        }
        .menuOrder(.fixed)
    }
}

/// One hairline row of dropdowns: Speed on the left, Mode on the right (`PHIL-05` single grammar).
struct ComposerPickerFooter: View {
    @Environment(\.goatPalette) private var palette
    @Binding var state: ComposerPickerState

    var body: some View {
        HStack(spacing: 8) {
            if state.showsSpeedControl {
                ComposerSpeedMenu(state: $state) {
                    trigger(label: state.extras.speed.rawValue, accessibility: "Speed, \(state.extras.speed.rawValue)") {
                        ComposerSpeedGlyph(level: state.extras.speed, size: 12)
                    }
                }
            }
            Spacer(minLength: 0)
            ComposerModeMenu(state: $state) {
                trigger(label: state.config.mode.rawValue, accessibility: "Mode, \(state.config.mode.rawValue)") {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.iconMuted.color)
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.hairlineColor).frame(height: GoatTokens.Layout.hairlineWidth)
        }
    }

    private func trigger<Icon: View>(
        label: String,
        accessibility: String,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        HStack(spacing: 6) {
            icon()
            Text(label)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.foregroundMuted.color)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.iconMuted.color)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
        .accessibilityAddTraits(.isButton)
    }
}
