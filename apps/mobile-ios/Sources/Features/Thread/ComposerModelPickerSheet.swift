import SwiftUI
import UniformTypeIdentifiers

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
