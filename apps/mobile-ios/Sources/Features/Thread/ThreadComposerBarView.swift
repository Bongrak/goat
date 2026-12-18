import SwiftUI
import UniformTypeIdentifiers

/// Full composer bar with RN-exact floating `27pt` capsule, single-identity 1-row compact -> 2-row expanded layout,
/// monochrome `+` attachment trigger, quiet bottom rail phrase, solid monochrome Send/Stop CTA,
/// `@`/`/` autocomplete, and offline outbox queueing.
public struct ThreadComposerBarView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Bindable public var viewModel: ThreadDetailViewModel
    public let onMessageSent: () -> Void
    private let extras: ComposerPickerExtras
    @State private var isFileImporterPresented: Bool = false
    @State private var measuredEditorHeight: CGFloat = 0
    @State private var wrappedCompactLatchLength: Int?

    public init(
        viewModel: ThreadDetailViewModel,
        onMessageSent: @escaping () -> Void
    ) {
        self.init(viewModel: viewModel, extras: ComposerPickerExtras(), onMessageSent: onMessageSent)
    }

    public init(
        viewModel: ThreadDetailViewModel,
        extras: ComposerPickerExtras,
        onMessageSent: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.extras = extras
        self.onMessageSent = onMessageSent
    }

    private var isThreadLoaded: Bool {
        if case .loaded = viewModel.loadState { return true }
        return false
    }

    private var capsuleStyle: ComposerCapsuleStyle {
        ComposerCapsuleStyle.resolved(for: palette)
    }

    private var layoutMode: ComposerCapsuleLayoutMode {
        ComposerCapsuleLayoutMode.resolve(
            isMultilineDraft: viewModel.isMultilineDraft,
            hasStagedAttachments: !viewModel.stagedAttachments.isEmpty,
            hasWrappedCompactLine: wrappedCompactLatchLength != nil
        )
    }

    private var railPhrase: ComposerRailPhrase {
        let config = viewModel.composerConfig
        let model = viewModel.availableModels.first { $0.id == config.modelID }
        return ComposerRailPhrase(
            config: config,
            extras: extras,
            supportsEffort: model?.supportsReasoningEffort ?? true,
            providerLabel: model?.providerLabel
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !viewModel.autocompleteSuggestions.isEmpty {
                ComposerAutocompletePanel(items: viewModel.autocompleteSuggestions) { item in
                    viewModel.applyAutocompleteItem(item)
                }
            }

            if !viewModel.outboxEntries.isEmpty {
                ThreadOutboxStripView(
                    entries: viewModel.outboxEntries,
                    onRetry: { id in Task { await viewModel.retryOutboxEntry(id: id) } },
                    onCancel: { id in Task { await viewModel.cancelOutboxEntry(id: id) } }
                )
            }

            if let error = viewModel.sendErrorMessage {
                Text(error)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.danger.color)
                    .padding(.horizontal, 6)
            }

            if viewModel.isMachineOffline {
                HStack(spacing: 5) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Offline · Outbox")
                        .font(GoatTokens.Typography.badge)
                }
                .foregroundStyle(palette.warning.color)
                .padding(.horizontal, 6)
            }

            composerCapsule
                .animation(.snappy(duration: 0.18), value: layoutMode)
        }
        .padding(.horizontal, ComposerCapsuleStyle.horizontalScreenInset)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(palette.screen.color)
        .onChange(of: viewModel.draftText) { _, newDraft in
            updateWrapLatch(draftLength: newDraft.count, editorHeight: measuredEditorHeight)
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                viewModel.stageImportedFileURLs(urls)
            case .failure(let error):
                viewModel.sendErrorMessage = error.localizedDescription
            }
        }
    }

    private func updateWrapLatch(draftLength: Int, editorHeight: CGFloat) {
        let next = ComposerCapsuleLayoutMode.updatedWrapLatch(
            currentLatch: wrappedCompactLatchLength,
            draftLength: draftLength,
            measuredEditorHeight: editorHeight,
            wasExpanded: layoutMode == .expandedTwoRow
        )
        if next != wrappedCompactLatchLength {
            wrappedCompactLatchLength = next
        }
    }

    private var composerCapsule: some View {
        let style = capsuleStyle
        let isExpanded = layoutMode == .expandedTwoRow

        return VStack(alignment: .leading, spacing: 0) {
            if !viewModel.stagedAttachments.isEmpty {
                stagedAttachmentsStrip
            }

            ComposerCapsuleLayout(
                isExpanded: isExpanded,
                hasStagedAttachments: !viewModel.stagedAttachments.isEmpty
            ) {
                attachmentButton
                plainComposerField
                modelPickerTrigger(iconOnly: !isExpanded)
                trailingActionButton
            }
        }
        .padding(.vertical, ComposerCapsuleStyle.verticalPadding)
        .modifier(
            ComposerCapsuleGlassBackground(
                style: style,
                material: ComposerCapsuleMaterial.current(reduceTransparency: reduceTransparency)
            )
        )
    }

    private var plainComposerField: some View {
        TextField(
            "",
            text: $viewModel.draftText,
            prompt: Text("Message").foregroundStyle(palette.iconMuted.color),
            axis: .vertical
        )
        .textFieldStyle(.plain)
        .lineLimit(1...6)
        .font(.system(size: 16, weight: .regular))
        .foregroundStyle(palette.foreground.color)
        .tint(palette.focus.color)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { _, newHeight in
            measuredEditorHeight = newHeight
            updateWrapLatch(draftLength: viewModel.draftText.count, editorHeight: newHeight)
        }
        .accessibilityLabel("Message")
    }

    private var attachmentButton: some View {
        Button {
            isFileImporterPresented = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(palette.icon.color)
                .frame(
                    width: GoatTokens.Layout.minTouchTarget,
                    height: GoatTokens.Layout.minTouchTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add attachment")
    }

    private func modelPickerTrigger(iconOnly: Bool) -> some View {
        Button {
            viewModel.isModelPickerPresented = true
        } label: {
            ComposerRailPhraseView(phrase: railPhrase, iconOnly: iconOnly)
        }
        .buttonStyle(.plain)
        // The picker edits the loaded thread's settings; before load there is nothing to edit.
        .disabled(!isThreadLoaded)
        .opacity(isThreadLoaded ? 1 : 0.5)
        .accessibilityLabel(railPhrase.accessibilityLabel)
        .accessibilityHint("Opens model, effort and mode settings")
    }

    @ViewBuilder
    private var trailingActionButton: some View {
        let style = capsuleStyle
        if viewModel.isStreamingActive && !viewModel.canSendDraft {
            Button {
                Task { await viewModel.stopActiveRun() }
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            (viewModel.isStoppingRun ? style.stopPendingBackground : style.stopBackground).color
                        )
                        .frame(
                            width: ComposerCapsuleStyle.actionCircleSize,
                            height: ComposerCapsuleStyle.actionCircleSize
                        )
                    RoundedRectangle(
                        cornerRadius: ComposerCapsuleStyle.stopSquareCornerRadius,
                        style: .continuous
                    )
                    .fill(style.stopForeground.color)
                    .frame(
                        width: ComposerCapsuleStyle.stopSquareSize,
                        height: ComposerCapsuleStyle.stopSquareSize
                    )
                }
                .frame(
                    width: GoatTokens.Layout.minTouchTarget,
                    height: GoatTokens.Layout.minTouchTarget
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(OpaqueComposerActionButtonStyle())
            .disabled(viewModel.isStoppingRun)
            .accessibilityLabel("Stop run")
        } else {
            let enabled = viewModel.canSendDraft
            Button {
                Task {
                    await viewModel.sendDraft()
                    onMessageSent()
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            (enabled ? style.sendEnabledBackground : style.sendDisabledBackground).color
                        )
                        .frame(
                            width: ComposerCapsuleStyle.actionCircleSize,
                            height: ComposerCapsuleStyle.actionCircleSize
                        )
                    Image(systemName: viewModel.isMachineOffline ? "tray.and.arrow.down" : "arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(
                            (enabled ? style.sendEnabledForeground : style.sendDisabledForeground).color
                        )
                }
                .frame(
                    width: GoatTokens.Layout.minTouchTarget,
                    height: GoatTokens.Layout.minTouchTarget
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(OpaqueComposerActionButtonStyle())
            .disabled(!enabled)
            .accessibilityLabel(viewModel.isMachineOffline ? "Queue message to outbox" : "Send message")
        }
    }

    private var stagedAttachmentsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.stagedAttachments) { item in
                    HStack(spacing: 6) {
                        Image(systemName: "doc")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.iconMuted.color)
                        Text(item.fileName)
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.foreground.color)
                            .lineLimit(1)
                        Button {
                            viewModel.removeStagedAttachment(id: item.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.iconMuted.color)
                                .goatMinTouchTarget()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(item.fileName)")
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 2)
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                    .background(palette.recessedTray.color)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(.horizontal, ComposerCapsuleStyle.expandedEditorHorizontalPadding)
            .padding(.top, 10)
            .padding(.bottom, 2)
        }
    }
}
