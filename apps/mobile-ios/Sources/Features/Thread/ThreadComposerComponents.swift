import SwiftUI
import UniformTypeIdentifiers

/// Live `@mention` and `/slash` autocomplete sheet/panel docked above the composer.
public struct ComposerAutocompletePanel: View {
    @Environment(\.goatPalette) private var palette
    public let items: [ComposerAutocompleteItem]
    public let onSelect: (ComposerAutocompleteItem) -> Void

    public init(
        items: [ComposerAutocompleteItem],
        onSelect: @escaping (ComposerAutocompleteItem) -> Void
    ) {
        self.items = items
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                Button {
                    onSelect(item)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.sfSymbol)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.icon.color)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(GoatTokens.Typography.pill)
                                .foregroundStyle(palette.foreground.color)
                            Text(item.subtitle)
                                .font(GoatTokens.Typography.caption)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if item.id != items.last?.id {
                    Divider().overlay(palette.border.color)
                }
            }
        }
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
    }
}

/// Offline / queued outbox strip exposing Retry and Cancel actions per queued message.
public struct ThreadOutboxStripView: View {
    @Environment(\.goatPalette) private var palette
    public let entries: [OutboxMessageEntry]
    public let onRetry: (String) -> Void
    public let onCancel: (String) -> Void

    public init(
        entries: [OutboxMessageEntry],
        onRetry: @escaping (String) -> Void,
        onCancel: @escaping (String) -> Void
    ) {
        self.entries = entries
        self.onRetry = onRetry
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(entries) { entry in
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.warning.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.text.isEmpty ? "Queued attachment" : entry.text)
                            .font(GoatTokens.Typography.caption)
                            .foregroundStyle(palette.foreground.color)
                            .lineLimit(1)
                        Text(entry.createdLabel)
                            .font(GoatTokens.Typography.badge)
                            .foregroundStyle(palette.foregroundMuted.color)
                    }
                    Spacer()
                    GoatSecondaryButton("Retry") {
                        onRetry(entry.id)
                    }
                    Button {
                        onCancel(entry.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.iconMuted.color)
                            .goatMinTouchTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel queued message")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .goatCardStyle(palette)
            }
        }
    }
}

/// Layout mode of the RN-exact floating composer capsule (`MOBILE_COMPOSER`):
/// starts as a single compact 1-row pill (`48pt`) and expands smoothly to a 2-row capsule
/// with full-width editor above a quiet bottom control rail when multiline, long text, or attachments exist.
public enum ComposerCapsuleLayoutMode: Sendable, Equatable {
    case compactOneRow
    case expandedTwoRow

    public static func resolve(
        isMultilineDraft: Bool,
        hasStagedAttachments: Bool
    ) -> ComposerCapsuleLayoutMode {
        (isMultilineDraft || hasStagedAttachments) ? .expandedTwoRow : .compactOneRow
    }
}

/// Pure visual specification for the RN-exact floating composer capsule (`MOBILE_COMPOSER`),
/// keeping every surface hex, border opacity, radius, and opaque disabled contrast ratio testable.
public struct ComposerCapsuleStyle: Sendable, Equatable {
    public static let compactRowHeight: CGFloat = GoatTokens.Layout.minTouchTarget
    public static let verticalPadding: CGFloat = 2
    public static let actionCircleSize: CGFloat = 32
    public static let stopSquareSize: CGFloat = 11
    public static let stopSquareCornerRadius: CGFloat = 2.5
    public static let horizontalScreenInset: CGFloat = 12
    public static let expandedEditorHorizontalPadding: CGFloat = 14

    public let isDark: Bool
    public let cornerRadius: CGFloat
    public let surface: GoatHexColor
    public let border: GoatHexColor
    public let borderOpacity: Double
    public let shadowOpacity: Double
    public let shadowRadius: CGFloat
    public let shadowYOffset: CGFloat
    public let sendEnabledBackground: GoatHexColor
    public let sendEnabledForeground: GoatHexColor
    public let sendDisabledBackground: GoatHexColor
    public let sendDisabledForeground: GoatHexColor
    public let stopBackground: GoatHexColor
    public let stopForeground: GoatHexColor
    public let stopPendingBackground: GoatHexColor

