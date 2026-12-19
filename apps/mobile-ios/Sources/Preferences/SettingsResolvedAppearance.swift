import SwiftUI

/// What the app root applies from Settings > Appearance (RN AppearancePreferencesProvider).
public struct SettingsResolvedAppearance: Equatable, Sendable {
    /// nil follows the system (RN themeMode "system").
    public let colorScheme: ColorScheme?
    public let lightTheme: GoatThemePaletteID
    public let darkTheme: GoatThemePaletteID

    public func theme(for scheme: ColorScheme) -> GoatThemePaletteID {
        scheme == .dark ? darkTheme : lightTheme
    }
}

extension SettingsPreferenceDocument {
    public var appearance: SettingsResolvedAppearance {
        let scheme: ColorScheme? = switch resolvedThemeMode {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
        return SettingsResolvedAppearance(colorScheme: scheme, lightTheme: resolvedLightThemeID, darkTheme: resolvedDarkThemeID)
    }
}
