import Foundation

extension PreviewGoatCoreClient {
    /// The demo launch lets a header Git action run for a few seconds so its running toast can be seen; tests and
    /// previews run without the launch argument and return at once.
    func previewGitActionPause(arguments: [String] = ProcessInfo.processInfo.arguments) async throws {
        try checkForcedError()
        #if DEBUG
        if arguments.contains("-goat-preview-demo") { // GoatPreviewDemoLaunch.argument; Protocols stays free of App types
            try await Task.sleep(for: .seconds(3))
        }
        #endif
    }

    /// The host's toast titles for a stacked action (RN `client-runtime/src/goat2/gitMethods.ts:197-209`).
    static func previewGitToastTitle(_ action: ThreadGitStackedAction, hadPullRequest: Bool) -> String {
        switch action {
        case .createPR, .commitPushPR: return hadPullRequest ? "Pull request updated" : "Pull request created"
        case .push, .commitPush: return "Changes pushed"
        case .commit: return "Changes committed"
        }
    }
}