    public static func resolved(for palette: GoatColorPalette) -> ComposerCapsuleStyle {
        let isDark = palette.screen.relativeLuminance < 0.18
        let surface = isDark ? palette.groupedCard : palette.card
        return ComposerCapsuleStyle(
            isDark: isDark,
            cornerRadius: GoatTokens.Radius.composerCompact,
            surface: surface,
            border: palette.border,
            borderOpacity: isDark ? 0.68 : 0.85,
            shadowOpacity: isDark ? 0.30 : 0.08,
            shadowRadius: isDark ? 16 : 12,
            shadowYOffset: 4,
            sendEnabledBackground: palette.primary,
            sendEnabledForeground: palette.primaryForeground,
            sendDisabledBackground: palette.iconMuted,
            sendDisabledForeground: palette.primaryForeground,
            stopBackground: palette.primary,
            stopForeground: palette.primaryForeground,
            stopPendingBackground: palette.iconMuted
        )
    }
}

/// Full composer bar with RN-exact floating `27pt` capsule, 1-row compact -> 2-row expanded geometry,
/// monochrome `+` attachment trigger, quiet bottom rail phrase, solid monochrome Send/Stop CTA,
/// `@`/`/` autocomplete, and offline outbox queueing.
public struct ThreadComposerBarView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: ThreadDetailViewModel
    public let onMessageSent: () -> Void
    private let extras: ComposerPickerExtras
    @State private var isFileImporterPresented: Bool = false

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
            hasStagedAttachments: !viewModel.stagedAttachments.isEmpty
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

    private var composerCapsule: some View {
        let style = capsuleStyle
        let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)

        return Group {
            switch layoutMode {
            case .compactOneRow:
                compactOneRowContent
            case .expandedTwoRow:
                expandedTwoRowContent
            }
        }
        .padding(.vertical, ComposerCapsuleStyle.verticalPadding)
        .background(style.surface.color)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                style.border.color.opacity(style.borderOpacity),
                lineWidth: GoatTokens.Layout.borderWidth
            )
        )
        .shadow(
            color: Color.black.opacity(style.shadowOpacity),
            radius: style.shadowRadius,
            x: 0,
            y: style.shadowYOffset
        )
    }

    private var compactOneRowContent: some View {
        HStack(alignment: .center, spacing: 0) {
            attachmentButton

            plainComposerField
                .padding(.leading, 2)
                .padding(.trailing, 4)

            HStack(spacing: 2) {
                modelPickerTrigger(iconOnly: true)
                trailingActionButton
            }
            .padding(.trailing, 2)
        }
        .frame(minHeight: ComposerCapsuleStyle.compactRowHeight)
    }

    private var expandedTwoRowContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !viewModel.stagedAttachments.isEmpty {
                stagedAttachmentsStrip
            }

            plainComposerField
                .padding(.horizontal, ComposerCapsuleStyle.expandedEditorHorizontalPadding)
                .padding(.top, viewModel.stagedAttachments.isEmpty ? 10 : 6)
                .padding(.bottom, 4)

            HStack(alignment: .center, spacing: 0) {
                attachmentButton
                modelPickerTrigger(iconOnly: false)
                Spacer(minLength: 8)
                trailingActionButton
                    .padding(.trailing, 2)
            }
            .frame(minHeight: ComposerCapsuleStyle.compactRowHeight)
        }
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
            .buttonStyle(.plain)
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
            .buttonStyle(.plain)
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

/// Icon-only permission / execution mode cue for the closed composer rail (`PHIL-02`).
enum ComposerModeCue {
    static func symbolName(for modeLabel: String?) -> String {
        switch modeLabel {
        case AgentExecutionMode.plan.rawValue:
            return "list.bullet.clipboard"
        case AgentExecutionMode.ask.rawValue:
            return "lock.shield"
        default:
            return "checkmark.shield"
        }
    }

    static func isDefaultMode(_ modeLabel: String?) -> Bool {
        modeLabel == nil
    }
}

/// The closed composer rail's fused model phrase: `[⚡] [provider] Model Effort-or-∞ [mode icon] [▾]`.
/// Default values stay silent: no bolt at Standard speed, icon-only permission cue (`PHIL-02`, `PHIL-06`).
struct ComposerRailPhraseView: View {
    @Environment(\.goatPalette) private var palette
    let phrase: ComposerRailPhrase
    var iconOnly: Bool = false

    private var showsModeIcon: Bool {
        !iconOnly || !ComposerModeCue.isDefaultMode(phrase.modeLabel)
    }

    private var isNonDefaultMode: Bool {
        !ComposerModeCue.isDefaultMode(phrase.modeLabel)
    }

