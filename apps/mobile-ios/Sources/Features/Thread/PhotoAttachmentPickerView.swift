import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
#if canImport(PhotosUI)
import PhotosUI
#endif
#if canImport(UIKit) && !os(macOS)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Configurable safety bounds for photo attachment drafting and off-main-actor compression.
public struct PhotoAttachmentLimits: Sendable, Equatable {
    public let maxAttachments: Int
    public let maxBytesPerAttachment: Int
    public let maxTotalBytes: Int
    public let maxPixelDimension: Int
    public let thumbnailMaxPixelDimension: Int
    public let jpegCompressionQuality: Double

    public static let `default` = PhotoAttachmentLimits()

    public init(
        maxAttachments: Int = 8,
        maxBytesPerAttachment: Int = 10 * 1024 * 1024,
        maxTotalBytes: Int = 25 * 1024 * 1024,
        maxPixelDimension: Int = 2048,
        thumbnailMaxPixelDimension: Int = 240,
        jpegCompressionQuality: Double = 0.82
    ) {
        self.maxAttachments = max(1, maxAttachments)
        self.maxBytesPerAttachment = max(1, maxBytesPerAttachment)
        self.maxTotalBytes = max(self.maxBytesPerAttachment, maxTotalBytes)
        self.maxPixelDimension = max(64, maxPixelDimension)
        self.thumbnailMaxPixelDimension = max(32, thumbnailMaxPixelDimension)
        self.jpegCompressionQuality = min(max(jpegCompressionQuality, 0.2), 1.0)
    }
}

/// Typed validation and processing errors surfaced cleanly in the attachment picker UI.
public enum PhotoAttachmentValidationError: Error, Sendable, Equatable, LocalizedError {
    case emptyPayload(fileName: String)
    case attachmentCapReached(maxCount: Int)
    case fileTooLarge(fileName: String, byteCount: Int, maxBytes: Int)
    case totalSizeLimitExceeded(totalBytes: Int, maxTotalBytes: Int)
    case duplicateAttachment(id: String)
    case unsupportedImageData(fileName: String)
    case unsupportedMimeType(fileName: String, mimeType: String)

    public var errorDescription: String? {
        switch self {
        case .emptyPayload(let fileName):
            return "\(fileName) is empty and cannot be attached."
        case .attachmentCapReached(let maxCount):
            return "You can attach up to \(maxCount) photos per message."
        case .fileTooLarge(let fileName, _, let maxBytes):
            return "\(fileName) exceeds the \(PhotoAttachmentByteFormatter.format(maxBytes)) per-photo limit."
        case .totalSizeLimitExceeded(_, let maxTotalBytes):
            return "Total attachments exceed the \(PhotoAttachmentByteFormatter.format(maxTotalBytes)) limit."
        case .duplicateAttachment:
            return "That photo is already attached."
        case .unsupportedImageData(let fileName):
            return "\(fileName) could not be decoded as a supported image."
        case .unsupportedMimeType(let fileName, _):
            return "\(fileName) is not a supported image format."
        }
    }
}

/// Compact deterministic byte formatter for attachment badges (`12pt` tabular digits).
public enum PhotoAttachmentByteFormatter {
    public static func format(_ byteCount: Int) -> String {
        let clamped = max(0, byteCount)
        if clamped < 1024 {
            return "\(clamped) B"
        }
        let kb = Double(clamped) / 1024.0
        if kb < 1024.0 {
            return String(format: "%.0f KB", kb.rounded())
        }
        let mb = kb / 1024.0
        return String(format: "%.1f MB", mb)
    }
}

/// Processed, bounded image draft staged before handoff to the thread composer.
public struct PhotoAttachmentDraft: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let fileName: String
    public let mimeType: String
    public let byteCount: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let contentDigest: String
    public let thumbnailData: Data?
    public let compressedData: Data
    public let localURI: String

    public init(
        id: String,
        fileName: String,
        mimeType: String,
        byteCount: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        contentDigest: String,
        thumbnailData: Data?,
        compressedData: Data,
        localURI: String
    ) {
        self.id = id
        self.fileName = fileName
        self.mimeType = mimeType
        self.byteCount = byteCount
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.contentDigest = contentDigest
        self.thumbnailData = thumbnailData
        self.compressedData = compressedData
        self.localURI = localURI
    }

    public var sizeLabel: String {
        PhotoAttachmentByteFormatter.format(byteCount)
    }

    /// Maps cleanly to `ComposerAttachmentItem` without modifying shared composer protocol files.
    public func asComposerAttachmentItem() -> ComposerAttachmentItem {
        ComposerAttachmentItem(
            id: id,
            fileName: fileName,
            mimeType: mimeType,
            sizeLabel: sizeLabel,
            localURI: localURI
        )
    }
}

