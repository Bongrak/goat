import Testing
@testable import GoatMobileiOSCore

/// Scope menu per SettingsEnvironmentFilterHeader.tsx and settings-environment-filter.logic.ts:7-20.
@Suite("Settings scope menu")
struct SettingsScopeTests {
    private let available = ["m1", "m2", "m3"]

    @Test func startsOnAllEnvironmentsAndAllProjects() {
        let scope = SettingsScopeSelection()
        #expect(scope.environmentSummary(availableCount: 3) == "All environments")
        #expect(scope.projectLabel(groups: []) == "All projects")
        #expect(scope.menuSymbol == "line.3.horizontal.decrease")
        #expect(SettingsScopeSelection.menuTitle == "Settings scope")
        #expect(SettingsScopeSelection.accessibilityLabel == "Filter settings environments and projects")
        #expect(SettingsScopeSelection.allEnvironmentsActionTitle == "All connected environments")
    }

    @Test func togglingFromAllSelectsEveryOtherEnvironment() {
        var scope = SettingsScopeSelection()
        scope.toggleEnvironment("m2", available: available)
        #expect(scope.selectedIDs == ["m1", "m3"])
        #expect(scope.environmentSummary(availableCount: 3) == "2 environments")
        #expect(scope.menuSymbol == "line.3.horizontal.decrease.circle.fill")
        scope.toggleEnvironment("m3", available: available)
        #expect(scope.environmentSummary(availableCount: 3) == "1 environment")
    }

    @Test func selectingTheLastMissingEnvironmentReturnsToAll() {
        var scope = SettingsScopeSelection()
        scope.toggleEnvironment("m2", available: available)
        scope.toggleEnvironment("m2", available: available)
        #expect(scope.selectedIDs == nil)
        #expect(scope.menuSymbol == "line.3.horizontal.decrease")
    }

    @Test func unknownEnvironmentIsIgnored() {
        var scope = SettingsScopeSelection()
        scope.toggleEnvironment("ghost", available: available)
        #expect(scope.selectedIDs == nil)
    }

    @Test func projectLabelsIncludingArchivedAndVanished() {
        let groups = [SettingsProjectGroup(key: "a", label: "goat2", archived: false), SettingsProjectGroup(key: "b", label: "old", archived: true)]
        var scope = SettingsScopeSelection()
        #expect(SettingsScopeSelection.projectMenuLabel(groups[1]) == "old · Archived")
        #expect(SettingsScopeSelection.projectMenuLabel(groups[0]) == "goat2")
        scope.selectProject("a")
        #expect(scope.projectLabel(groups: groups) == "goat2")
        #expect(scope.menuSymbol == "line.3.horizontal.decrease.circle.fill")
        scope.selectProject("gone")
        #expect(scope.projectLabel(groups: groups) == "Unavailable project")
    }

    @Test func closingSettingsResetsBothSelections() {
        var scope = SettingsScopeSelection()
        scope.toggleEnvironment("m1", available: available)
        scope.selectProject("a")
        scope.reset()
        #expect(scope == SettingsScopeSelection())
    }

    @Test func scopedMachinesFollowTheSelection() {
        var scope = SettingsScopeSelection()
        #expect(scope.includes("m1"))
        scope.toggleEnvironment("m1", available: available)
        #expect(!scope.includes("m1"))
        #expect(scope.includes("m2"))
    }
}
