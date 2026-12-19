import Foundation

/// One-shot request for the composer editor to take focus and place the caret
/// (RN `ThreadDetailScreen.tsx:1372-1381`, used by feed actions such as "Use template").
public struct ComposerFocusRequest: Equatable, Sendable {
    public enum Selection: Equatable, Sendable {
        case preserve
        case end
        case utf16Offset(Int)
    }

    public let id: UInt64
    public let selection: Selection

    public init(id: UInt64, selection: Selection = .end) {
        self.id = id
        self.selection = selection
    }
}

/// Resolves a focus request's desired selection into a clamped UTF-16 offset for `UITextView.selectedRange`.
public enum ComposerFocusSelectionResolver {
    public static func utf16Offset(for selection: ComposerFocusRequest.Selection, text: String) -> Int? {
        _ = selection
        _ = text
        return nil
    }
}

extension ThreadDetailViewModel {
    /// Requests that the composer editor become first responder and place the caret per `selection`.
    public func requestComposerFocus(selection: ComposerFocusRequest.Selection = .end) {
        _ = selection
    }

    /// Marks the focus request with `id` as handled without clearing a newer request queued meanwhile.
    public func consumeComposerFocusRequest(id: UInt64) {
        _ = id
    }

    /// Feed lane convenience for "Use template": appends the template prompt and focuses the composer at the end
    /// (RN `ThreadDetailScreen.tsx:1372-1381`).
    public func applyArtifactTemplate(_ template: ThreadArtifactTemplate) {
        _ = template
    }
}
