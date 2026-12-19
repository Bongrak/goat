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

    private func sourcesRoot(filePath: String = #filePath) -> URL {
        URL(fileURLWithPath: filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
    }
}