/// Pure, bounded state machine governing photo attachment drafts, cap, size budget, and deduplication.
public struct PhotoAttachmentStripState: Sendable, Equatable {
    public static let supportedMimeTypes: Set<String> = [
        "image/jpeg",
        "image/png",
        "image/heic",
        "image/heif",
        "image/webp",
        "image/gif",
    ]

    public let limits: PhotoAttachmentLimits
    public private(set) var items: [PhotoAttachmentDraft]
    public private(set) var lastError: PhotoAttachmentValidationError?

    public init(
        limits: PhotoAttachmentLimits = .default,
        items: [PhotoAttachmentDraft] = []
    ) {
        self.limits = limits
        self.items = items
    }

    public var totalBytes: Int {
        items.reduce(0) { $0 + max(0, $1.byteCount) }
    }

    public var remainingCapacity: Int {
        max(0, limits.maxAttachments - items.count)
    }

    public var isAtCapacity: Bool {
        remainingCapacity == 0
    }

    public var isEmpty: Bool {
        items.isEmpty
    }

    @discardableResult
    public mutating func append(
        _ draft: PhotoAttachmentDraft
    ) -> Result<PhotoAttachmentDraft, PhotoAttachmentValidationError> {
        guard draft.byteCount > 0 else {
            let error = PhotoAttachmentValidationError.emptyPayload(fileName: draft.fileName)
            lastError = error
            return .failure(error)
        }

        let normalizedMime = draft.mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.supportedMimeTypes.contains(normalizedMime) else {
            let error = PhotoAttachmentValidationError.unsupportedMimeType(
                fileName: draft.fileName,
                mimeType: draft.mimeType
            )
            lastError = error
            return .failure(error)
        }

        if items.contains(where: { $0.id == draft.id || (!draft.contentDigest.isEmpty && $0.contentDigest == draft.contentDigest) }) {
            let error = PhotoAttachmentValidationError.duplicateAttachment(id: draft.id)
            lastError = error
            return .failure(error)
        }

        guard items.count < limits.maxAttachments else {
            let error = PhotoAttachmentValidationError.attachmentCapReached(maxCount: limits.maxAttachments)
            lastError = error
            return .failure(error)
        }

        guard draft.byteCount <= limits.maxBytesPerAttachment else {
            let error = PhotoAttachmentValidationError.fileTooLarge(
                fileName: draft.fileName,
                byteCount: draft.byteCount,
                maxBytes: limits.maxBytesPerAttachment
            )
            lastError = error
            return .failure(error)
        }

        let projectedTotal = totalBytes + draft.byteCount
        guard projectedTotal <= limits.maxTotalBytes else {
            let error = PhotoAttachmentValidationError.totalSizeLimitExceeded(
                totalBytes: projectedTotal,
                maxTotalBytes: limits.maxTotalBytes
            )
            lastError = error
            return .failure(error)
        }

        items.append(draft)
        lastError = nil
        return .success(draft)
    }

    @discardableResult
    public mutating func remove(id: String) -> PhotoAttachmentDraft? {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        let removed = items.remove(at: index)
        lastError = nil
        return removed
    }

    public mutating func removeAll() {
        items.removeAll()
        lastError = nil
    }

    public mutating func clearError() {
        lastError = nil
    }
}

