import SwiftUI
import XCTest
import WebKit
import PDFKit
@testable import GoatMobileiOSCore
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class FileViewerSnapshotTests: XCTestCase {
    func testViewerSnapshots() async throws {
        guard let path = ProcessInfo.processInfo.environment["GOAT_SNAPSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set GOAT_SNAPSHOT_DIR to write snapshots")
        }
        #if canImport(UIKit)
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, palette, scheme) in [("light", GoatColorPalette.light, ColorScheme.light), ("dark", GoatColorPalette.dark, ColorScheme.dark)] {
            for fixture in ["html", "pdf", "error"] {
                let file = fixture == "error" ? "fixtures/example.html" : "fixtures/example.\(fixture)"
                let model = FileScreenViewModel(scope: .thread("preview"), client: PreviewGoatCoreClient(), path: file, line: nil)
                await model.load()
                if fixture == "error" { model.assetFailure = .unavailable; model.state = .failed("unavailable") }
                let root = NavigationStack { FileScreen(viewModel: model) }.environment(\.goatPalette, palette).environment(\.colorScheme, scheme)
                let controller = UIHostingController(rootView: root)
                controller.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
                controller.safeAreaRegions = []
                let size = CGSize(width: 393, height: 852)
                let window = UIWindow(frame: CGRect(origin: .zero, size: size))
                window.rootViewController = controller
                window.makeKeyAndVisible()
                controller.view.frame = window.bounds
                controller.view.layoutIfNeeded()
                var ready = fixture == "error"
                var webCapture: (UIImage, CGRect)?
                for _ in 0..<100 where !ready {
                    controller.view.layoutIfNeeded()
                    if fixture == "html", let webView = descendant(controller.view, of: WKWebView.self) {
                        if webView.bounds.width > 100, webView.bounds.height > 100, !webView.isLoading,
                           let text = try? await webView.evaluateJavaScript("document.body ? document.body.innerText : ''") as? String,
                           text.contains("Project notes") {
                            let snapshot = try await webView.takeSnapshot(configuration: nil)
                            if let image = snapshot.cgImage, try contrast(image) > 8 {
                                webCapture = (snapshot, webView.convert(webView.bounds, to: controller.view))
                                ready = true
                            }
                        }
                    } else if fixture == "pdf", let pdfView = descendant(controller.view, of: PDFView.self) {
                        ready = pdfView.document != nil
                    }
                    if !ready {
                        // discipline-allow: test-fixed-sleep Bounded polling for viewer readiness, not a child-process deadline.
                        try await Task.sleep(for: .milliseconds(50))
                    }
                }
                XCTAssertTrue(ready, "Preview did not become ready: \(fixture)")
                let format = UIGraphicsImageRendererFormat()
                format.scale = 2
                controller.view.layoutIfNeeded()
                let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                    controller.view.layer.render(in: context.cgContext)
                    if let (snapshot, bounds) = webCapture { snapshot.draw(in: bounds) }
                }
                XCTAssertGreaterThan(try contrast(XCTUnwrap(image.cgImage)), 8, "Blank snapshot: \(fixture) \(name)")
                try XCTUnwrap(image.pngData()).write(to: directory.appendingPathComponent("s6c-\(fixture)-\(name).png"))
                window.isHidden = true
            }
        }
        #else
        _ = path
        throw XCTSkip("Snapshots require UIKit")
        #endif
    }

    #if canImport(UIKit)
    private func contrast(_ image: CGImage) throws -> Int {
        var pixels = [UInt8](repeating: 0, count: 128 * 128)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 128, height: 128, bitsPerComponent: 8,
                                                 bytesPerRow: 128, space: CGColorSpaceCreateDeviceGray(),
                                                 bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 128, height: 128))
        }
        return Int(pixels.max() ?? 0) - Int(pixels.min() ?? 0)
    }

    private func descendant<T: UIView>(_ root: UIView, of type: T.Type) -> T? {
        if let match = root as? T { return match }
        for child in root.subviews {
            if let match = descendant(child, of: type) { return match }
        }
        return nil
    }
    #endif
}
