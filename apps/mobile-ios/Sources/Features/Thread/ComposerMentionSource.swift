import SwiftUI

/// Composer @ mentions (P5B2-03, RN ThreadComposer.tsx:209,381 + use-composer-command-menu.ts:771-916) through lane
/// 12B's trigger engine and ComposerTriggerMenuView (PR #6538). Native supplies Files & folders from
/// client.searchFiles. Capabilities, skills, apps, threads and models are not ported yet (no native data or
/// context seam), so their category rows are left out instead of shown inert.
public enum ComposerMentionSource {
    /// 12B's bare-@ categories that have no native source yet.
    public static let unsupportedCategoryIDs: Set<String> = ["category:skill", "category:app", "category:thread"]

    public static func fileCandidates(_ matches: [FileSearchMatchItem]) -> [ComposerTriggerCandidate] {
        matches.map { match in
            let parent = (match.path as NSString).deletingLastPathComponent
            return ComposerTriggerCandidate(
                id: "file:\(match.path)",
                kind: .file,
                title: match.name,
                subtitle: parent.isEmpty ? nil : parent,
                symbol: match.kind == .directory ? "folder" : "doc",
                aliases: [match.path],
                action: .insert(serializeComposerFileLink(match.path))
            )
        }
    }

    /// Rows for an @ trigger with the unsupported categories removed.
    public static func rows(trigger: ComposerTrigger, candidates: [ComposerTriggerCandidate]) -> [ComposerTriggerRow] {
        rankComposerTriggerRows(trigger: trigger, candidates: candidates)
            .filter { !unsupportedCategoryIDs.contains($0.id) }
    }

    /// The active @ (path) trigger at the caret, if any.
    public static func mentionTrigger(text: String, cursorUTF16: Int) -> ComposerTrigger? {
        guard let trigger = detectComposerTrigger(text: text, cursorUTF16: cursorUTF16), trigger.kind == .path else { return nil }
        return trigger
    }

    /// The query sent to file search: the typed text without a leading "file:" prefix.
    public static func fileQuery(for trigger: ComposerTrigger) -> String {
        let parsed = parseMentionQuery(trigger.query)
        return parsed.prefix == nil || parsed.prefix == .file ? parsed.query : ""
    }
}

/// Mounts 12B's ComposerTriggerMenuView above the capsule while an @ trigger is active.
struct ComposerMentionMenu: View {
    @Bindable var viewModel: ThreadDetailViewModel
    let cursorUTF16: Int
    let onApply: (_ text: String, _ cursorUTF16: Int) -> Void
    @State private var candidates: [ComposerTriggerCandidate] = []
    @State private var isLoading = false
    @State private var dismissedStart: Int?

    private var trigger: ComposerTrigger? {
        ComposerMentionSource.mentionTrigger(text: viewModel.draftText, cursorUTF16: cursorUTF16)
    }

    var body: some View {
        Group {
            if let trigger, trigger.rangeStart != dismissedStart {
                ComposerTriggerMenuView(
                    kind: trigger.kind,
                    rows: ComposerMentionSource.rows(trigger: trigger, candidates: candidates),
                    emptyMessage: composerTriggerEmptyMessage(kind: trigger.kind, isLoading: isLoading, query: trigger.query),
                    onSelect: { row in
                        let applied = applyComposerTriggerAction(row.action, trigger: trigger, text: viewModel.draftText)
                        onApply(applied.text, applied.cursorUTF16)
                    },
                    onDismiss: { dismissedStart = trigger.rangeStart }
                )
                .task(id: ComposerMentionSource.fileQuery(for: trigger)) {
                    await loadFiles(query: ComposerMentionSource.fileQuery(for: trigger))
                }
            }
        }
        // A dismissed menu comes back once its trigger ends (deleted or completed).
        .onChange(of: trigger?.rangeStart) { _, start in
            if start == nil { dismissedStart = nil }
        }
    }

    private func loadFiles(query: String) async {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            candidates = []
            return
        }
        // Results of an earlier query are never selectable while the new one loads.
        candidates = []
        isLoading = true
        defer { isLoading = false }
        let matches = (try? await viewModel.client.searchFiles(threadID: viewModel.threadID, query: query, limit: 20)) ?? []
        guard !Task.isCancelled else { return }
        candidates = ComposerMentionSource.fileCandidates(matches)
    }
}