/// Off-main-actor image decoder, orientation-safe downscaler, and JPEG compressor backed by `ImageIO`.
public actor PhotoAttachmentProcessor {
    public init() {}

    /// Resizes, EXIF-normalizes, and JPEG-compresses raw photo bytes off the main actor,
    /// returning a bounded `PhotoAttachmentDraft` with a lightweight strip thumbnail.
    public func processImageData(
        _ rawData: Data,
        fileName: String,
        limits: PhotoAttachmentLimits = .default,
        stagingDirectory: URL? = nil
    ) throws -> PhotoAttachmentDraft {
        let safeFileName = normalizedJPEGFileName(from: fileName)
        guard !rawData.isEmpty else {
            throw PhotoAttachmentValidationError.emptyPayload(fileName: fileName)
        }

        guard let source = CGImageSourceCreateWithData(rawData as CFData, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw PhotoAttachmentValidationError.unsupportedImageData(fileName: fileName)
        }

        let mainOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: limits.maxPixelDimension,
        ]

        guard let resizedImage = CGImageSourceCreateThumbnailAtIndex(source, 0, mainOptions as CFDictionary),
              resizedImage.width > 0,
              resizedImage.height > 0 else {
            throw PhotoAttachmentValidationError.unsupportedImageData(fileName: fileName)
        }

        return try buildDraft(
            resizedImage: resizedImage,
            thumbnailSource: source,
            safeFileName: safeFileName,
            originalFileName: fileName,
            limits: limits,
            stagingDirectory: stagingDirectory
        )
    }

    /// Resizes and compresses a captured `CGImage` off the main actor (used by the native camera sheet
    /// so zero JPEG encoding ever occurs on the UI thread).
    public func processCGImage(
        _ cgImage: CGImage,
        orientation: CGImagePropertyOrientation = .up,
        fileName: String = "camera-capture.jpg",
        limits: PhotoAttachmentLimits = .default,
        stagingDirectory: URL? = nil
    ) throws -> PhotoAttachmentDraft {
        let safeFileName = normalizedJPEGFileName(from: fileName)
        let intermediate = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            intermediate,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw PhotoAttachmentValidationError.unsupportedImageData(fileName: fileName)
        }
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation.rawValue,
            kCGImageDestinationLossyCompressionQuality: limits.jpegCompressionQuality,
        ]
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw PhotoAttachmentValidationError.unsupportedImageData(fileName: fileName)
        }
        return try processImageData(
            intermediate as Data,
            fileName: safeFileName,
            limits: limits,
            stagingDirectory: stagingDirectory
        )
    }

    private func buildDraft(
        resizedImage: CGImage,
        thumbnailSource: CGImageSource,
        safeFileName: String,
        originalFileName: String,
        limits: PhotoAttachmentLimits,
        stagingDirectory: URL?
    ) throws -> PhotoAttachmentDraft {
        let qualitySteps: [Double] = [
            limits.jpegCompressionQuality,
            min(limits.jpegCompressionQuality, 0.68),
            0.52,
            0.38,
        ]

        var compressedData: Data?
        for quality in qualitySteps {
            guard let candidate = encodeJPEG(resizedImage, quality: quality) else {
                continue
            }
            compressedData = candidate
            if candidate.count <= limits.maxBytesPerAttachment {
                break
            }
        }

        guard let finalData = compressedData, !finalData.isEmpty else {
            throw PhotoAttachmentValidationError.unsupportedImageData(fileName: originalFileName)
        }

        guard finalData.count <= limits.maxBytesPerAttachment else {
            throw PhotoAttachmentValidationError.fileTooLarge(
                fileName: safeFileName,
                byteCount: finalData.count,
                maxBytes: limits.maxBytesPerAttachment
            )
        }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: limits.thumbnailMaxPixelDimension,
        ]
        let thumbData: Data?
        if let thumbImage = CGImageSourceCreateThumbnailAtIndex(thumbnailSource, 0, thumbnailOptions as CFDictionary) {
            thumbData = encodeJPEG(thumbImage, quality: 0.72)
        } else {
            thumbData = nil
        }

        let digest = SHA256.hash(data: finalData)
            .map { String(format: "%02x", $0) }
            .joined()
        let attachmentID = "photo-\(digest.prefix(16))"

        let localURI: String
        if let stagingDirectory {
            try FileManager.default.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
            let destination = stagingDirectory.appendingPathComponent("\(attachmentID)-\(safeFileName)")
            try finalData.write(to: destination, options: .atomic)
            localURI = destination.absoluteString
        } else {
            localURI = "goat-draft://photo/\(attachmentID)/\(safeFileName)"
        }

        return PhotoAttachmentDraft(
            id: attachmentID,
            fileName: safeFileName,
            mimeType: "image/jpeg",
            byteCount: finalData.count,
            pixelWidth: resizedImage.width,
            pixelHeight: resizedImage.height,
            contentDigest: digest,
            thumbnailData: thumbData,
            compressedData: finalData,
            localURI: localURI
        )
    }

    private func encodeJPEG(_ image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return output as Data
    }

    private func normalizedJPEGFileName(from rawName: String) -> String {
        let sanitized = DiagnosticsRedactor.sanitizeFilename(rawName)
        let baseName = (sanitized as NSString).deletingPathExtension
        let stem = baseName.isEmpty ? "photo" : baseName
        return "\(stem).jpg"
    }
}

