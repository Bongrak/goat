import SwiftUI

/// Compact fleet health summary card using monochrome tabular numerals (PHIL-03, PHIL-07).
/// Chromatic warning tint appears only when `pausedAgentCount > 0`.
public struct FleetSummaryMetricsCard: View {
    @Environment(\.goatPalette) private var palette
    public let snapshot: FleetControlSnapshot

    public init(snapshot: FleetControlSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        HStack(spacing: 12) {
            metricColumn(label: "Running", count: snapshot.runningAgentCount, tint: palette.foreground.color)
            Divider().frame(height: 30).overlay(palette.border.color)
            metricColumn(
                label: "Paused",
                count: snapshot.pausedAgentCount,
                tint: snapshot.pausedAgentCount > 0 ? palette.warning.color : palette.foregroundMuted.color
            )
            Divider().frame(height: 30).overlay(palette.border.color)
            metricColumn(label: "Active Schedules", count: snapshot.activeRoutineCount, tint: palette.foreground.color)
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity)
        .goatCardStyle(palette)
    }

    private func metricColumn(label: String, count: Int, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(.headline)
                .foregroundStyle(tint)
                .goatTabularDigits()
            Text(label)
                .font(.caption)
                .foregroundStyle(palette.foregroundMuted.color)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(count) \(label)")
    }
}

/// Interactive agent row card obeying PHIL-01..05:
/// - Default `.running` state is silent (no green dot or green "Running" badge).
/// - Exception states (`Paused`, `Needs Attention`, `Idle`, `Offline`) surface with icon + text.
/// - Zero nested capsule pill soup ("Mine"/"Team Fleet" folded cleanly into inline metadata).
public struct FleetAgentCardView: View {
    @Environment(\.goatPalette) private var palette
    public let agent: FleetAgentItem
    public let isBusy: Bool
    public let onTogglePause: () -> Void

    public init(agent: FleetAgentItem, isBusy: Bool, onTogglePause: @escaping () -> Void) {
        self.agent = agent
        self.isBusy = isBusy
        self.onTogglePause = onTogglePause
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(agent.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.foreground.color)
                    Text(agent.roleSummary)
                        .font(.footnote)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)

                // PHIL-02: Running is silent; surface only non-running exception states with icon + label
                if agent.showsExceptionStatusBadge {
                    HStack(spacing: 4) {
                        Image(systemName: exceptionSymbol)
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(agent.status.rawValue)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(exceptionColor)
                }
            }

            HStack(spacing: 8) {
                Text(metadataLine)
                    .font(.footnote)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(action: onTogglePause) {
                    HStack(spacing: 5) {
                        Image(systemName: agent.isPaused ? "play.fill" : "pause.fill")
                            .font(.caption.weight(.semibold))
                        Text(agent.isPaused ? "Resume" : "Pause")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(palette.foreground.color)
                    .opacity(isBusy ? 0.4 : 1.0)
                    .frame(minWidth: 84, minHeight: GoatTokens.Layout.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel(agent.isPaused ? "Resume \(agent.name)" : "Pause \(agent.name)")
                .accessibilityHint(
                    agent.isPaused
                        ? "Resumes \(agent.name) on \(agent.machineName)."
                        : (agent.activeRunsCount > 0
                            ? "Prompts for confirmation before pausing and draining active runs."
                            : "Pauses \(agent.name) on \(agent.machineName).")
                )
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
        .accessibilityElement(children: .contain)
    }

    private var metadataLine: String {
        let base = "\(agent.machineName) · \(agent.modelLabel) · \(agent.activeRunsCount) runs"
        return agent.isMyAgent ? base : "\(base) · \(agent.ownerLabel)"
    }

    private var exceptionSymbol: String {
        switch agent.status {
        case .running: return "circle"
        case .paused: return "pause.circle"
        case .needsAttention: return "exclamationmark.triangle"
        case .idle: return "moon"
        case .offline: return "wifi.slash"
        }
    }

    private var exceptionColor: Color {
        switch agent.status {
        case .running:
            return palette.foregroundMuted.color
        case .paused, .needsAttention:
            return palette.warning.color
        case .idle, .offline:
            return palette.foregroundMuted.color
        }
    }
}

/// Scheduled routine card obeying PHIL-01..05:
/// - Active schedules stay silent (no always-on green "Active" badge); only paused/failed surface.
/// - Invariant 2-slot action bar (`Pause`/`Resume` + `Run Now` dimmed in place when paused).
public struct FleetRoutineCardView: View {
    @Environment(\.goatPalette) private var palette
    public let routine: ScheduledRoutineItem
    public let isBusy: Bool
    public let onTogglePause: () -> Void
    public let onTriggerNow: () -> Void

    public init(
        routine: ScheduledRoutineItem,
        isBusy: Bool,
        onTogglePause: @escaping () -> Void,
        onTriggerNow: @escaping () -> Void
    ) {
        self.routine = routine
        self.isBusy = isBusy
        self.onTogglePause = onTogglePause
        self.onTriggerNow = onTriggerNow
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(routine.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.foreground.color)
                Spacer(minLength: 6)
                if routine.showsExceptionStatusBadge {
                    HStack(spacing: 4) {
                        Image(systemName: routine.status == .failed ? "exclamationmark.triangle" : "pause.circle")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(routine.status.rawValue)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(routine.status == .failed ? palette.danger.color : palette.warning.color)
                }
            }

            Text("\(routine.botName) on \(routine.machineName) · \(routine.cadenceLabel)")
                .font(.footnote)
                .foregroundStyle(palette.foregroundMuted.color)
                .goatTabularDigits()

            Text("Next: \(routine.nextRunLabel) · Last: \(routine.lastOutcomeLabel)")
                .font(.footnote)
                .foregroundStyle(palette.foregroundMuted.color)
                .goatTabularDigits()
                .lineLimit(1)

            Divider().overlay(palette.border.color)

            // PHIL-04 & PHIL-05: Invariant 2-slot action bar
            HStack(spacing: 8) {
                Button(action: onTogglePause) {
                    HStack(spacing: 6) {
                        Image(systemName: routine.isPaused ? "play.fill" : "pause.fill")
                            .font(.caption.weight(.semibold))
                        Text(routine.isPaused ? "Resume" : "Pause")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(palette.foreground.color)
                    .opacity(isBusy ? 0.4 : 1.0)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel(routine.isPaused ? "Resume schedule \(routine.name)" : "Pause schedule \(routine.name)")

                Divider().frame(height: 20).overlay(palette.border.color)

                Button(action: onTriggerNow) {
                    HStack(spacing: 6) {
                        Image(systemName: "play.circle")
                            .font(.caption.weight(.semibold))
                        Text("Run Now")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(palette.foreground.color)
                    .opacity(isBusy || routine.isPaused ? 0.35 : 1.0)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isBusy || routine.isPaused)
                .accessibilityLabel("Run \(routine.name) now")
                .accessibilityHint(
                    routine.isPaused
                        ? "Resume this schedule before running immediately."
                        : "Prompts for confirmation before triggering an immediate run."
                )
            }
        }
        .padding(GoatTokens.Layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .goatCardStyle(palette)
        .accessibilityElement(children: .contain)
    }
}
