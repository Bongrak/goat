import Foundation

/// Terminal's Attach output (RN TerminalOverlayControls.tsx:245-251): the session's output becomes a `.txt` attachment
/// on its thread's draft.
@MainActor
enum TerminalAttachOutput {
    @discardableResult
    static func attach(
        sessionID: String,
        label: String,
        lines: [String],
        thread: GoatThreadRef,
        store: ComposerDraftStore = .live
    ) throws -> ComposerAttachmentItem? {
        let payload = ComposerTerminalOutputPayload(
            terminalID: sessionID,
            terminalLabel: label,
            text: lines.joined(separator: "\n")
        )
        return try store.attachTerminalOutput(
            payload,
            environmentID: thread.environmentId.isEmpty ? nil : thread.environmentId,
            threadID: thread.threadId
        )
    }
}