/// Horizontal bounded draft strip displaying photo thumbnails, tabular sizes, and `>= 44pt` remove buttons.
public struct PhotoAttachmentDraftStripView: View {
    @Environment(\.goatPalette) private var palette
    public let state: PhotoAttachmentStripState
    public let onRemove: (String) -> Void
    public let onPreview: ((PhotoAttachmentDraft) -> Void)?

    public init(
        state: PhotoAttachmentStripState,
        onRemove: @escaping (String) -> Void,
        onPreview: ((PhotoAttachmentDraft) -> Void)? = nil
    ) {
        self.state = state
        self.onRemove = onRemove
        self.onPreview = onPreview
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let errorMessage = state.lastError?.errorDescription {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.circle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.danger.color)
                    Text(errorMessage)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.danger.color)
                }
                .accessibilityElement(children: .combine)
            }

            if !state.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(state.items) { draft in
                            draftTile(draft)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func draftTile(_ draft: PhotoAttachmentDraft) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Button {
                    onPreview?(draft)
                } label: {
                    thumbnailContent(draft)
                        .frame(width: 72, height: 72)
                        .background(palette.groupedCard.color)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Preview \(draft.fileName)")

                Button {
                    onRemove(draft.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(palette.primary.color)
                        .background(Circle().fill(palette.card.color).padding(2))
                        .goatMinTouchTarget()
                }
                .buttonStyle(.plain)
                .offset(x: 10, y: -10)
                .accessibilityLabel("Remove \(draft.fileName)")
            }

            Text(draft.sizeLabel)
                .font(GoatTokens.Typography.badge)
                .foregroundStyle(palette.foregroundMuted.color)
                .goatTabularDigits()
                .lineLimit(1)
        }
        .frame(width: 72)
    }

    @ViewBuilder
    private func thumbnailContent(_ draft: PhotoAttachmentDraft) -> some View {
        if let data = draft.thumbnailData ?? Optional(draft.compressedData),
           let image = decodedThumbnail(from: data) {
            image
                .resizable()
                .scaledToFill()
        } else {
            Image(systemName: "photo")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(palette.iconMuted.color)
        }
    }

    private func decodedThumbnail(from data: Data) -> Image? {
        #if canImport(UIKit) && !os(macOS)
        guard let uiImage = UIImage(data: data) else { return nil }
        return Image(uiImage: uiImage)
        #elseif canImport(AppKit)
        guard let nsImage = NSImage(data: data) else { return nil }
        return Image(nsImage: nsImage)
        #else
        return nil
        #endif
    }
}

