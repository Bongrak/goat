import SwiftUI

/// RN `ThreadListV2PendingRow` for a draft (`thread-list-v2-items.tsx:150-290`): the title with an amber Draft tag,
/// then project · branch · machine. Tap opens the draft; swipe and the long-press menu offer Discard.
struct ThreadPendingDraftRow: View {
    @Environment(\.goatPalette) private var palette
    let draft: NewTaskPendingDraft
    let projectTitle: String?
    /// RN shows the machine only when more than one environment is saved.
    let machineLabel: String?
    let onOpen: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(draft.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 10))
                    Text("Draft")
                        .font(.caption)
                }
                .foregroundStyle(palette.warning.color)
                .accessibilityHidden(true)
            }
            if let meta {
                meta
                    .font(.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: GoatTokens.Layout.minTouchTarget, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default) { onOpen() }
        .accessibilityAction(named: Text("Discard")) { onDiscard() }
        .contextMenu {
            Button(role: .destructive, action: onDiscard) { Label("Discard", systemImage: "trash") }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive, action: onDiscard) { Label("Discard", systemImage: "trash") }
                .tint(palette.danger.color)
                .accessibilityLabel("Discard \(draft.title)")
        }
    }

    private var meta: Text? {
        var parts: [Text] = []
        if let projectTitle, !projectTitle.isEmpty { parts.append(Text(projectTitle)) }
        if let branch = draft.branch, !branch.isEmpty { parts.append(Text(branch).font(.caption.monospaced())) }
        if let machineLabel, !machineLabel.isEmpty {
            parts.append(Text(machineLabel).foregroundStyle(palette.iconMuted.color))
        }
        guard var line = parts.first else { return nil }
        for part in parts.dropFirst() { line = line + Text(" · ") + part }
        return line
    }

    private var accessibilityLabel: String {
        ["\(draft.title), draft", projectTitle, draft.branch, machineLabel]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
