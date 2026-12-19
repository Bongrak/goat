import Foundation

/// Terminal output captured from a thread's terminal for staging into the thread composer
/// (RN `features/terminal/TerminalContextSheet.tsx`, `packages/contracts/src/composerContext.ts:48`).
public struct ComposerTerminalOutputPayload: Sendable, Equatable {
    /// RN `COMPOSER_CONTEXT_TERMINAL_TEXT_MAX_CHARS = 64_000`.
    public static let maxCharacters = 64_000
    /// RN `createPastedTextComposerAttachment` (`lib/composerImages.ts:78`).
    public static let mimeType = "text/plain;charset=utf-8"

    public let terminalID: String
    public let terminalLabel: String
    public let text: String
    /// Optional 1-based visible line range captured from the terminal buffer.
    public let lineRange: ClosedRange<Int>?

    public init(
        terminalID: String = "default",
        terminalLabel: String = "Terminal",
        text: String,
        lineRange: ClosedRange<Int>? = nil
    ) {
        self.terminalID = terminalID
        self.terminalLabel = terminalLabel
        self.text = text
        self.lineRange = lineRange
    }

    /// RN `TerminalContextSheet.tsx:42-48` display wording.
    public var displayLabel: String {
        ""
    }

    /// Deterministic plain-text filename derived from the terminal label and optional line range.
    public var fileName: String {
        ""
    }
}

/// Validation or I/O failure when staging terminal output as a composer attachment.
public enum ComposerTerminalOutputError: LocalizedError, Sendable, Equatable {
    case emptyOutput
    case exceedsCharacterLimit(max: Int)
    case attachmentLimitReached(max: Int)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyOutput:
            return "Terminal output is empty."
        case .exceedsCharacterLimit:
            return "Select fewer lines to fit the context limit."
        case .attachmentLimitReached(let max):
            return "You can attach up to \(max) attachments per message."
        case .writeFailed(let detail):
            return "Could not stage terminal output: \(detail)"
        }
    }
}

extension ComposerDraftStore {
    /// Stages terminal output as a durable UTF-8 `.txt` attachment on the thread's draft so Terminal's
    /// "Attach output" works whether or not `ThreadDetailViewModel` is currently mounted.
    @discardableResult
    public func attachTerminalOutput(
        _ payload: ComposerTerminalOutputPayload,
        environmentID: String?,
        threadID: String,
        now: Date = Date()
    ) throws -> ComposerAttachmentItem {
        _ = payload
        _ = environmentID
        _ = threadID
        _ = now
        throw ComposerTerminalOutputError.writeFailed("seam")
    }
}

extension ThreadDetailViewModel {
    /// Stages terminal output directly onto this thread's composer (persisting through `draftStore` when available,
    /// or staging into the app staging folder for memory-only view models).
    @discardableResult
    public func attachTerminalOutput(
        _ payload: ComposerTerminalOutputPayload,
        stagingDirectory: URL? = nil
    ) throws -> ComposerAttachmentItem {
        _ = payload
        _ = stagingDirectory
        throw ComposerTerminalOutputError.writeFailed("seam")
    }
}
