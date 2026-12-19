import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Full-screen image preview for attached review-comment screenshots (RN `ReviewCommentComposerSheet.tsx:334,396`
/// -> `FilePreviewModal` / `FilePreviewGallery`, P9T2-01).
struct ThreadReviewCommentImagePreview: View {
    let attachments: [ThreadReviewCommentImageAttachment]
    @Binding var selectedID: String
    let onClose: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var isZoomed = false

    private var currentAttachment: ThreadReviewCommentImageAttachment? {
        attachments.first { $0.id == selectedID } ?? attachments.first
    }

    private var currentIndex: Int? {
        guard let currentAttachment else { return nil }
        return attachments.firstIndex { $0.id == currentAttachment.id }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black
                .opacity(1 - min(abs(dragOffset) / 400, 0.6))
                .ignoresSafeArea()

            TabView(selection: $selectedID) {
                ForEach(attachments) { attachment in
                    ReviewCommentZoomableAttachmentPage(attachment: attachment, isZoomed: $isZoomed)
                        .tag(attachment.id)
                }
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .never))
            #endif
            .offset(y: dragOffset)
            .simultaneousGesture(
                DragGesture(minimumDistance: 20)
                    .onChanged { value in
                        guard !isZoomed, abs(value.translation.height) > abs(value.translation.width) else { return }
                        dragOffset = value.translation.height
                    }
                    .onEnded { value in
                        if !isZoomed, abs(value.translation.height) > 120 {
                            onClose()
                        } else {
                            withAnimation(.snappy) { dragOffset = 0 }
                        }
                    }
            )

            headerOverlay
        }
        .onAppear {
            #if canImport(UIKit)
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            #endif
        }
        .onChange(of: selectedID) { _, _ in
            isZoomed = false
        }
    }

    private var headerOverlay: some View {
        HStack(spacing: 10) {
            Text(currentAttachment?.filename ?? "Image")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            if attachments.count > 1, let currentIndex {
                Text("\(currentIndex + 1) / \(attachments.count)")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.white.opacity(0.16)))
            }

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(.white.opacity(0.18)))
            }
            .buttonStyle(GoatPlainChromeButtonStyle())
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            LinearGradient(
                colors: [.black.opacity(0.72), .black.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }
}

private struct ReviewCommentZoomableAttachmentPage: View {
    let attachment: ThreadReviewCommentImageAttachment
    @Binding var isZoomed: Bool

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        Group {
            if let image = decodedImage {
                image
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let next = min(max(lastScale * value.magnification, 1), 4)
                                scale = next
                                isZoomed = next > 1.05
                            }
                            .onEnded { _ in
                                lastScale = scale
                                isZoomed = scale > 1.05
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.snappy) {
                            if scale > 1.05 {
                                scale = 1
                                lastScale = 1
                                isZoomed = false
                            } else {
                                scale = 2.5
                                lastScale = 2.5
                                isZoomed = true
                            }
                        }
                    }
            } else {
                Text("Image unavailable")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
    }

    private var decodedImage: Image? {
        #if canImport(UIKit)
        return UIImage(data: attachment.data).map { Image(uiImage: $0) }
        #elseif canImport(AppKit)
        return NSImage(data: attachment.data).map { Image(nsImage: $0) }
        #else
        return nil
        #endif
    }
}

extension View {
    /// Presents the review-comment image preview full-screen on iOS and as a sheet on macOS.
    @ViewBuilder
    func reviewCommentImagePreview(
        attachments: [ThreadReviewCommentImageAttachment],
        selectedID: Binding<String?>
    ) -> some View {
        let isPresented = Binding<Bool>(
            get: {
                guard let id = selectedID.wrappedValue else { return false }
                return attachments.contains { $0.id == id }
            },
            set: { presented in
                if !presented {
                    selectedID.wrappedValue = nil
                }
            }
        )
        let activeID = Binding<String>(
            get: { selectedID.wrappedValue ?? attachments.first?.id ?? "" },
            set: { selectedID.wrappedValue = $0 }
        )
        #if os(iOS)
        fullScreenCover(isPresented: isPresented) {
            ThreadReviewCommentImagePreview(
                attachments: attachments,
                selectedID: activeID,
                onClose: { selectedID.wrappedValue = nil }
            )
        }
        #else
        sheet(isPresented: isPresented) {
            ThreadReviewCommentImagePreview(
                attachments: attachments,
                selectedID: activeID,
                onClose: { selectedID.wrappedValue = nil }
            )
            .frame(minWidth: 520, minHeight: 420)
        }
        #endif
    }
}
