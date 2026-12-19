import Foundation
import SwiftUI
import XCTest
@testable import GoatMobileiOSCore

#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class SettingsChannelsConnectorsSnapshotTests: XCTestCase {
    func testWriteSnapshots() async throws {
        #if canImport(UIKit)
        guard let path = ProcessInfo.processInfo.environment["GOAT_SNAPSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set GOAT_SNAPSHOT_DIR to write snapshots")
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let channelStates: [(String, SettingsBotChannelsSnapshot)] = [
            ("empty", .available(computer: "Studio", connections: [])),
            ("connected", .available(computer: "Studio", connections: [.init(id: "slack", platform: .slack, name: "Slack", status: "connected")])),
            ("offline", .offline(computer: "Studio")),
            ("unpaired", .noComputer),
        ]
        var pages: [(String, AnyView)] = []
        for (name, state) in channelStates {
            let model = SettingsBotChannelsModel(load: { state })
            await model.refresh()
            pages.append(("channels-\(name)", AnyView(NavigationStack { SettingsBotChannelsPage(model: model) })))
        }
        for (name, state) in [("empty", SettingsBotConnectorsSnapshot.available(connectors: [])), ("unpaired", .noComputer)] {
            let model = SettingsBotConnectorsModel(load: { state }, canOpen: { _ in false }, onOpen: { _ in })
            await model.refresh()
            pages.append(("connectors-\(name)", AnyView(NavigationStack { SettingsBotConnectorsPage(model: model) })))
        }
        for (name, page) in pages {
            for scheme in [ColorScheme.light, .dark] {
                let palette = GoatColorPalette.resolved(for: scheme)
                let controller = UIHostingController(rootView: page.environment(\.goatPalette, palette).tint(palette.focus.color))
                controller.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
                let size = CGSize(width: 402, height: 1400)
                let window = UIWindow(frame: CGRect(origin: .zero, size: size))
                window.rootViewController = controller
                window.makeKeyAndVisible()
                controller.view.frame = window.bounds
                controller.view.layoutIfNeeded()
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
                let image = UIGraphicsImageRenderer(size: size).image { _ in
                    controller.view.layer.render(in: UIGraphicsGetCurrentContext()!)
                }
                let suffix = scheme == .dark ? "dark" : "light"
                try XCTUnwrap(image.pngData()).write(to: directory.appendingPathComponent("\(name)-\(suffix).png"))
                window.isHidden = true
            }
        }
        #else
        throw XCTSkip("Snapshot rendering needs UIKit")
        #endif
    }
}
