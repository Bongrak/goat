import SwiftUI

/// Where the composer's + menu "Media Studio" row goes (RN `ThreadComposer.tsx:1139-1146`: shown for a started
/// thread, opens Media Studio on the thread's environment).
@MainActor
enum ComposerMediaStudioEntry {
    static func action(
        explicit: (() -> Void)?,
        navigator: GoatNavigator?,
        environmentID: String?
    ) -> (() -> Void)? {
        explicit
    }
}
