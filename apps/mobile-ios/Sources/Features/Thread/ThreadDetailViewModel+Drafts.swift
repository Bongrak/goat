import Foundation

/// Composer draft persistence (P5B2-01, U3-15): restore on open, save on change, flush on background.
extension ThreadDetailViewModel {
    var draftKey: String { ComposerDraftStore.key(environmentID: machineID, threadID: threadID) }

    /// Restores the stored draft; attachments whose staged file is gone are dropped.
    func restoreDraft() {
        draftPersistenceError = draftStore?.lastWriteError
        guard let record = draftStore?.draft(for: draftKey) else { return }
        isRestoringDraft = true
        defer { isRestoringDraft = false }
        draftText = record.text
        stagedAttachments = record.attachmentItems.filter { item in
            guard let url = URL(string: item.localURI), url.isFileURL else { return false }
            return FileManager.default.fileExists(atPath: url.path)
        }
    }

    func persistDraft() {
        guard !isRestoringDraft, let draftStore else { return }
        draftStore.setDraft(draftText, attachments: stagedAttachments, for: draftKey)
        draftPersistenceError = draftStore.lastWriteError
    }

    /// Writes pending draft changes now (the app leaving the foreground, RN use-composer-drafts.ts:768-795).
    public func flushDraft() {
        draftStore?.flush()
    }

    /// Mirrors background save failures into the composer without waiting for another edit.
    func observeDraftStoreErrors() {
        guard let draftStore else { return }
        NotificationCenter.default.addObserver(
            forName: ComposerDraftStore.errorDidChangeNotification,
            object: draftStore,
            queue: nil
        ) { [weak self] _ in
            let message = draftStore.lastWriteError
            Task { @MainActor [weak self] in
                self?.draftPersistenceError = message
            }
        }
    }

    /// Keeps saved attachment copies while a send or an outbox entry reads them.
    func pinDraftAttachments(_ attachments: [ComposerAttachmentItem]) {
        draftStore?.pinAttachments(attachments.map(\.id), for: draftKey)
    }

    func unpinDraftAttachments(_ attachments: [ComposerAttachmentItem]) {
        draftStore?.unpinAttachments(attachments.map(\.id), for: draftKey)
    }
}