/// Native `PhotosUI` `PhotosPicker` + camera trigger sheet + bounded draft strip (`PHIL-01..07`).
public struct PhotoAttachmentPickerView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    public let limits: PhotoAttachmentLimits
    public let stagingDirectory: URL?
    public let onCommit: ([PhotoAttachmentDraft]) -> Void
    public let onPreview: ((PhotoAttachmentDraft) -> Void)?

    @State private var stripState: PhotoAttachmentStripState
    @State private var isProcessing: Bool = false
    @State private var isCameraPresented: Bool = false
    #if canImport(PhotosUI)
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    #endif

    private let processor = PhotoAttachmentProcessor()

    public init(
        limits: PhotoAttachmentLimits = .default,
        initialDrafts: [PhotoAttachmentDraft] = [],
        stagingDirectory: URL? = nil,
        onCommit: @escaping ([PhotoAttachmentDraft]) -> Void,
        onPreview: ((PhotoAttachmentDraft) -> Void)? = nil
    ) {
        self.limits = limits
        self.stagingDirectory = stagingDirectory
        self.onCommit = onCommit
        self.onPreview = onPreview
        self._stripState = State(initialValue: PhotoAttachmentStripState(limits: limits, items: initialDrafts))
    }

    private var isCameraHardwareAvailable: Bool {
        #if canImport(UIKit) && !os(macOS)
        return UIImagePickerController.isSourceTypeAvailable(.camera)
        #else
        return false
        #endif
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerBar

            if !stripState.isEmpty || stripState.lastError != nil {
                PhotoAttachmentDraftStripView(
                    state: stripState,
                    onRemove: { id in stripState.remove(id: id) },
                    onPreview: onPreview
                )
            }

            if isProcessing {
                HStack(spacing: 8) {
                    ProgressView().tint(palette.primary.color)
                    Text("Optimizing photo...")
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                }
            }

            sourceActionsCard

            GoatPrimaryButton(
                commitButtonTitle,
                systemImage: "arrow.up.circle",
                isFullWidth: true,
                isDisabled: stripState.isEmpty || isProcessing
            ) {
                onCommit(stripState.items)
                dismiss()
            }
        }
        .padding(GoatTokens.Layout.screenHorizontalPadding)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.sheet.color.ignoresSafeArea())
        #if canImport(UIKit) && !os(macOS)
        .sheet(isPresented: $isCameraPresented) {
            CameraImagePickerRepresentable { captured in
                isCameraPresented = false
                guard let captured else { return }
                Task {
                    await ingestCapturedCGImage(captured.cgImage, orientation: captured.orientation)
                }
            }
            .ignoresSafeArea()
        }
        #endif
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            Text("Attach photos")
                .font(GoatTokens.Typography.headerTitle)
                .foregroundStyle(palette.foreground.color)

            if !stripState.isEmpty {
                Text("\(stripState.items.count) / \(limits.maxAttachments)")
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.icon.color)
                    .goatMinTouchTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close photo picker")
        }
    }

    private var sourceActionsCard: some View {
        let remaining = stripState.remainingCapacity
        let isAtCap = stripState.isAtCapacity
        let busy = isProcessing
        let librarySubtitle = isAtCap
            ? "Maximum \(limits.maxAttachments) photos attached"
            : "Select up to \(remaining) more"
        let libraryEnabled = !isAtCap && !busy
        let cameraEnabled = isCameraHardwareAvailable && !isAtCap && !busy

        return VStack(spacing: 0) {
            #if canImport(PhotosUI)
            PhotosPicker(
                selection: $selectedPhotoItems,
                maxSelectionCount: max(1, remaining),
                matching: .images,
                photoLibrary: .shared()
            ) {
                PhotoAttachmentSourceRowView(
                    symbol: "photo.on.rectangle",
                    title: "Photo Library",
                    subtitle: librarySubtitle,
                    isEnabled: libraryEnabled
                )
            }
            .buttonStyle(.plain)
            .disabled(!libraryEnabled)
            .onChange(of: selectedPhotoItems) { _, pickedItems in
                guard !pickedItems.isEmpty else { return }
                let batch = pickedItems
                selectedPhotoItems = []
                Task {
                    await ingestPickedPhotoItems(batch)
                }
            }
            #else
            PhotoAttachmentSourceRowView(
                symbol: "photo.on.rectangle",
                title: "Photo Library",
                subtitle: "Unavailable on this platform",
                isEnabled: false
            )
            #endif

            Divider().overlay(palette.hairlineColor)

            Button {
                isCameraPresented = true
            } label: {
                PhotoAttachmentSourceRowView(
                    symbol: "camera",
                    title: "Take Photo",
                    subtitle: isCameraHardwareAvailable
                        ? "Capture a new image with the camera"
                        : "Camera unavailable on this device",
                    isEnabled: cameraEnabled
                )
            }
            .buttonStyle(.plain)
            .disabled(!cameraEnabled)
        }
        .goatCardStyle(palette, radius: GoatTokens.Radius.card)
    }

    private var commitButtonTitle: String {
        let count = stripState.items.count
        if count == 0 {
            return "Attach photos"
        }
        return count == 1 ? "Attach 1 photo" : "Attach \(count) photos"
    }

    #if canImport(PhotosUI)
    private func ingestPickedPhotoItems(_ items: [PhotosPickerItem]) async {
        isProcessing = true
        defer { isProcessing = false }

        for (offset, item) in items.enumerated() {
            if stripState.isAtCapacity {
                stripState.recordExternalError(.attachmentCapReached(maxCount: limits.maxAttachments))
                break
            }
            do {
                guard let rawData = try await item.loadTransferable(type: Data.self) else {
                    continue
                }
                let fileName = item.itemIdentifier.map { "photo-\($0.prefix(8)).jpg" } ?? "photo-\(offset + 1).jpg"
                let draft = try await processor.processImageData(
                    rawData,
                    fileName: fileName,
                    limits: limits,
                    stagingDirectory: stagingDirectory
                )
                _ = stripState.append(draft)
            } catch let error as PhotoAttachmentValidationError {
                stripState.recordExternalError(error)
            } catch {
                stripState.recordExternalError(.unsupportedImageData(fileName: "photo-\(offset + 1).jpg"))
            }
        }
    }
    #endif

    private func ingestCapturedCGImage(_ cgImage: CGImage, orientation: CGImagePropertyOrientation) async {
        isProcessing = true
        defer { isProcessing = false }
        if stripState.isAtCapacity {
            stripState.recordExternalError(.attachmentCapReached(maxCount: limits.maxAttachments))
            return
        }
        do {
            let draft = try await processor.processCGImage(
                cgImage,
                orientation: orientation,
                fileName: "camera-capture.jpg",
                limits: limits,
                stagingDirectory: stagingDirectory
            )
            _ = stripState.append(draft)
        } catch let error as PhotoAttachmentValidationError {
            stripState.recordExternalError(error)
        } catch {
            stripState.recordExternalError(.unsupportedImageData(fileName: "camera-capture.jpg"))
        }
    }
}

