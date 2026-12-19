import SwiftUI
import XCTest
@testable import GoatMobileiOSCore
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// A pushed route replaced in place (the files inspector picking a second file over a focused `ThreadFile`,
/// RN `ThreadRouteScreen.tsx:715-729`) must draw the new route, not keep the first screen's state.
@MainActor
final class S1RouteIdentityTests: XCTestCase {
    @MainActor
    private final class Recorder {
        var appeared: [String] = []
    }

    /// A screen that keeps its route in `@State`, as `FileRouteScreen` keeps its view model.
    private struct StateProbe: View {
        @State private var path: String
        let recorder: Recorder

        init(path: String, recorder: Recorder) {
            _path = State(initialValue: path)
            self.recorder = recorder
        }

        var body: some View {
            Text(path).onAppear { recorder.appeared.append(path) }
        }
    }

    private struct Host: View {
        @Bindable var navigator: GoatNavigator

        var body: some View {
            NavigationStack(path: $navigator.path) {
                Text("root").goatRouteDestinations()
            }
            .environment(navigator)
        }
    }

    private func pump() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
    }

    func testReplacingThePushedRouteDrawsTheNewRoutesScreen() throws {
        let navigator = GoatNavigator(
            registry: GoatDestinationRegistry(),
            effects: .none,
            onUnregisteredRoute: { route in XCTFail("Unregistered route \(route.name.rawValue)") }
        )
        let recorder = Recorder()
        navigator.registry.register(.threadFile) { route in
            if case .threadFile(_, let path, _) = route {
                StateProbe(path: path, recorder: recorder)
            }
        }
        let context = GoatFilesContext(environmentId: "mac-studio", threadId: "thr-1")
        navigator.path = [.threadFile(context, path: "Sources/App.swift")]

        #if canImport(UIKit)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 820, height: 1180))
        window.rootViewController = UIHostingController(rootView: Host(navigator: navigator))
        window.makeKeyAndVisible()
        #else
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 820, height: 1180), styleMask: [.titled], backing: .buffered, defer: false
        )
        // The test owns the window; close() must not release it a second time.
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Host(navigator: navigator))
        window.orderFront(nil)
        #endif
        defer {
            #if canImport(UIKit)
            window.isHidden = true
            #else
            window.close()
            #endif
        }
        pump()
        XCTAssertEqual(recorder.appeared.last, "Sources/App.swift")

        navigator.path[navigator.path.count - 1] = .threadFile(context, path: "README.md")
        pump()
        XCTAssertEqual(recorder.appeared.last, "README.md", "The replaced route draws its own screen state")
    }

    /// A screen that keeps a token in `@State` and records each line it is given.
    private struct LineProbe: View {
        @State private var token = UUID()
        let line: Int?
        let recorder: LineRecorder

        var body: some View {
            Text("\(line ?? 0)")
                .onAppear { recorder.seen.append(LineRecorder.Entry(token: token, line: line)) }
                .onChange(of: line) { _, line in recorder.seen.append(LineRecorder.Entry(token: token, line: line)) }
        }
    }

    @MainActor
    private final class LineRecorder {
        struct Entry: Equatable { let token: UUID; let line: Int? }
        var seen: [Entry] = []
    }

    /// The same file at another line scrolls the open file screen; RN keys only the source view by the line
    /// (`ThreadFilesRouteScreen.tsx:243,585-593`), so the screen and its loaded file stay.
    func testTheSameFileAtAnotherLineKeepsTheScreen() throws {
        let navigator = GoatNavigator(
            registry: GoatDestinationRegistry(),
            effects: .none,
            onUnregisteredRoute: { route in XCTFail("Unregistered route \(route.name.rawValue)") }
        )
        let recorder = LineRecorder()
        navigator.registry.register(.threadFile) { route in
            if case .threadFile(_, _, let line) = route {
                LineProbe(line: line, recorder: recorder)
            }
        }
        let context = GoatFilesContext(environmentId: "mac-studio", threadId: "thr-1")
        navigator.path = [.threadFile(context, path: "Sources/App.swift", line: 10)]
        let window = host(navigator)
        defer { close(window) }
        pump()
        let first = try XCTUnwrap(recorder.seen.last)
        XCTAssertEqual(first.line, 10)

        navigator.path[navigator.path.count - 1] = .threadFile(context, path: "Sources/App.swift", line: 42)
        pump()
        XCTAssertEqual(recorder.seen.last, LineRecorder.Entry(token: first.token, line: 42),
                       "The open screen takes the new line and keeps its state")
    }

    #if canImport(UIKit)
    private func host(_ navigator: GoatNavigator) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 820, height: 1180))
        window.rootViewController = UIHostingController(rootView: Host(navigator: navigator))
        window.makeKeyAndVisible()
        return window
    }

    private func close(_ window: UIWindow) { window.isHidden = true }
    #else
    private func host(_ navigator: GoatNavigator) -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 820, height: 1180), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Host(navigator: navigator))
        window.orderFront(nil)
        return window
    }

    private func close(_ window: NSWindow) { window.close() }
    #endif
}