    var body: some View {
        HStack(spacing: iconOnly ? 4 : 5) {
            if phrase.boltCount > 0 {
                ComposerSpeedGlyph(level: phrase.boltCount >= 2 ? .ultrafast : .fast, size: 11)
            }
            if phrase.providerLabel != nil || iconOnly {
                GoatProviderGlyph(
                    provider: phrase.providerLabel,
                    size: iconOnly ? 16 : 14,
                    renderingMode: .monochrome,
                    decorative: true
                )
                .foregroundStyle(palette.icon.color)
            }
            if !iconOnly {
                Text(phrase.modelLabel)
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let effort = phrase.effortLabel {
                    Text(effort)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(1)
                }
            } else if phrase.isPersistent {
                Image(systemName: "infinity")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
            if showsModeIcon {
                Image(systemName: ComposerModeCue.symbolName(for: phrase.modeLabel))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isNonDefaultMode ? palette.icon.color : palette.iconMuted.color)
                    .accessibilityHidden(true)
            }
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(palette.iconMuted.color)
        }
        .padding(.horizontal, iconOnly ? 6 : 8)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .contentShape(Rectangle())
    }
}

/// Model, reasoning effort, and execution mode picker: one sheet in two stages (owner Option A, RN `#6356`).
///
/// Stage 1 is the compact effort sheet; its model line expands the same sheet upward into Stage 2, the model picker,
/// with the effort deck and dropdowns pinned in the thumb zone. Changes apply when the sheet closes, however it closes.
public struct ComposerModelPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.goatPalette) private var palette
    public let models: [ComposerModelOption]
    public let onSave: (ComposerConfiguration) -> Void
    public let onExtrasChange: ((ComposerPickerExtras) -> Void)?
    private let currentConfig: ComposerConfiguration
    private let traits: [String: ComposerModelTraits]
    private let extras: ComposerPickerExtras
    @State private var session: ComposerPickerSession
    @AppStorage("goat.composer.favoriteModelIDs") private var storedFavorites: String = ""

    /// - Parameters:
    ///   - traits: what each model offers (effort steps, speed, Persistent). Models without an entry fall back to
    ///     `ComposerModelTraits.inferred(from:)`, so speed and `∞` stay hidden until the host reports them.
    ///   - extras: the current speed and Persistent choice.
    ///   - onExtrasChange: receives speed and Persistent changes when the sheet closes.
    public init(
        models: [ComposerModelOption],
        currentConfig: ComposerConfiguration,
        traits: [String: ComposerModelTraits] = [:],
        extras: ComposerPickerExtras = ComposerPickerExtras(),
        initialStage: ComposerPickerStage = .effort,
        onSave: @escaping (ComposerConfiguration) -> Void,
        onExtrasChange: ((ComposerPickerExtras) -> Void)? = nil
    ) {
        self.models = models
        self.onSave = onSave
        self.onExtrasChange = onExtrasChange
        self.currentConfig = currentConfig
        self.traits = traits
        self.extras = extras
        self._session = State(
            initialValue: ComposerPickerSession(
                models: models,
                config: currentConfig,
                traits: traits,
                extras: extras,
                stage: initialStage
            )
        )
    }

    private var stateBinding: Binding<ComposerPickerState> {
        Binding(get: { session.state }, set: { session.update($0) })
    }

    private var detentSelection: Binding<PresentationDetent> {
        Binding(
            get: { session.state.stage == .models ? .large : .height(ComposerPickerLayout.effortStageHeight) },
            set: { next in
                var state = session.state
                if next == .large {
                    if state.stage != .models { state.expand() }
                } else {
                    state.collapse()
                }
                session.update(state)
            }
        )
    }

    public var body: some View {
        ComposerPickerStagesView(state: stateBinding) { dismiss() }
            .presentationDetents([.height(ComposerPickerLayout.effortStageHeight), .large], selection: detentSelection)
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(ComposerPickerLayout.sheetCornerRadius)
            .presentationBackground(palette.sheet.color)
            .onAppear(perform: restoreFavorites)
            .onChange(of: currentConfig) { _, _ in reconcile() }
            .onChange(of: models) { _, _ in reconcile() }
            .onChange(of: traits) { _, _ in reconcile() }
            .onChange(of: extras) { _, _ in reconcile() }
            .onChange(of: session.state.extras.favoriteModelIDs) { _, next in
                storedFavorites = next.sorted().joined(separator: "\n")
            }
            .onDisappear(perform: commit)
    }

    private func reconcile() {
        session.reconcile(models: models, config: currentConfig, traits: traits, extras: extras)
    }

    private func restoreFavorites() {
        var state = session.state
        let stored = Set(storedFavorites.split(separator: "\n").map(String.init))
        for id in stored where !state.extras.favoriteModelIDs.contains(id) {
            state.toggleFavorite(modelID: id)
        }
        session.update(state)
    }

    private func commit() {
        let changes = session.commit()
        if let config = changes.config {
            onSave(config)
        }
        if let extras = changes.extras {
            onExtrasChange?(extras)
        }
    }
}