public typealias PhotoAttachmentPicker = PhotoAttachmentPickerView

private struct PhotoAttachmentSourceRowView: View {
    @Environment(\.goatPalette) private var palette
    let symbol: String
    let title: String
    let subtitle: String
    let isEnabled: Bool

    nonisolated init(symbol: String, title: String, subtitle: String, isEnabled: Bool) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.isEnabled = isEnabled
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(palette.icon.color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(GoatTokens.Typography.rowTitle)
                    .foregroundStyle(palette.foreground.color)
                Text(subtitle)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.iconMuted.color)
        }
        .padding(.horizontal, GoatTokens.Layout.cardPadding)
        .padding(.vertical, 12)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1.0 : 0.45)
    }
}

private extension PhotoAttachmentStripState {
    mutating func recordExternalError(_ error: PhotoAttachmentValidationError) {
        // Re-run through a zero-allocation setter by replacing lastError via a helper.
        self = PhotoAttachmentStripState(limits: limits, items: items, lastError: error)
    }

    init(limits: PhotoAttachmentLimits, items: [PhotoAttachmentDraft], lastError: PhotoAttachmentValidationError?) {
        self.limits = limits
        self.items = items
        self.lastError = lastError
    }
}

#if canImport(UIKit) && !os(macOS)
private struct CapturedCameraImage: Sendable {
    let cgImage: CGImage
    let orientation: CGImagePropertyOrientation
}

private struct CameraImagePickerRepresentable: UIViewControllerRepresentable {
    let onFinish: @MainActor (CapturedCameraImage?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onFinish: @MainActor (CapturedCameraImage?) -> Void

        init(onFinish: @escaping @MainActor (CapturedCameraImage?) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            Task { @MainActor in
                onFinish(nil)
            }
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let captured: CapturedCameraImage?
            if let image = info[.originalImage] as? UIImage, let cgImage = image.cgImage {
                captured = CapturedCameraImage(
                    cgImage: cgImage,
                    orientation: Self.cgOrientation(from: image.imageOrientation)
                )
            } else {
                captured = nil
            }
            Task { @MainActor in
                onFinish(captured)
            }
        }

        private static func cgOrientation(from uiOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
            switch uiOrientation {
            case .up: return .up
            case .down: return .down
            case .left: return .left
            case .right: return .right
            case .upMirrored: return .upMirrored
            case .downMirrored: return .downMirrored
            case .leftMirrored: return .leftMirrored
            case .rightMirrored: return .rightMirrored
            @unknown default: return .up
            }
        }
    }
}
#endif
