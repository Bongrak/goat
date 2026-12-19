import Foundation
import Observation

/// State and attachment validation for `ThreadReviewCommentSheet`
/// (RN `ReviewCommentComposerSheet.tsx:98-221`).
@MainActor
@Observable
public final class ThreadReviewCommentViewModel {
    public static let maxAttachments = 100
    public static let maxImageBytes = 10 * 1024 * 1024

    public let thread: GoatThreadRef
    private let client: any GoatCoreClientProtocol

    public var commentText: String = ""
    public private(set) var attachments: [ThreadReviewCommentImageAttachment] = []
    public private(set) var isSubmitting: Bool = false
    public var errorMessage: String?

    public init(thread: GoatThreadRef, client: any GoatCoreClientProtocol) {
        self.thread = thread
        self.client = client
    }

    public func canSubmit(target: ReviewCommentTarget?) -> Bool {
        target != nil
            && !commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isSubmitting
    }

    public var remainingAttachmentSlots: Int {
        max(0, Self.maxAttachments - attachments.count)
    }

    public func addImages(_ newImages: [ThreadReviewCommentImageAttachment]) {
        guard !newImages.isEmpty else { return }
        errorMessage = nil
        for image in newImages {
            guard !image.data.isEmpty else { continue }
            if image.byteCount > Self.maxImageBytes {
                errorMessage = "\(image.filename) exceeds the 10 MB image limit."
                continue
            }
            if attachments.count >= Self.maxAttachments {
                errorMessage = "You can attach up to \(Self.maxAttachments) files per message or question response."
                break
            }
            attachments.append(image)
        }
    }

    public func pasteImages(_ imageDatas: [Data]) {
        guard !imageDatas.isEmpty else { return }
        let built = imageDatas.enumerated().compactMap { index, data -> ThreadReviewCommentImageAttachment? in
            guard !data.isEmpty else { return nil }
            let (mime, ext) = Self.detectImageFormat(data)
            return ThreadReviewCommentImageAttachment(
                filename: "pasted-image-\(attachments.count + index + 1).\(ext)",
                mimeType: mime,
                data: data
            )
        }
        guard !built.isEmpty else {
            errorMessage = "Could not paste image"
            return
        }
        addImages(built)
    }

    public func removeAttachment(id: String) {
        attachments.removeAll { $0.id == id }
    }

    @discardableResult
    public func submit(target: ReviewCommentTarget) async -> Bool {
        let trimmed = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSubmitting else { return false }
        isSubmitting = true
        errorMessage = nil
        let formatted = ReviewCommentFormatter.formatCommentContext(target: target, comment: trimmed)
        do {
            try await client.appendReviewCommentDraft(
                thread: thread,
                formattedComment: formatted,
                attachments: attachments
            )
            attachments = []
            isSubmitting = false
            return true
        } catch is CancellationError {
            isSubmitting = false
            return false
        } catch {
            isSubmitting = false
            errorMessage = error.localizedDescription
            return false
        }
    }

    static func detectImageFormat(_ data: Data) -> (mimeType: String, fileExtension: String) {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count >= 4, bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 {
            return ("image/png", "png")
        }
        if bytes.count >= 3, bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF {
            return ("image/jpeg", "jpg")
        }
        if bytes.count >= 4, bytes[0] == 0x47, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x38 {
            return ("image/gif", "gif")
        }
        if bytes.count >= 12,
           bytes[0] == 0x52, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x46,
           bytes[8] == 0x57, bytes[9] == 0x45, bytes[10] == 0x42, bytes[11] == 0x50 {
            return ("image/webp", "webp")
        }
        return ("image/png", "png")
    }
}
