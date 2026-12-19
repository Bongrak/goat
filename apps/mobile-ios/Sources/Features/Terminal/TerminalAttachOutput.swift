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
        nil
    }
}
