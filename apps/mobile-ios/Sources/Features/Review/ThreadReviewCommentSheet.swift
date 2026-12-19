import SwiftUI
#if canImport(PhotosUI) && os(iOS)
import PhotosUI
import UIKit
#elseif canImport(AppKit)
import AppKit
import UniformTypeIdentifiers
#endif

/// Native iOS port of RN `ReviewCommentComposerSheet` (`apps/mobile/src/features/review/ReviewCommentComposerSheet.tsx`).
public struct ThreadReviewCommentSheet: View {
    private static let previewMaxLines = 5
    private static let previewRowHeight: CGFloat = 24

    @Environment(\.goatPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(GoatNavigator.self) private var navigator: GoatNavigator?

    public let thread: GoatThreadRef
    public let client: any GoatCoreClientProtocol
    private let commentStore: ThreadReviewCommentSelectionStore
    private let preferences: SettingsPreferences

    @State private var viewModel: ThreadReviewCommentViewModel
    @FocusState private var isCommentFocused: Bool
    #if canImport(PhotosUI) && os(iOS)
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    #endif

    public init(thread: GoatThreadRef, client: any GoatCoreClientProtocol) {
        self.thread = thread
        self.client = client
        self.commentStore = .shared
        self.preferences = .app
        _viewModel = State(initialValue: ThreadReviewCommentViewModel(thread: thread, client: client))
    }

    init(
        thread: GoatThreadRef,
        client: any GoatCoreClientProtocol,
        commentStore: ThreadReviewCommentSelectionStore = .shared,
        preferences: SettingsPreferences = .app
    ) {
        self.thread = thread
        self.client = client
        self.commentStore = commentStore
        self.preferences = preferences
        _viewModel = State(initialValue: ThreadReviewCommentViewModel(thread: thread, client: client))
    }

    private var target: ReviewCommentTarget? {
        commentStore.activeTarget
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)

            if let target {
                composerBody(for: target)
                bottomBar(for: target)
            } else {
                emptySelectionCard
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                Spacer()
            }
        }
        .background(palette.sheet.color.ignoresSafeArea())
        .onAppear {
            if target != nil {
                isCommentFocused = true
            }
        }
        #if canImport(PhotosUI) && os(iOS)
        .onChange(of: selectedPhotoItems) { _, items in
            guard !items.isEmpty else { return }
            let picked = items
            selectedPhotoItems = []
            Task { await loadPickedPhotos(picked) }
        }
        #endif
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack {
            Button(action: dismissSheet) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.icon.color)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(palette.groupedCard.color))
                    .contentShape(Circle())
            }
            .buttonStyle(GoatPlainChromeButtonStyle())
            .accessibilityLabel("Close")

            Spacer()

            Text("Add Comment")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(palette.foreground.color)

            Spacer()

            Color.clear
                .frame(width: 44, height: 44)
        }
    }

    // MARK: - Empty State

    private var emptySelectionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No selection")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.foreground.color)
            Text("Select a diff line or range first.")
                .font(GoatTokens.Typography.body)
                .foregroundStyle(palette.foregroundMuted.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 20)
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: GoatTokens.Radius.expandedCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: GoatTokens.Radius.expandedCard, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
    }

    // MARK: - Composer Body

    private func composerBody(for target: ReviewCommentTarget) -> some View {
        @Bindable var bindableModel = viewModel
        let selectedLines = target.selectedLines
        let previewVisibleCount = max(1, min(selectedLines.count, Self.previewMaxLines))
        let previewHeight = CGFloat(previewVisibleCount) * Self.previewRowHeight + 8

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(ReviewCommentFormatter.selectionLabel(for: target).uppercased())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.foregroundMuted.color)

                Text(target.filePath)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.foregroundMuted.color)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 4)

            codePreviewCard(lines: selectedLines, height: previewHeight)

            VStack(alignment: .leading, spacing: 8) {
                Text("Comment")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.foreground.color)

                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        if viewModel.commentText.isEmpty {
                            Text("Leave a comment...")
                                .font(GoatTokens.Typography.body)
                                .foregroundStyle(palette.iconMuted.color)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }

                        TextEditor(text: $bindableModel.commentText)
                            .font(GoatTokens.Typography.body)
                            .foregroundStyle(palette.foreground.color)
                            .scrollContentBackground(.hidden)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(minHeight: 132, maxHeight: .infinity)
                            .tint(palette.focus.color)
                            .focused($isCommentFocused)
                            .accessibilityLabel("Comment text")
                    }

                    if !viewModel.attachments.isEmpty {
                        attachmentStrip
                            .padding(.horizontal, 14)
                            .padding(.bottom, 12)
                            .padding(.top, 6)
                    }
                }
                .background(palette.card.color)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
                )
                #if os(macOS)
                .onPasteCommand(of: [UTType.image]) { providers in
                    handleMacPaste(providers)
                }
                #endif

                if let errorMessage = viewModel.errorMessage, !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.danger.color)
                        .padding(.horizontal, 4)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var attachmentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(viewModel.attachments) { attachment in
                    ZStack(alignment: .topTrailing) {
                        attachmentThumbnail(attachment)
                            .frame(width: 60, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.hairlineWidth)
                            )

                        Button {
                            viewModel.removeAttachment(id: attachment.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.primaryForeground.color)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(palette.primary.color))
                        }
                        .buttonStyle(GoatPlainChromeButtonStyle())
                        .offset(x: 5, y: -5)
                        .accessibilityLabel("Remove \(attachment.filename)")
                    }
                    .padding(.top, 6)
                    .padding(.trailing, 6)
                }
            }
        }
    }

    @ViewBuilder
    private func attachmentThumbnail(_ attachment: ThreadReviewCommentImageAttachment) -> some View {
        #if canImport(UIKit)
        if let uiImage = UIImage(data: attachment.data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
        } else {
            attachmentPlaceholder
        }
        #elseif canImport(AppKit)
        if let nsImage = NSImage(data: attachment.data) {
            Image(nsImage: nsImage)
                .resizable()
                .scaledToFill()
        } else {
            attachmentPlaceholder
        }
        #else
        attachmentPlaceholder
        #endif
    }

    private var attachmentPlaceholder: some View {
        ZStack {
            palette.groupedCard.color
            Image(systemName: "photo")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(palette.iconMuted.color)
        }
    }

    private func codePreviewCard(lines: [ReviewRenderableLineRow], height: CGFloat) -> some View {
        let fontSize = max(GoatTypography.minimumPointSize, CGFloat(preferences.document.resolvedCodeFontSize))

        return ScrollView(.vertical, showsIndicators: lines.count > Self.previewMaxLines) {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lines) { line in
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(changeBarColor(for: line.change))
                                .frame(width: 3, height: Self.previewRowHeight)

                            Text(line.unifiedLineNumber.map(String.init) ?? "")
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundStyle(palette.foregroundMuted.color)
                                .goatTabularDigits()
                                .frame(width: 38, alignment: .trailing)
                                .padding(.trailing, 8)

                            Text(line.content.isEmpty ? " " : line.content)
                                .font(.system(size: fontSize, weight: .regular, design: .monospaced))
                                .foregroundStyle(palette.foreground.color)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.trailing, 12)
                        }
                        .frame(minWidth: 340, maxWidth: .infinity, minHeight: Self.previewRowHeight, alignment: .leading)
                        .background(rowSurfaceColor(for: line.change))
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(height: height)
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: GoatTokens.Radius.expandedCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: GoatTokens.Radius.expandedCard, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
    }

    // MARK: - Bottom Bar (RN ReviewCommentComposerSheet.tsx:351-368)

    private func bottomBar(for target: ReviewCommentTarget) -> some View {
        HStack(spacing: 12) {
            addImageControl
            Spacer()
            GoatPrimaryButton(
                "Comment",
                systemImage: "arrow.up",
                isDisabled: !viewModel.canSubmit(target: target)
            ) {
                Task {
                    if await viewModel.submit(target: target) {
                        dismissSheet()
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(palette.sheet.color)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.hairlineColor)
                .frame(height: GoatTokens.Layout.hairlineWidth)
        }
    }

    @ViewBuilder
    private var addImageControl: some View {
        #if canImport(PhotosUI) && os(iOS)
        HStack(spacing: 8) {
            PhotosPicker(
                selection: $selectedPhotoItems,
                maxSelectionCount: max(1, viewModel.remainingAttachmentSlots),
                matching: .images
            ) {
                addImagePillLabel
            }
            .disabled(viewModel.remainingAttachmentSlots == 0)
            .accessibilityLabel("Add image")

            if UIPasteboard.general.hasImages {
                Button(action: pasteFromIOSPasteboard) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.icon.color)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(palette.groupedCard.color))
                        .overlay(
                            Circle().strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.hairlineWidth)
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(GoatPlainChromeButtonStyle())
                .accessibilityLabel("Paste image")
            }
        }
        #else
        Button(action: {}) {
            addImagePillLabel
        }
        .buttonStyle(GoatPlainChromeButtonStyle())
        .accessibilityLabel("Add image")
        #endif
    }

    private var addImagePillLabel: some View {
        Image(systemName: "plus")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(palette.icon.color)
            .frame(width: 44, height: 44)
            .background(Circle().fill(palette.groupedCard.color))
            .overlay(
                Circle().strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.hairlineWidth)
            )
            .contentShape(Circle())
    }

    // MARK: - Actions

    #if canImport(PhotosUI) && os(iOS)
    private func loadPickedPhotos(_ items: [PhotosPickerItem]) async {
        var loaded: [ThreadReviewCommentImageAttachment] = []
        for (index, item) in items.enumerated() {
            if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                let (mime, ext) = ThreadReviewCommentViewModel.detectImageFormat(data)
                loaded.append(
                    ThreadReviewCommentImageAttachment(
                        filename: "photo-\(viewModel.attachments.count + index + 1).\(ext)",
                        mimeType: mime,
                        data: data
                    )
                )
            }
        }
        viewModel.addImages(loaded)
    }

    private func pasteFromIOSPasteboard() {
        let images = UIPasteboard.general.images ?? (UIPasteboard.general.image.map { [$0] } ?? [])
        let datas = images.compactMap { $0.pngData() ?? $0.jpegData(compressionQuality: 0.9) }
        viewModel.pasteImages(datas)
    }
    #endif

    #if os(macOS)
    private func handleMacPaste(_ providers: [NSItemProvider]) {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data, !data.isEmpty else { return }
                Task { @MainActor in
                    viewModel.pasteImages([data])
                }
            }
        }
    }
    #endif

    private func dismissSheet() {
        commentStore.clear()
        if let navigator, !navigator.presentations.isEmpty {
            navigator.goBack()
        } else {
            dismiss()
        }
    }

    private func changeBarColor(for change: ReviewChangeKind) -> Color {
        switch change {
        case .add: return palette.diffAddForeground.color
        case .delete: return palette.diffRemoveForeground.color
        case .context: return Color.clear
        }
    }

    private func rowSurfaceColor(for change: ReviewChangeKind) -> Color {
        switch change {
        case .add: return palette.diffAddSurface.color
        case .delete: return palette.diffRemoveSurface.color
        case .context: return palette.card.color
        }
    }
}
