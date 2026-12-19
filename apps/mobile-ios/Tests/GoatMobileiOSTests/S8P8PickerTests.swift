import Foundation
import XCTest
@testable import GoatMobileiOSCore

final class S8P8PickerTests: XCTestCase {
    private static let serviceTier = ProviderOptionDescriptor.select(
        id: "serviceTier",
        label: "Service Tier",
        options: [
            ProviderOptionChoice(id: "default", label: "Standard", isDefault: true),
            ProviderOptionChoice(id: "fast", label: "Fast"),
            ProviderOptionChoice(id: "ultrafast", label: "Ultrafast"),
        ],
        currentValue: "default"
    )

    private static let persistence = ProviderOptionDescriptor.boolean(
        id: "persistenceMode",
        label: "Persistence",
        currentValue: false
    )

    // MARK: - P8B1-09

    @MainActor
    func testP8B1_09_RailPlacesSpeedBoltsAndInfinitySymbolAfterModelLabel() {
        let descriptors = [Self.serviceTier, Self.persistence]
        let fastHigh = ComposerRailPhrase(
            config: ComposerConfiguration(
                modelID: "gpt-astra",
                modelLabel: "GPT-6.3 Astra",
                effort: .high,
                optionSelections: [ProviderOptionSelection(id: "serviceTier", value: .string("fast"))]
            ),
            descriptors: descriptors,
            supportsEffort: true,
            providerLabel: "OpenAI"
        )
        XCTAssertEqual(
            ComposerRailPhraseView.slots(for: fastHigh, iconOnly: false),
            [.provider, .modelLabel("GPT-6.3 Astra"), .speedBolts(1), .effortLabel("High"), .chevron],
            "Speed bolts go after the model label in the rail (RN ComposerModelControl.tsx:66-89,146-180)"
        )

        let ultrafastPersistent = ComposerRailPhrase(
            config: ComposerConfiguration(
                modelID: "gpt-astra",
                modelLabel: "GPT-6.3 Astra",
                effort: .high,
                optionSelections: [
                    ProviderOptionSelection(id: "serviceTier", value: .string("ultrafast")),
                    ProviderOptionSelection(id: "persistenceMode", value: .bool(true)),
                ]
            ),
            descriptors: descriptors,
            supportsEffort: true,
            providerLabel: "OpenAI"
        )
        XCTAssertEqual(
            ComposerRailPhraseView.slots(for: ultrafastPersistent, iconOnly: false),
            [.provider, .modelLabel("GPT-6.3 Astra"), .speedBolts(2), .infinitySymbol, .chevron],
            "Ultrafast bolts and infinity SF Symbol go after the model label without rendering Unicode infinity text"
        )

        XCTAssertEqual(
            ComposerRailPhraseView.slots(for: ultrafastPersistent, iconOnly: true),
            [.provider, .chevron],
            "Compact icon-only rail keeps only the provider glyph and chevron (RN ComposerInlineControl)"
        )
    }

    func testP8B1_09_ThreadDetailViewHasNoHardDividerAboveComposer() throws {
        let source = try String(
            contentsOf: sourcesRoot().appendingPathComponent("Features/Thread/ThreadDetailView.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(
            source.contains("Divider()"),
            "ThreadDetailView must not draw a hard Divider above the floating composer (RN ThreadComposer.tsx:755-760)"
        )
    }

    // MARK: - P8B1-06

    func testP8B1_06_Stage2CopyUsesModelAndReasoning() {
        XCTAssertEqual(
            ComposerModelStageView.title,
            "Model & reasoning",
            "Stage 2 header must read 'Model & reasoning' (RN ThreadSettingsModelStage.tsx:375)"
        )
        XCTAssertEqual(
            ComposerModelStageView.collapseLabel,
            "Back to reasoning",
            "Stage 2 collapse button must read 'Back to reasoning' (RN ThreadSettingsModelStage.tsx:368)"
        )
    }

    func testP8B1_06_DefaultTagTracksPreviewedStepAndHidesDuringPersistent() {
        let model = ComposerModelOption(
            id: "gpt-astra",
            displayName: "GPT-6.3 Astra",
            providerLabel: "OpenAI",
            optionDescriptors: [Self.persistence]
        )
        let traits = [
            "gpt-astra": ComposerModelTraits(
                effortLevels: [.low, .medium, .high],
                defaultEffort: .medium
            ),
        ]
        let onHigh = ComposerPickerState(
            models: [model],
            config: ComposerConfiguration(modelID: "gpt-astra", modelLabel: "GPT-6.3 Astra", effort: .high),
            traits: traits
        )
        XCTAssertFalse(onHigh.showsDefaultTag(previewIndex: nil))
        XCTAssertTrue(
            onHigh.showsDefaultTag(previewIndex: 1),
            "Dragging onto the default step must show the Default tag (RN ThreadSettingsTraits.tsx:26-31)"
        )
        XCTAssertFalse(onHigh.showsDefaultTag(previewIndex: 0))

        let onDefault = ComposerPickerState(
            models: [model],
            config: ComposerConfiguration(modelID: "gpt-astra", modelLabel: "GPT-6.3 Astra", effort: .medium),
            traits: traits
        )
        XCTAssertTrue(onDefault.showsDefaultTag(previewIndex: nil))
        XCTAssertFalse(
            onDefault.showsDefaultTag(previewIndex: 2),
            "Dragging off the default step must hide the Default tag"
        )

        let persistent = ComposerPickerState(
            models: [model],
            config: ComposerConfiguration(
                modelID: "gpt-astra",
                modelLabel: "GPT-6.3 Astra",
                effort: .medium,
                optionSelections: [ProviderOptionSelection(id: "persistenceMode", value: .bool(true))]
            ),
            traits: traits
        )
        XCTAssertFalse(persistent.showsDefaultTag(previewIndex: 1))
    }

    func testP8B1_06_ReadOnlyRuntimeStaysDisabledAndFooterOptionsIncludesInteractionMode() {
        let model = ComposerModelOption(
            id: "claude",
            displayName: "Claude Opus 4.6",
            providerLabel: "Anthropic",
            optionDescriptors: [],
            supportedRuntimeModes: [.fullAccess],
            showsInteractionModeToggle: true
        )
        var state = ComposerPickerState(
            models: [model],
            config: ComposerConfiguration(
                modelID: "claude",
                modelLabel: "Claude Opus 4.6",
                runtimeMode: .approvalRequired
            ),
            canUpdateRuntime: false,
            planModeEnabled: true
        )
        XCTAssertFalse(state.isRuntimeEditable, "Immutable runtime must not expose an editable menu")
        XCTAssertTrue(state.showsReadOnlyRuntime, "Immutable runtime must render a disabled read-only Runtime item (RN ThreadSettingsControls.tsx:324-326,469-475)")
        XCTAssertEqual(state.displayedRuntime, .approvalRequired, "Immutable runtime must not snap to a model default")
        state.setRuntime(.fullAccess)
        XCTAssertEqual(state.config.runtimeMode, .approvalRequired, "Immutable runtime must ignore writes")
        state.selectModel(id: "claude")
        XCTAssertEqual(state.config.runtimeMode, .approvalRequired, "Switching models with immutable runtime must keep the existing runtime")

        XCTAssertTrue(state.showsInteractionMode)
        XCTAssertTrue(
            state.showsFooterOptionsMenu,
            "Footer Options menu must appear when showsInteractionMode is enabled even without extra descriptors (RN ThreadSettingsControls.tsx:449)"
        )
    }

    private func sourcesRoot(filePath: String = #filePath) -> URL {
        URL(fileURLWithPath: filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
    }
}
