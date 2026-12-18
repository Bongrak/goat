import Foundation

/// The Settings scope menu's selection (RN settings-environment-filter.tsx). It lives while Settings is open and is
/// cleared when Settings closes; it is never saved.
public struct SettingsScopeSelection: Equatable, Sendable {
    /// nil means every connected environment.
    public private(set) var selectedIDs: Set<String>?
    public private(set) var selectedProjectKey: String?

    public init() {}

    public static let menuTitle = "Settings scope"
    public static let accessibilityLabel = "Filter settings environments and projects"
    public static let allEnvironmentsActionTitle = "All connected environments"
    public static let allProjectsTitle = "All projects"

    /// RN toggleSettingsEnvironment (settings-environment-filter.logic.ts:7-20): from "all", toggling one id selects
    /// every other id; selecting the last missing id returns to "all"; an id that is not available is ignored.
    public mutating func toggleEnvironment(_ id: String, available: [String]) {
        guard available.contains(id) else { return }
        var next = selectedIDs ?? Set(available)
        if next.contains(id) { next.remove(id) } else { next.insert(id) }
        selectedIDs = next == Set(available) ? nil : next
    }

    public mutating func selectAllEnvironments() {
        selectedIDs = nil
    }

    public mutating func selectProject(_ key: String?) {
        selectedProjectKey = key
    }

    /// Settings closed (RN SettingsEnvironmentFilterProvider resets when `open` is false).
    public mutating func reset() {
        self = SettingsScopeSelection()
    }

    public func includes(_ id: String) -> Bool {
        selectedIDs?.contains(id) ?? true
    }

    public func isEnvironmentChecked(_ id: String) -> Bool {
        includes(id)
    }

    /// SettingsEnvironmentFilterHeader.tsx: filled icon while anything is narrowed.
    public var menuSymbol: String {
        selectedIDs == nil && selectedProjectKey == nil
            ? "line.3.horizontal.decrease"
            : "line.3.horizontal.decrease.circle.fill"
    }

    public func environmentSummary(availableCount: Int) -> String {
        guard let selectedIDs else { return "All environments" }
        return selectedIDs.count == 1 ? "1 environment" : "\(selectedIDs.count) environments"
    }

    public func projectLabel(groups: [SettingsProjectGroup]) -> String {
        guard let selectedProjectKey else { return Self.allProjectsTitle }
        return groups.first { $0.key == selectedProjectKey }?.label ?? "Unavailable project"
    }

    /// Menu row label for a project group (SettingsEnvironmentFilterHeader.tsx:229).
    public static func projectMenuLabel(_ group: SettingsProjectGroup) -> String {
        group.archived ? "\(group.label) · Archived" : group.label
    }
}
