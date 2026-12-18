import Foundation
import SwiftUI
import XCTest
#if canImport(ImageIO)
import ImageIO
#endif
@testable import GoatMobileiOSCore

// Wave 12D-iOS: iPad adaptive split chrome, hardware keyboard commands, Live Activity state and Watch bridge.
// Strict RN parity (origin/goat2): apps/mobile/src/lib/layout.ts, apps/mobile/modules/goat-native-controls/ios/
// GoatKeyboardCommandsModule.swift, features/keyboard/*, features/agent-awareness/{localAgentActivity,
// localAgentActivityRuntime,penLiveActivityBridge,liveActivityIntervals,liveActivityPreferences}.ts,
// widgets/AgentActivity.tsx and features/watch/*.

// MARK: - Adaptive split layout (lib/layout.ts native iOS path)

final class Wave12DAdaptiveLayoutTests: XCTestCase {
    private let defaults = AdaptivePanePreferences()

    private func layout(
        _ viewport: AdaptiveViewport,
        inspector: Bool = false,
        preferences: AdaptivePanePreferences = AdaptivePanePreferences()
    ) -> AdaptiveWorkspaceLayout {
        AdaptiveWorkspaceLayout.derive(viewport: viewport, preferences: preferences, inspectorRequested: inspector)
    }

    func testMetricsMatchRNLayoutConstants() {
        XCTAssertEqual(AdaptiveSplitMetrics.sidebarMinWidth, 280)
        XCTAssertEqual(AdaptiveSplitMetrics.sidebarMaxWidth, 380)
        XCTAssertEqual(AdaptiveSplitMetrics.sidebarWidthRatio, 0.32)
        XCTAssertEqual(AdaptiveSplitMetrics.detailMinWidth, 320)
        XCTAssertEqual(AdaptiveSplitMetrics.inspectorMinViewportWidth, 820)
        XCTAssertEqual(AdaptiveSplitMetrics.auxiliaryPaneMinWidth, 260)
        XCTAssertEqual(AdaptiveSplitMetrics.inspectorMinMainWidth, 320)
        XCTAssertEqual(AdaptiveSplitMetrics.defaultInspectorFraction, 0.4)
        XCTAssertEqual(AdaptiveSplitMetrics.chatContentMaxWidth, 760)
        // #6414: 34pt avatar centered in a 36pt frame, inside a 44pt hit target.
        XCTAssertEqual(AdaptiveSplitMetrics.accountAvatarDiameter, 34)
        XCTAssertEqual(AdaptiveSplitMetrics.accountAvatarFrame, 36)
        XCTAssertGreaterThanOrEqual(AdaptiveSplitMetrics.headerHitTarget, GoatTokens.Layout.minTouchTarget)
        // Floating chrome shadow from RN's L3 float (shadowRadius 16, y 8).
        XCTAssertEqual(AdaptiveSplitMetrics.floatingShadowRadius, 16)
        XCTAssertEqual(AdaptiveSplitMetrics.floatingShadowYOffset, 8)
    }

    func testIPadMiniPortraitIsSidebarAndDetailWithoutInspector() {
        let result = layout(.iPadMiniPortrait, inspector: true)
        XCTAssertEqual(result.variant, .split)
        XCTAssertTrue(result.usesSplitView)
        XCTAssertEqual(result.listPaneWidth, 280) // round(744 * 0.32) = 238 -> 280
        XCTAssertFalse(result.inspectorSupported) // 744 < 820
        XCTAssertFalse(result.inspectorVisible)
        XCTAssertNil(result.inspectorWidth)
        XCTAssertEqual(result.detailWidth, 464)
        XCTAssertEqual(result.columns, .sidebarDetail)
    }

    func testIPadMiniLandscapeSidebarStepsAsideForInspector() {
        let result = layout(.iPadMiniLandscape, inspector: true)
        XCTAssertEqual(result.listPaneWidth, 363) // round(1133 * 0.32)
        XCTAssertTrue(result.inspectorSupported)
        XCTAssertEqual(result.inspectorWidth!, 453.2, accuracy: 0.001)
        XCTAssertTrue(result.sidebarSuppressedByInspector) // 1133 - 363 - 453.2 < 320
        XCTAssertFalse(result.sidebarVisible)
        XCTAssertEqual(result.columns, .detailInspector)
        XCTAssertEqual(result.detailWidth, 1133 - 453.2, accuracy: 0.001)
        // Without an inspector the mini landscape keeps the sidebar.
        XCTAssertEqual(layout(.iPadMiniLandscape).columns, .sidebarDetail)
        // The sidebar steps aside only when the inspector is wider than 450 (1133 - 363 - 320).
        let narrowInspector = AdaptivePanePreferences(inspectorFraction: 449.0 / 1133.0)
        XCTAssertEqual(layout(.iPadMiniLandscape, inspector: true, preferences: narrowInspector).columns, .sidebarDetailInspector)
    }

    func testIPadPro11PortraitAndLandscape() {
        let portrait = layout(.iPadPro11Portrait, inspector: true)
        XCTAssertEqual(portrait.listPaneWidth, 280)
        XCTAssertEqual(portrait.inspectorWidth!, 333.6, accuracy: 0.001)
        XCTAssertTrue(portrait.sidebarSuppressedByInspector)
        XCTAssertEqual(portrait.columns, .detailInspector)
        // Every legal inspector width (>= 260) exceeds the 234 threshold, so portrait 11" never keeps three columns.
        let minimum = AdaptivePanePreferences(inspectorFraction: 0.01)
        XCTAssertEqual(layout(.iPadPro11Portrait, inspector: true, preferences: minimum).inspectorWidth, 260)
        XCTAssertEqual(layout(.iPadPro11Portrait, inspector: true, preferences: minimum).columns, .detailInspector)

        let landscape = layout(.iPadPro11Landscape, inspector: true)
        XCTAssertEqual(landscape.listPaneWidth, 380) // round(1210 * 0.32) = 387 -> 380
        XCTAssertEqual(landscape.inspectorWidth!, 484, accuracy: 0.001)
        XCTAssertFalse(landscape.sidebarSuppressedByInspector)
        XCTAssertEqual(landscape.columns, .sidebarDetailInspector)
        XCTAssertEqual(landscape.detailWidth, 346, accuracy: 0.001)
    }

    func testIPadPro13PortraitAndLandscape() {
        let portrait = layout(.iPadPro13Portrait, inspector: true)
        XCTAssertEqual(portrait.listPaneWidth, 330) // round(1032 * 0.32)
        XCTAssertEqual(portrait.inspectorWidth!, 412.8, accuracy: 0.001)
        XCTAssertTrue(portrait.sidebarSuppressedByInspector)
        XCTAssertEqual(portrait.columns, .detailInspector)
        // 13" portrait steps aside only above 382 (1032 - 330 - 320).
        let narrow = AdaptivePanePreferences(inspectorFraction: 380.0 / 1032.0)
        XCTAssertEqual(layout(.iPadPro13Portrait, inspector: true, preferences: narrow).columns, .sidebarDetailInspector)

        let landscape = layout(.iPadPro13Landscape, inspector: true)
        XCTAssertEqual(landscape.listPaneWidth, 380)
        XCTAssertEqual(landscape.inspectorWidth!, 550.4, accuracy: 0.001)
        XCTAssertEqual(landscape.columns, .sidebarDetailInspector)
        XCTAssertEqual(landscape.detailWidth, 445.6, accuracy: 0.001)
        XCTAssertEqual(landscape.chatContentWidth, 445.6, accuracy: 0.001)
        XCTAssertEqual(layout(.iPadPro13Landscape).chatContentWidth, AdaptiveSplitMetrics.chatContentMaxWidth)
    }

    func testSplitViewSlideOverAndStageManagerFollowSizeClassAndUsableWidth() {
        // Half Split View: mini 566.5 is below 600; 11" (605) and 13" (688) split while the size class stays regular.
        XCTAssertEqual(layout(AdaptiveViewport(width: 566.5, height: 744, sizeClass: .regular)).variant, .compact)
        XCTAssertEqual(layout(AdaptiveViewport(width: 605, height: 834, sizeClass: .regular)).variant, .split)
        XCTAssertEqual(layout(AdaptiveViewport(width: 688, height: 1032, sizeClass: .regular)).variant, .split)
        XCTAssertEqual(layout(AdaptiveViewport(width: 688, height: 1032, sizeClass: .compact)).variant, .compact)
        // Thirds and Slide Over are compact.
        XCTAssertEqual(layout(AdaptiveViewport(width: 320, height: 1032, sizeClass: .compact)).columns, .single)
        XCTAssertEqual(layout(AdaptiveViewport(width: 375, height: 1032, sizeClass: .compact)).columns, .single)
        XCTAssertEqual(layout(AdaptiveViewport(width: 438, height: 1376, sizeClass: .compact)).variant, .compact)
        // iPhone.
        XCTAssertEqual(layout(.iPhone).variant, .compact)
        XCTAssertEqual(layout(.iPhone).detailWidth, AdaptiveViewport.iPhone.width)
        // Stage Manager: native split needs regular and usable width >= 600 (not the 720 JS breakpoint), no height floor.
        XCTAssertEqual(layout(AdaptiveViewport(width: 600, height: 380, sizeClass: .regular)).variant, .split)
        XCTAssertEqual(layout(AdaptiveViewport(width: 599, height: 900, sizeClass: .regular)).variant, .compact)
        XCTAssertEqual(layout(AdaptiveViewport(width: 640, height: 900, sizeClass: .regular, horizontalSafeArea: 48)).variant, .compact)
        // Sidebar ratio uses the full width; the inspector max subtracts the safe area.
        let safe = layout(AdaptiveViewport(width: 1000, height: 800, sizeClass: .regular, horizontalSafeArea: 40), inspector: true)
        XCTAssertEqual(safe.listPaneWidth, 320)
        XCTAssertEqual(
            AdaptiveSplitMetrics.nativeInspectorWidth(viewportWidth: 1000, horizontalSafeArea: 40, fraction: 0.9),
            600, accuracy: 0.001
        )
        XCTAssertEqual(
            AdaptiveSplitMetrics.nativeInspectorWidth(viewportWidth: 900, horizontalSafeArea: 300, fraction: 0.5),
            280, accuracy: 0.001
        )
    }

    func testStageManagerResizeSweepNeverProducesNarrowDetail() {
        for width in stride(from: CGFloat(300), through: 1376, by: 7) {
            for inspector in [false, true] {
                let result = layout(AdaptiveViewport(width: width, height: 900, sizeClass: width >= 507 ? .regular : .compact), inspector: inspector)
                if result.usesSplitView {
                    XCTAssertGreaterThanOrEqual(result.detailWidth, AdaptiveSplitMetrics.detailMinWidth - 0.001, "width \(width)")
                    if let list = result.listPaneWidth {
                        XCTAssertTrue((280...380).contains(list), "width \(width)")
                    }
                } else {
                    XCTAssertEqual(result.columns, .single)
                }
            }
        }
    }

    func testSidebarPinAndToggleLabels() {
        XCTAssertTrue(AdaptiveWorkspaceLayout.isPrimarySidebarPinned(isListRoot: true, usesSplitView: false))
        XCTAssertFalse(AdaptiveWorkspaceLayout.isPrimarySidebarPinned(isListRoot: true, usesSplitView: true))
        XCTAssertFalse(AdaptiveWorkspaceLayout.isPrimarySidebarPinned(isListRoot: false, usesSplitView: false))
        XCTAssertEqual(layout(.iPadPro13Landscape).sidebarToggleLabel, "Maximize content")
        let hidden = layout(.iPadPro13Landscape, preferences: AdaptivePanePreferences(sidebarPreferredVisible: false))
        XCTAssertEqual(hidden.sidebarToggleLabel, "Show thread sidebar")
        XCTAssertEqual(hidden.columns, .detail)
    }
}

// MARK: - State survives compact <-> regular transitions

@MainActor
final class Wave12DAdaptiveStateTests: XCTestCase {
    func testSelectionDraftsAndPreferencesSurviveEverySizeClassTransition() {
        let state = AdaptiveWorkspaceState()
        state.select(tab: .threads)
        state.selectThread("thr-1")
        state.setDraft("half-written 한글 reply", for: "thr-1")
        state.setDraft("other draft", for: "thr-2")
        state.showInspector()

        let path: [AdaptiveViewport] = [
            .iPadPro13Landscape,
            AdaptiveViewport(width: 688, height: 1032, sizeClass: .regular),
            AdaptiveViewport(width: 375, height: 1032, sizeClass: .compact),
            .iPadMiniPortrait,
            AdaptiveViewport(width: 320, height: 1133, sizeClass: .compact),
            .iPadPro11Landscape,
        ]
        for viewport in path {
            let result = state.layout(for: viewport)
            XCTAssertEqual(state.selectedThreadID, "thr-1", "\(viewport)")
            XCTAssertEqual(state.draft(for: "thr-1"), "half-written 한글 reply", "\(viewport)")
            XCTAssertEqual(state.draft(for: "thr-2"), "other draft", "\(viewport)")
            XCTAssertEqual(state.selectedTab, .threads)
            XCTAssertTrue(state.preferences.sidebarPreferredVisible)
            XCTAssertTrue(state.preferences.inspectorPreferredVisible)
            if result.usesSplitView {
                XCTAssertNotEqual(result.columns, .single)
            } else {
                XCTAssertEqual(state.compactColumn, .detail)
            }
        }
        XCTAssertEqual(state.layout(for: .iPadPro11Landscape).columns, .sidebarDetailInspector)
    }

    func testCompactListRootIsPinnedSoRegularReopensWithSidebar() {
        let state = AdaptiveWorkspaceState()
        let compact = AdaptiveViewport(width: 375, height: 1032, sizeClass: .compact)
        XCTAssertTrue(state.isListRoot)
        XCTAssertEqual(state.compactColumn, .list)
        state.toggleSidebar(in: compact)
        XCTAssertTrue(state.preferences.sidebarPreferredVisible, "a compact list root must not store a hidden sidebar")
        XCTAssertEqual(state.layout(for: .iPadPro13Landscape).columns, .sidebarDetail)
        // A split list root may collapse it.
        state.toggleSidebar(in: .iPadPro13Landscape)
        XCTAssertFalse(state.preferences.sidebarPreferredVisible)
        state.toggleSidebar(in: .iPadPro13Landscape)
        XCTAssertTrue(state.preferences.sidebarPreferredVisible)
    }

    func testToggleWhileInspectorSuppressesSidebarClosesInspectorAndShowsSidebar() {
        let state = AdaptiveWorkspaceState()
        state.selectThread("thr-1")
        state.showInspector()
        XCTAssertTrue(state.layout(for: .iPadPro11Portrait).sidebarSuppressedByInspector)
        state.toggleSidebar(in: .iPadPro11Portrait)
        XCTAssertFalse(state.preferences.inspectorPreferredVisible)
        XCTAssertTrue(state.preferences.sidebarPreferredVisible)
        XCTAssertEqual(state.layout(for: .iPadPro11Portrait).columns, .sidebarDetail)
    }

    func testSelectingADetailClosesTheFileInspectorAndBackKeepsDrafts() {
        let state = AdaptiveWorkspaceState()
        state.selectThread("thr-1")
        state.showInspector()
        state.setDraft("keep me", for: "thr-1")
        state.selectThread("thr-2")
        XCTAssertFalse(state.preferences.inspectorPreferredVisible)
        state.back()
        XCTAssertNil(state.selectedThreadID)
        XCTAssertEqual(state.compactColumn, .list)
        XCTAssertEqual(state.draft(for: "thr-1"), "keep me")
        state.setDraft("", for: "thr-1")
        XCTAssertEqual(state.draft(for: "thr-1"), "")
    }
}

// MARK: - Hardware keyboard (GoatKeyboardCommandsModule.swift verbatim)

@MainActor
final class Wave12DKeyboardTests: XCTestCase {
    func testPadTableIsRNVerbatimInOrder() {
        let table = GoatKeyboardShortcutRegistry.shortcuts(for: .pad)
        let rows = table.map { "\($0.command.identifier)|\($0.chord.displayLabel)|\($0.title)" }
        var expected = [
            "newTask|⌘N|New Task",
            "focusSearch|⌘F|Find",
            "commandPalette|⌘K|Command Palette",
            "paletteNext|↓|Next Result",
            "palettePrevious|↑|Previous Result",
            "paletteDismiss|⎋|Close Command Palette",
            "back|⌘[|Back",
            "files|⇧⌘F|Open Files",
            "terminal|⇧⌘T|Open Terminal",
            "review|⇧⌘R|Open Review",
            "copyThreadReference|⇧⌘C|Copy PR Link or Thread",
            "toggleSidebar|⌘\\|Toggle Sidebar",
            "cycleHost|⇧⌘H|Next Machine",
        ]
        expected += (1...9).map { "thread.jump.\($0)|⌘\($0)|Go to Thread \($0)" }
        XCTAssertEqual(rows, expected)
        XCTAssertTrue(table.allSatisfy(\.wantsPriorityOverSystemBehavior))
        let arrows = table.filter { [.paletteNext, .palettePrevious, .paletteDismiss].contains($0.command) }
        XCTAssertEqual(arrows.map(\.chord.modifiers), [[], [], []])
        XCTAssertEqual(GoatKeyboardShortcutRegistry.conflictingChords(for: .pad), [])
    }

    func testPhoneTableUsesFocusSearchOnCommandKAndHasNoThreadJumps() {
        let table = GoatKeyboardShortcutRegistry.shortcuts(for: .phone)
        XCTAssertEqual(table.count, 13)
        let commandK = table.first { $0.chord == GoatKeyChord(input: .character("k"), modifiers: .command) }
        XCTAssertEqual(commandK?.command, .focusSearch)
        XCTAssertEqual(commandK?.title, "Focus Search")
        XCTAssertFalse(table.contains { if case .threadJump = $0.command { return true } else { return false } })
        XCTAssertEqual(GoatKeyboardShortcutRegistry.conflictingChords(for: .phone), [])
    }

    func testCommandIdentifiersRoundTrip() {
        for shortcut in GoatKeyboardShortcutRegistry.shortcuts(for: .pad) {
            XCTAssertEqual(GoatKeyboardCommand(identifier: shortcut.command.identifier), shortcut.command)
        }
        XCTAssertNil(GoatKeyboardCommand(identifier: "thread.jump.10"))
        XCTAssertNil(GoatKeyboardCommand(identifier: "send"))
    }

    func testMarkedTextBlocksOnlyPaletteCommands() {
        let blocked = GoatKeyboardShortcutRegistry.shortcuts(for: .pad)
            .map(\.command)
            .filter(GoatKeyboardShortcutRegistry.blocksDuringMarkedText)
        XCTAssertEqual(blocked, [.commandPalette, .paletteNext, .palettePrevious, .paletteDismiss])
    }

    func testEnabledCommandsMirrorTheRNProvider() {
        func enabled(_ path: String, registered: Set<GoatKeyboardCommand> = [], canGoBack: Bool = false, local: Bool = true) -> Set<GoatKeyboardCommand> {
            GoatKeyboardShortcutRegistry.enabledCommands(
                GoatKeyboardEnablementContext(pathname: path, registeredCommands: registered, canGoBack: canGoBack, showsLocalWorkspace: local)
            )
        }
        let jumps = Set((1...9).map(GoatKeyboardCommand.threadJump))
        XCTAssertEqual(enabled("/"), [.newTask, .commandPalette])
        XCTAssertEqual(enabled("/", canGoBack: true), [.newTask, .commandPalette, .back])
        XCTAssertEqual(enabled("/", registered: jumps.union([.focusSearch, .toggleSidebar])), jumps.union([.newTask, .commandPalette, .focusSearch, .toggleSidebar]))
        XCTAssertEqual(enabled("/settings", registered: jumps), [.newTask, .commandPalette, .back])
        XCTAssertEqual(
            enabled("/threads/env-1/thr-1", registered: jumps),
            jumps.union([.newTask, .commandPalette, .back, .files, .terminal, .review, .copyThreadReference])
        )
        XCTAssertEqual(
            enabled("/threads/env-1/thr-1/terminal"),
            [.newTask, .commandPalette, .back, .files, .terminal, .review]
        )
        XCTAssertEqual(
            enabled("/threads/env-1/thr-1", registered: [.review], local: false),
            [.newTask, .commandPalette, .back, .files, .terminal, .copyThreadReference]
        )
        let active = GoatKeyboardShortcutRegistry.activeShortcuts(for: .pad, enabled: enabled("/"))
        XCTAssertEqual(active.map(\.command), [.newTask, .commandPalette])
    }

    func testActiveThreadPathParsing() {
        let parsed = GoatActiveThreadPath.parse("/threads/env%201/thr-9/files")
        XCTAssertEqual(parsed?.environmentID, "env 1")
        XCTAssertEqual(parsed?.threadID, "thr-9")
        XCTAssertNil(GoatActiveThreadPath.parse("/threads/env"))
        XCTAssertNil(GoatActiveThreadPath.parse("/settings"))
        XCTAssertEqual(GoatActiveThreadPath.parse("/threads/a/b")?.threadID, "b")
    }

    func testDispatcherHonorsPriorityThenNewestRegistration() {
        let dispatcher = GoatKeyboardCommandDispatcher()
        var log: [String] = []
        let listSearch = dispatcher.register([.focusSearch], priority: GoatKeyboardPriority.listSearch) { _ in
            log.append("list"); return true
        }
        var conversationOnScreen = true
        let find = dispatcher.register([.focusSearch], priority: GoatKeyboardPriority.conversationFind) { _ in
            log.append("find"); return conversationOnScreen
        }
        let laterList = dispatcher.register([.focusSearch]) { _ in log.append("later-list"); return true }
        XCTAssertTrue(dispatcher.dispatch(.focusSearch))
        XCTAssertEqual(log, ["find"])
        conversationOnScreen = false
        log = []
        XCTAssertTrue(dispatcher.dispatch(.focusSearch))
        XCTAssertEqual(log, ["find", "later-list"])
        dispatcher.unregister(find)
        dispatcher.unregister(laterList)
        dispatcher.unregister(listSearch)
        XCTAssertFalse(dispatcher.dispatch(.focusSearch))
        XCTAssertEqual(dispatcher.registeredCommands, [])
        XCTAssertEqual(GoatKeyboardPriority.conversationFind, 1)
        XCTAssertEqual(GoatKeyboardPriority.listSearch, 0)
    }

    func testRouterFallbacksMatchProvider() {
        let dispatcher = GoatKeyboardCommandDispatcher()
        func route(_ command: GoatKeyboardCommand, path: String = "/threads/e/t", canGoBack: Bool = true, local: Bool = true, columns: Bool = false, firstDetail: Bool = false) -> GoatKeyboardAction {
            GoatKeyboardCommandRouter.route(
                command,
                context: GoatKeyboardRouteContext(
                    pathname: path,
                    canGoBack: canGoBack,
                    showsLocalWorkspace: local,
                    workspaceHasColumns: columns,
                    firstDetailOpen: firstDetail,
                    hasCopyTarget: true
                ),
                dispatcher: dispatcher
            )
        }
        XCTAssertEqual(route(.commandPalette), .openCommandPalette)
        XCTAssertEqual(route(.newTask), .newThreadDraft)
        XCTAssertEqual(route(.back), .goBack)
        XCTAssertEqual(route(.back, path: "/", canGoBack: false), .replaceWithHome)
        XCTAssertEqual(route(.back, columns: true, firstDetail: true), .none)
        XCTAssertEqual(route(.files), .openFiles(environmentID: "e", threadID: "t"))
        XCTAssertEqual(route(.files, path: "/threads/e/t/files"), .none)
        XCTAssertEqual(route(.terminal), .openTerminal(environmentID: "e", threadID: "t"))
        XCTAssertEqual(route(.review), .openReview(environmentID: "e", threadID: "t"))
        XCTAssertEqual(route(.review, local: false), .none)
        XCTAssertEqual(route(.copyThreadReference), .copyThreadReference)
        XCTAssertEqual(route(.files, path: "/"), .none)
        let token = dispatcher.register([.newTask]) { _ in true }
        XCTAssertEqual(route(.newTask), .handled)
        dispatcher.unregister(token)
    }

    func testThreadJumpTargetsAndHostCycling() {
        let ids = ["a", "b", "c"]
        XCTAssertEqual(GoatKeyboardShortcutRegistry.threadJumpTarget(threadIDs: ids, command: .threadJump(1)), "a")
        XCTAssertEqual(GoatKeyboardShortcutRegistry.threadJumpTarget(threadIDs: ids, command: .threadJump(3)), "c")
        XCTAssertNil(GoatKeyboardShortcutRegistry.threadJumpTarget(threadIDs: ids, command: .threadJump(4)))
        XCTAssertNil(GoatKeyboardShortcutRegistry.threadJumpTarget(threadIDs: ids, command: .newTask))
        XCTAssertNil(GoatKeyboardShortcutRegistry.nextEnvironmentID(["only"], current: "only"))
        XCTAssertEqual(GoatKeyboardShortcutRegistry.nextEnvironmentID(["a", "b"], current: "b"), "a")
        XCTAssertEqual(GoatKeyboardShortcutRegistry.nextEnvironmentID(["a", "b"], current: nil), "a")
    }
}

// MARK: - Live Activity (localAgentActivity.ts, penLiveActivityBridge.ts, localAgentActivityRuntime.ts)

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func thread(
    _ id: String,
    env: String = "env-1",
    approvals: Bool = false,
    input: Bool = false,
    run: String? = "running",
    endedAgo: TimeInterval? = nil,
    updatedAgo: TimeInterval = 0,
    title: String? = nil
) -> LocalActivityThread {
    LocalActivityThread(
        environmentID: env,
        threadID: id,
        threadTitle: title ?? "Thread \(id)",
        projectTitle: "goat2",
        hasPendingApprovals: approvals,
        hasPendingUserInput: input,
        runStatus: run,
        runEndedAt: endedAgo.map { t0.addingTimeInterval(-$0) },
        updatedAt: t0.addingTimeInterval(-updatedAgo)
    )
}

final class Wave12DLiveActivityModelTests: XCTestCase {
    func testPhaseTableMatchesRN() {
        XCTAssertEqual(LocalAgentActivity.phase(for: thread("a", approvals: true, input: true), now: t0), .waitingForApproval)
        XCTAssertEqual(LocalAgentActivity.phase(for: thread("a", input: true), now: t0), .waitingForInput)
        XCTAssertEqual(LocalAgentActivity.phase(for: thread("a", run: "waiting"), now: t0), .running)
        for status in ["preparing", "queued", "starting"] {
            XCTAssertEqual(LocalAgentActivity.phase(for: thread("a", run: status), now: t0), .starting)
        }
        XCTAssertEqual(LocalAgentActivity.phase(for: thread("a", run: "completed", endedAgo: 600), now: t0), .completed)
        XCTAssertNil(LocalAgentActivity.phase(for: thread("a", run: "completed", endedAgo: 601), now: t0))
        XCTAssertEqual(LocalAgentActivity.phase(for: thread("a", run: "failed", endedAgo: 10), now: t0), .failed)
        XCTAssertNil(LocalAgentActivity.phase(for: thread("a", run: "failed", endedAgo: nil), now: t0))
        XCTAssertNil(LocalAgentActivity.phase(for: thread("a", run: "interrupted"), now: t0))
        XCTAssertNil(LocalAgentActivity.phase(for: thread("a", run: nil), now: t0))
        XCTAssertEqual(
            AgentActivityPhase.allCases.map(LocalAgentActivity.statusLabel),
            ["Connecting", "Working", "Approval", "Input", "Done", "Failed", "Waiting"]
        )
        XCTAssertEqual(AgentActivityPhase.waitingForApproval.rawValue, "waiting_for_approval")
        XCTAssertEqual(LocalAgentActivity.recentEndInterval, 600)
        XCTAssertEqual(LocalAgentActivity.maxRows, 4)
    }

    func testBuildRanksCapsAndCountsLikeRN() throws {
        let content = try XCTUnwrap(LocalAgentActivity.build(threads: [
            thread("done", run: "completed", endedAgo: 30),
            thread("run-old", updatedAgo: 50),
            thread("start", run: "queued"),
            thread("run-new", updatedAgo: 5),
            thread("input", input: true),
            thread("fail", run: "failed", endedAgo: 5),
            thread("approve", approvals: true),
        ], now: t0))
        XCTAssertEqual(content.title, "GOAT")
        XCTAssertEqual(content.subtitle, "Agent work in progress")
        XCTAssertEqual(content.updatedAt, t0)
        XCTAssertEqual(content.activeCount, 5) // approve, input, run-new, run-old, start
        XCTAssertEqual(content.activities.map(\.threadID), ["approve", "input", "fail", "run-new"])
        XCTAssertEqual(content.activities.map(\.status), ["Approval", "Input", "Failed", "Working"])
        XCTAssertEqual(content.activities.first?.modelTitle, "")
        XCTAssertNil(LocalAgentActivity.build(threads: [thread("x", run: "completed", endedAgo: 9_999)], now: t0))
    }

    func testDeepLinkUsesEncodeURIComponentRules() {
        XCTAssertEqual(
            LocalAgentActivity.deepLink(environmentID: "env 1/ü", threadID: "thr_1-a.b!~*'()"),
            "/threads/env%201%2F%C3%BC/thr_1-a.b!~*'()"
        )
    }

    func testStaleProjectionKeepsTerminalRows() throws {
        let content = try XCTUnwrap(LocalAgentActivity.build(threads: [
            thread("run"), thread("done", run: "completed", endedAgo: 1), thread("approve", approvals: true),
        ], now: t0))
        let stale = content.staleProjection()
        XCTAssertEqual(stale.activities.map(\.phase), [.stale, .stale, .completed])
        XCTAssertEqual(stale.activities.map(\.status), ["Out of date", "Out of date", "Done"])
        XCTAssertEqual(AgentActivityContent.staleHeaderStatus, "Out of date")
    }

    func testLiveActivityContentNeverCarriesApprovalTokens() throws {
        let content = try XCTUnwrap(LocalAgentActivity.build(threads: [thread("approve", approvals: true)], now: t0))
        let json = String(decoding: try JSONEncoder().encode(content), as: UTF8.self)
        XCTAssertFalse(json.contains("actionToken"))
        XCTAssertFalse(json.contains("approvalId"))
        XCTAssertFalse(json.contains("requestId"))
    }

    func testCollectorSkipsDisconnectedArchivedSideChatsAndParentRoutedApprovals() {
        let shells = [
            LocalActivityShell(environmentID: "on", id: "a", projectID: "p", title: "A", archivedAt: nil, sideChatOf: nil, hasPendingApprovals: false, hasPendingUserInput: false, latestRun: LocalActivityRun(status: "running", completedAt: nil), updatedAt: t0),
            LocalActivityShell(environmentID: "off", id: "b", projectID: "p", title: "B", archivedAt: nil, sideChatOf: nil, hasPendingApprovals: true, hasPendingUserInput: false, latestRun: nil, updatedAt: t0),
            LocalActivityShell(environmentID: "on", id: "c", projectID: "p", title: "C", archivedAt: t0, sideChatOf: nil, hasPendingApprovals: true, hasPendingUserInput: false, latestRun: nil, updatedAt: t0),
            LocalActivityShell(environmentID: "on", id: "d", projectID: "p", title: "D", archivedAt: nil, sideChatOf: "a", hasPendingApprovals: true, hasPendingUserInput: false, latestRun: nil, updatedAt: t0),
            LocalActivityShell(environmentID: "on", id: "e", projectID: "p", title: "E", archivedAt: nil, sideChatOf: nil, hasPendingApprovals: false, hasPendingUserInput: false, latestRun: nil, updatedAt: t0),
        ]
        let feed: [LocalDecisionFeedItem] = [
            LocalDecisionFeedItem(status: "open", routedTo: "person", pending: LocalDecisionPending(threadID: "a", requestID: "r1", hasApproval: true)),
            LocalDecisionFeedItem(status: "open", routedTo: "parent", pending: LocalDecisionPending(threadID: "a", requestID: "r2", hasApproval: true)),
            LocalDecisionFeedItem(status: "resolved", routedTo: nil, pending: LocalDecisionPending(threadID: "a", requestID: "r3", hasApproval: true)),
            LocalDecisionFeedItem(status: "open", routedTo: nil, pending: LocalDecisionPending(threadID: "a", requestID: "r4", hasApproval: false)),
            LocalDecisionFeedItem(status: "open", routedTo: nil, pending: nil),
        ]
        let input = LocalAgentActivityCollector.collect(
            shells: shells,
            connectedEnvironmentIDs: ["on"],
            projectTitle: { _, _ in "Project" },
            decisionFeed: { $0 == "on" ? feed : [] },
            liveActivitiesEnabled: true,
            now: t0
        )
        XCTAssertEqual(input.threads.map(\.threadID), ["a"])
        XCTAssertEqual(input.threads.first?.projectTitle, "Project")
        XCTAssertEqual(input.approvals, [LocalApprovalRef(environmentID: "on", threadID: "a", requestID: "r1")])
        XCTAssertEqual(input.liveActivitiesEnabled, true)
    }

    func testOperatingModeAndCardPolicy() throws {
        XCTAssertEqual(LiveActivityOperatingMode.resolve(enabled: false, supported: true, lowPowerMode: false), .disabled)
        XCTAssertEqual(LiveActivityOperatingMode.resolve(enabled: true, supported: false, lowPowerMode: true), .disabled)
        XCTAssertEqual(LiveActivityOperatingMode.resolve(enabled: true, supported: true, lowPowerMode: true), .lowPower)
        XCTAssertEqual(LiveActivityOperatingMode.resolve(enabled: true, supported: true, lowPowerMode: false), .standard)

        let running = try XCTUnwrap(LocalAgentActivity.build(threads: [thread("a")], now: t0))
        let doneOnly = try XCTUnwrap(LocalAgentActivity.build(threads: [thread("a", run: "completed", endedAgo: 1)], now: t0))
        func decide(_ content: AgentActivityContent?, _ preference: Bool?, supported: Bool = true, shown: Bool) -> LiveActivityCardDecision {
            LiveActivityCardPolicy.decide(content: content, preference: preference, supported: supported, cardShown: shown)
        }
        XCTAssertEqual(decide(running, nil, shown: false), LiveActivityCardDecision(action: .none, cardShown: false))
        XCTAssertEqual(decide(running, nil, shown: true), LiveActivityCardDecision(action: .none, cardShown: true))
        XCTAssertEqual(decide(running, false, shown: true), LiveActivityCardDecision(action: .end(.immediate), cardShown: false))
        XCTAssertEqual(decide(running, true, supported: false, shown: true), LiveActivityCardDecision(action: .end(.immediate), cardShown: false))
        XCTAssertEqual(decide(running, false, shown: false), LiveActivityCardDecision(action: .none, cardShown: false))
        XCTAssertEqual(decide(nil, true, shown: true), LiveActivityCardDecision(action: .end(.default), cardShown: false))
        XCTAssertEqual(decide(running, true, shown: false), LiveActivityCardDecision(action: .publish(running), cardShown: true))
        // A completed-only snapshot never starts a card, but updates one already shown.
        XCTAssertEqual(decide(doneOnly, true, shown: false), LiveActivityCardDecision(action: .none, cardShown: false))
        XCTAssertEqual(decide(doneOnly, true, shown: true), LiveActivityCardDecision(action: .publish(doneOnly), cardShown: true))
    }

    func testTimingConstants() {
        XCTAssertEqual(LiveActivityTiming.progressCoalesce, 2)
        XCTAssertEqual(LiveActivityTiming.lowPowerCoalesce, 5)
        XCTAssertEqual(LiveActivityTiming.defaultStaleAfter, 900)
        XCTAssertEqual(WatchSyncIntervals.minimum, 5)
        XCTAssertEqual(WatchSyncIntervals.lowPower, 15)
    }
}

// MARK: - Live Activity bridge (penLiveActivityBridge.ts)

@MainActor
private final class ManualScheduler: GoatTimerScheduling {
    struct Entry { let id: Int; let delay: TimeInterval; let action: @MainActor () -> Void }
    private(set) var entries: [Entry] = []
    private var nextID = 0

    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> GoatScheduledTimer {
        nextID += 1
        entries.append(Entry(id: nextID, delay: delay, action: action))
        return GoatScheduledTimer(id: nextID)
    }

    func cancel(_ timer: GoatScheduledTimer) {
        entries.removeAll { $0.id == timer.id }
    }

    func fireAll() {
        let due = entries
        entries = []
        due.forEach { $0.action() }
    }
}

@MainActor
private final class FakeLiveActivityDriver: LiveActivityDriving {
    var isSupported = true
    var ids: [String] = []
    var log: [String] = []
    var staleDates: [Date] = []

    func currentActivityIDs() -> [String] { ids }
    func dismissEnded() {}
    func start(_ content: AgentActivityContent, staleDate: Date) -> String? {
        ids.append("act-\(ids.count + 1)")
        staleDates.append(staleDate)
        log.append("start:\(content.activities.map(\.status).joined(separator: ","))")
        return ids.last
    }
    func update(_ id: String, content: AgentActivityContent, staleDate: Date) async {
        staleDates.append(staleDate)
        log.append("update:\(id):\(content.activities.map(\.status).joined(separator: ","))")
    }
    func end(_ id: String, policy: LiveActivityDismissalPolicy) async {
        ids.removeAll { $0 == id }
        log.append("end:\(id):\(policy)")
    }
}

@MainActor
final class Wave12DLiveActivityBridgeTests: XCTestCase {
    private var clock = t0

    private func content(_ threads: [LocalActivityThread]) -> AgentActivityContent {
        LocalAgentActivity.build(threads: threads, now: clock)!
    }

    func testFirstPublishStartsThenRoutineProgressCoalescesAndUrgentFlushesAtOnce() async {
        let driver = FakeLiveActivityDriver()
        let scheduler = ManualScheduler()
        let bridge = GoatLiveActivityBridge(driver: driver, scheduler: scheduler, now: { [unowned self] in self.clock }, isLowPowerMode: { false })
        await bridge.publish(content([thread("a", run: "queued")]))
        XCTAssertEqual(driver.log, ["start:Connecting"])
        XCTAssertEqual(driver.staleDates, [t0.addingTimeInterval(900)])

        clock = t0.addingTimeInterval(0.5)
        await bridge.publish(content([thread("a")]))
        XCTAssertEqual(driver.log.count, 1, "routine progress inside 2 s is queued")
        XCTAssertEqual(scheduler.entries.map(\.delay), [1.5])

        // Identical snapshot (only updatedAt moved) is deduplicated.
        clock = t0.addingTimeInterval(3)
        scheduler.fireAll()
        await bridge.flush()
        XCTAssertEqual(driver.log, ["start:Connecting", "update:act-1:Working"])
        await bridge.publish(content([thread("a")]))
        XCTAssertEqual(driver.log.count, 2)

        // Urgent approval inside the window flushes at once.
        clock = t0.addingTimeInterval(3.2)
        await bridge.publish(content([thread("a", approvals: true)]))
        XCTAssertEqual(driver.log.last, "update:act-1:Approval")
        XCTAssertEqual(driver.staleDates.last, t0.addingTimeInterval(3.2 + 900))
    }

    func testLowPowerWidensTheWindowAndClearEndsEveryCardImmediately() async {
        let driver = FakeLiveActivityDriver()
        let scheduler = ManualScheduler()
        let bridge = GoatLiveActivityBridge(driver: driver, scheduler: scheduler, now: { [unowned self] in self.clock }, isLowPowerMode: { true })
        await bridge.publish(content([thread("a", run: "queued")]))
        clock = t0.addingTimeInterval(1)
        await bridge.publish(content([thread("a")]))
        XCTAssertEqual(scheduler.entries.map(\.delay), [4])
        driver.ids.append("leftover")
        await bridge.clear()
        XCTAssertTrue(scheduler.entries.isEmpty)
        XCTAssertEqual(Array(driver.log.suffix(2)), ["end:act-1:immediate", "end:leftover:immediate"])
        await bridge.clear(.default)
    }

    func testDuplicateCardsAreEndedImmediatelyOnCommit() async {
        let driver = FakeLiveActivityDriver()
        driver.ids = ["old-1", "old-2"]
        let bridge = GoatLiveActivityBridge(driver: driver, scheduler: ManualScheduler(), now: { [unowned self] in self.clock }, isLowPowerMode: { false })
        await bridge.publish(content([thread("a")]))
        XCTAssertEqual(driver.log, ["end:old-2:immediate", "update:old-1:Working"])
    }

    func testUrgentFlushRule() {
        XCTAssertTrue(GoatLiveActivityBridge.requiresImmediateFlush(content([thread("a", input: true)])))
        XCTAssertTrue(GoatLiveActivityBridge.requiresImmediateFlush(content([thread("a", run: "completed", endedAgo: 1)])))
        XCTAssertFalse(GoatLiveActivityBridge.requiresImmediateFlush(content([thread("a")])))
    }
}

// MARK: - Watch payload, sync and approvals (features/watch/*)

private func item(_ id: String, _ phase: AgentActivityPhase, title: String = "Title", token: String? = nil) -> WatchActivityItem {
    WatchActivityItem(
        environmentID: "env-1",
        threadID: id,
        title: title,
        project: "goat2",
        phase: phase,
        status: LocalAgentActivity.statusLabel(phase),
        approvalID: token == nil ? nil : "req-\(id)",
        actionToken: token
    )
}

final class Wave12DWatchPayloadTests: XCTestCase {
    func testEncoderOrdersUrgentFirstWithStableTiesAndCapsAtEight() throws {
        let items = [
            item("run", .running), item("start", .starting), item("done", .completed), item("stale", .stale),
            item("fail", .failed), item("input", .waitingForInput), item("approve", .waitingForApproval, token: "tok"),
            item("x1", .running), item("x2", .running),
        ]
        let encoded = WatchApplicationContext.encode(WatchSnapshotInput(updatedAtMs: 1, activeCount: 7, pendingApprovalCount: 1, items: items))
        XCTAssertEqual(encoded.context.items.map(\.threadID), ["approve", "input", "fail", "run", "start", "x1", "x2", "done"])
        XCTAssertTrue(encoded.truncated)
        XCTAssertEqual(encoded.context.v, 1)
        XCTAssertEqual(encoded.byteLength, encoded.json.utf8.count)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(encoded.json.utf8)) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["v", "updatedAtMs", "activeCount", "pendingApprovalCount", "truncated", "items"])
        let first = try XCTUnwrap((object["items"] as? [[String: Any]])?.first)
        XCTAssertEqual(first["phase"] as? String, "waiting_for_approval")
        XCTAssertEqual(first["approvalId"] as? String, "req-approve")
        XCTAssertEqual(first["actionToken"] as? String, "tok")
        XCTAssertEqual(first["environmentId"] as? String, "env-1")
        XCTAssertFalse(encoded.json.contains("\\/"), "slashes are not escaped, like JSON.stringify")
    }

    func testEncoderFitsFourKilobytesWithMultiByteTitles() {
        let long = String(repeating: "한글🙂", count: 200)
        let items = (0..<8).map { item("t\($0)", .running, title: long) }
        let encoded = WatchApplicationContext.encode(WatchSnapshotInput(updatedAtMs: 1_800_000_000_000, activeCount: 8, pendingApprovalCount: 0, items: items))
        XCTAssertLessThanOrEqual(encoded.byteLength, WatchApplicationContext.maxBytes)
        XCTAssertTrue(encoded.truncated)
        XCTAssertEqual(encoded.context.items.count, 8)
        for row in encoded.context.items {
            XCTAssertTrue(row.title.hasSuffix("..."))
            XCTAssertLessThanOrEqual(row.title.utf8.count, 96)
            XCTAssertFalse(row.title.unicodeScalars.contains { $0.properties.generalCategory == .surrogate })
        }
        let small = WatchApplicationContext.encode(WatchSnapshotInput(updatedAtMs: 1, activeCount: 1, pendingApprovalCount: 0, items: [item("a", .running)]))
        XCTAssertFalse(small.truncated)
    }

    func testClampUTF8() {
        XCTAssertEqual(WatchApplicationContext.clampUTF8("hello", maxBytes: 5).text, "hello")
        XCTAssertEqual(WatchApplicationContext.clampUTF8("hello!", maxBytes: 5).text, "he...")
        XCTAssertEqual(WatchApplicationContext.clampUTF8("hello!", maxBytes: 3).text, "")
        XCTAssertEqual(WatchApplicationContext.clampUTF8("🙂🙂", maxBytes: 6).text, "...")
        XCTAssertEqual(WatchApplicationContext.clampUTF8("🙂🙂", maxBytes: 7).text, "🙂...")
        XCTAssertEqual(WatchApplicationContext.clampUTF8("🙂🙂🙂", maxBytes: 8).text, "🙂...")
        XCTAssertTrue(WatchApplicationContext.clampUTF8("hello!", maxBytes: 5).clipped)
    }

    func testWatchSnapshotAttachesIssuedTokensOnlyToApprovalRows() throws {
        let content = try XCTUnwrap(LocalAgentActivity.build(threads: [thread("approve", approvals: true), thread("run")], now: t0))
        var issuer = WatchApprovalTokenIssuer()
        var counter = 0
        let actions = issuer.reissue([LocalApprovalRef(environmentID: "env-1", threadID: "approve", requestID: "req-1")]) {
            counter += 1; return "token-\(counter)"
        }
        let snapshot = LocalAgentActivity.watchSnapshot(activity: content, approvals: actions, now: t0)
        XCTAssertEqual(snapshot.items.map(\.actionToken), ["token-1", nil])
        XCTAssertEqual(snapshot.items.map(\.approvalID), ["req-1", nil])
        XCTAssertEqual(snapshot.pendingApprovalCount, 1)
        XCTAssertEqual(snapshot.activeCount, 2)
        XCTAssertEqual(snapshot.updatedAtMs, Int64(t0.timeIntervalSince1970 * 1000))
        let empty = LocalAgentActivity.watchSnapshot(activity: nil, approvals: [], now: t0)
        XCTAssertEqual(empty.items, [])
        XCTAssertEqual(empty.activeCount, 0)
    }

    func testTokenIssuerReusesCapsAndValidatesReplies() {
        var issuer = WatchApprovalTokenIssuer()
        var counter = 0
        let next = { () -> String in counter += 1; return "tok-\(counter)" }
        let ref = LocalApprovalRef(environmentID: "e", threadID: "t", requestID: "r")
        let first = issuer.reissue([ref, ref], newToken: next)
        XCTAssertEqual(first.map(\.actionToken), ["tok-1"])
        XCTAssertEqual(issuer.reissue([ref], newToken: next).map(\.actionToken), ["tok-1"])
        let moved = LocalApprovalRef(environmentID: "e", threadID: "t2", requestID: "r")
        XCTAssertEqual(issuer.reissue([moved], newToken: next).map(\.actionToken), ["tok-2"])
        let many = (0..<40).map { LocalApprovalRef(environmentID: "e", threadID: "t", requestID: "r\($0)") }
        XCTAssertEqual(issuer.reissue(many, newToken: next).count, WatchApprovalTokenIssuer.maxApprovals)
        XCTAssertEqual(WatchApprovalTokenIssuer.maxApprovals, 32)

        let token = issuer.reissue([ref], newToken: next)[0].actionToken
        let good = WatchApprovalReply(approvalID: "r", actionToken: token, decision: .approve, environmentID: "e", threadID: "t", nonce: "n", issuedAtMs: 1)
        XCTAssertEqual(issuer.action(matching: good)?.requestID, "r")
        let wrongThread = WatchApprovalReply(approvalID: "r", actionToken: token, decision: .approve, environmentID: "e", threadID: "x", nonce: "n", issuedAtMs: 1)
        XCTAssertNil(issuer.action(matching: wrongThread))
        let unknown = WatchApprovalReply(approvalID: "r", actionToken: "forged", decision: .deny, environmentID: "e", threadID: "t", nonce: "n", issuedAtMs: 1)
        XCTAssertNil(issuer.action(matching: unknown))
        XCTAssertEqual(WatchApprovalDecision.approve.hostDecision, "accept")
        XCTAssertEqual(WatchApprovalDecision.deny.hostDecision, "decline")
    }

    func testReplyDecoding() {
        let valid: [String: Any] = [
            "v": "1", "approvalId": " a ", "actionToken": "t", "decision": "deny",
            "environmentId": "e", "threadId": "th", "nonce": "n", "issuedAtMs": 5,
        ]
        let decoded = WatchApprovalReply.decode(valid)
        XCTAssertEqual(decoded?.approvalID, "a")
        XCTAssertEqual(decoded?.decision, .deny)
        var bad = valid; bad["decision"] = "maybe"
        XCTAssertNil(WatchApprovalReply.decode(bad))
        bad = valid; bad["nonce"] = "   "
        XCTAssertNil(WatchApprovalReply.decode(bad))
        bad = valid; bad["actionToken"] = String(repeating: "x", count: 257)
        XCTAssertNil(WatchApprovalReply.decode(bad))
        bad = valid; bad["issuedAtMs"] = 0
        XCTAssertNil(WatchApprovalReply.decode(bad))
        bad = valid; bad["v"] = 2
        XCTAssertNil(WatchApprovalReply.decode(bad))
        XCTAssertNil(WatchApprovalReply.decode(["not", "a", "record"]))
        XCTAssertNil(WatchApprovalReply.decode(nil))
    }
}

private actor DecisionRecorder {
    var calls: [String] = []
    var failNext = false
    var closeNext = false
    var gate: CheckedContinuation<Void, Never>?
    var holdNext = false
    var heldWaiter: CheckedContinuation<Void, Never>?

    func record(_ reply: WatchApprovalReply) async throws {
        calls.append(reply.actionToken)
        if holdNext {
            holdNext = false
            heldWaiter?.resume()
            heldWaiter = nil
            await withCheckedContinuation { gate = $0 }
        }
        if failNext { failNext = false; throw URLError(.timedOut) }
        if closeNext { closeNext = false; throw WatchApprovalClosedError() }
    }
    func setFailNext() { failNext = true }
    func setCloseNext() { closeNext = true }
    func setHoldNext() { holdNext = true }
    func waitUntilHeld() async {
        if gate != nil { return }
        await withCheckedContinuation { heldWaiter = $0 }
    }
    func release() { gate?.resume(); gate = nil }
}

final class Wave12DWatchApprovalTests: XCTestCase {
    private func payload(_ token: String, issuedAtMs: Int64 = 1_000_000) -> WatchIncomingReply {
        WatchIncomingReply(payload: [
            "v": 1, "approvalId": "req", "actionToken": token, "decision": "approve",
            "environmentId": "e", "threadId": "t", "nonce": "n-\(token)", "issuedAtMs": issuedAtMs,
        ])
    }

    func testAppliedOnceThenDuplicateFailedRetriesClosedIsFinal() async {
        let recorder = DecisionRecorder()
        let handler = WatchApprovalReplyHandler(now: { 1_000_000 }) { try await recorder.record($0) }
        let first = await handler.handleReply(payload("a"))
        XCTAssertEqual(first, .applied(approvalID: "req", decision: .approve))
        let again = await handler.handleReply(payload("a"))
        XCTAssertEqual(again, .duplicate(approvalID: "req"))
        let applied = await handler.hasApplied("a")
        XCTAssertTrue(applied)

        await recorder.setFailNext()
        let failed = await handler.handleReply(payload("b"))
        guard case .failed(let approvalID, _) = failed else { return XCTFail("expected failed, got \(failed)") }
        XCTAssertEqual(approvalID, "req")
        let retried = await handler.handleReply(payload("b"))
        XCTAssertEqual(retried, .applied(approvalID: "req", decision: .approve))

        await recorder.setCloseNext()
        let closed = await handler.handleReply(payload("c"))
        XCTAssertEqual(closed, .closed(approvalID: "req"))
        let redelivered = await handler.handleReply(payload("c"))
        XCTAssertEqual(redelivered, .duplicate(approvalID: "req"))
        let calls = await recorder.calls
        XCTAssertEqual(calls, ["a", "b", "b", "c"])

        XCTAssertTrue(WatchApprovalReplyOutcome.applied(approvalID: "r", decision: .deny).acknowledgesAccepted)
        XCTAssertTrue(WatchApprovalReplyOutcome.duplicate(approvalID: "r").acknowledgesAccepted)
        XCTAssertTrue(WatchApprovalReplyOutcome.closed(approvalID: "r").acknowledgesAccepted)
        XCTAssertFalse(WatchApprovalReplyOutcome.rejectedExpired(approvalID: "r").acknowledgesAccepted)
        XCTAssertFalse(WatchApprovalReplyOutcome.failed(approvalID: "r", message: "x").acknowledgesAccepted)
        XCTAssertEqual(WatchApprovalReplyOutcome.closed(approvalID: "r").status, "closed")
        XCTAssertEqual(WatchApprovalReplyOutcome.rejectedInvalid(reason: "x").status, "rejected_invalid")
    }

    func testExpiryAndInvalidPayloads() async {
        let handler = WatchApprovalReplyHandler(now: { 1_000_000 }) { _ in }
        let old = await handler.handleReply(payload("old", issuedAtMs: 1_000_000 - 600_001))
        XCTAssertEqual(old, .rejectedExpired(approvalID: "req"))
        let future = await handler.handleReply(payload("future", issuedAtMs: 1_000_000 + 60_001))
        XCTAssertEqual(future, .rejectedExpired(approvalID: "req"))
        let edge = await handler.handleReply(payload("edge", issuedAtMs: 1_000_000 - 600_000))
        XCTAssertEqual(edge, .applied(approvalID: "req", decision: .approve))
        let invalid = await handler.handleReply(WatchIncomingReply(payload: ["v": 1]))
        XCTAssertEqual(invalid, .rejectedInvalid(reason: "malformed_watch_approval_reply"))
    }

    func testConcurrentDeliveriesExecuteOnce() async {
        let recorder = DecisionRecorder()
        await recorder.setHoldNext()
        let handler = WatchApprovalReplyHandler(now: { 1_000_000 }) { try await recorder.record($0) }
        async let first = handler.handleReply(payload("same"))
        await recorder.waitUntilHeld()
        async let second = handler.handleReply(payload("same"))
        await Task.yield()
        await recorder.release()
        let outcomes = await [first, second]
        XCTAssertEqual(outcomes.filter { $0 == .applied(approvalID: "req", decision: .approve) }.count, 1)
        XCTAssertEqual(outcomes.filter { $0 == .duplicate(approvalID: "req") }.count, 1)
        let calls = await recorder.calls
        XCTAssertEqual(calls, ["same"])
    }

    func testTrackedTokensEvictOldestInsertWithoutRefresh() async {
        let handler = WatchApprovalReplyHandler(now: { 1_000_000 }, maxTrackedTokens: 2) { _ in }
        for index in 0..<17 { _ = await handler.handleReply(payload("t\(index)")) }
        let firstEvicted = await handler.hasApplied("t0")
        let lastKept = await handler.hasApplied("t16")
        let secondKept = await handler.hasApplied("t1")
        XCTAssertFalse(firstEvicted, "floor is 16 tracked tokens")
        XCTAssertTrue(lastKept)
        XCTAssertTrue(secondKept)
    }
}

@MainActor
private final class FakeWatchDriver: WatchSessionDriving {
    var isSupported = true
    var state = WatchSessionState(supported: true, paired: true, watchAppInstalled: true)
    var pushed: [String] = []
    var acks: [String] = []
    var listener: (@MainActor (WatchIncomingReply) -> Void)?

    func sessionState() async -> WatchSessionState { state }
    func updateApplicationContext(_ json: String) async -> Bool { pushed.append(json); return true }
    func setApprovalReplyListener(_ listener: (@MainActor (WatchIncomingReply) -> Void)?) { self.listener = listener }
    func acknowledgeApprovalReply(replyID: String, accepted: Bool, status: String) async {
        acks.append("\(replyID):\(accepted):\(status)")
    }
}

@MainActor
final class Wave12DWatchSyncTests: XCTestCase {
    private var clock = t0

    func testRoutineThrottleQueuesTrailingUrgentPushesNowDuplicatesSkip() async {
        let driver = FakeWatchDriver()
        let scheduler = ManualScheduler()
        let bridge = GoatWatchCompanionBridge(driver: driver, scheduler: scheduler, now: { [unowned self] in self.clock }, isLowPowerMode: { false })
        let running = WatchSnapshotInput(updatedAtMs: 1, activeCount: 1, pendingApprovalCount: 0, items: [item("a", .running)])
        let completed = WatchSnapshotInput(updatedAtMs: 2, activeCount: 0, pendingApprovalCount: 0, items: [item("a", .completed)])
        let approval = WatchSnapshotInput(updatedAtMs: 3, activeCount: 1, pendingApprovalCount: 1, items: [item("a", .waitingForApproval, token: "t")])

        let sent = await bridge.syncSnapshot(running)
        XCTAssertTrue(sent)
        clock = t0.addingTimeInterval(1)
        let queued = await bridge.syncSnapshot(completed)
        XCTAssertFalse(queued, "completed is not urgent for the Watch")
        XCTAssertEqual(scheduler.entries.map(\.delay), [4])
        let urgent = await bridge.syncSnapshot(approval)
        XCTAssertTrue(urgent)
        XCTAssertTrue(scheduler.entries.isEmpty)
        XCTAssertEqual(driver.pushed.count, 2)
        clock = t0.addingTimeInterval(20)
        let duplicate = await bridge.syncSnapshot(approval)
        XCTAssertFalse(duplicate)
        XCTAssertEqual(driver.pushed.count, 2)
    }

    func testLowPowerWindowTrailingPushAndUnpairedSession() async {
        let driver = FakeWatchDriver()
        let scheduler = ManualScheduler()
        let bridge = GoatWatchCompanionBridge(driver: driver, scheduler: scheduler, now: { [unowned self] in self.clock }, isLowPowerMode: { true })
        _ = await bridge.syncSnapshot(WatchSnapshotInput(updatedAtMs: 1, activeCount: 1, pendingApprovalCount: 0, items: [item("a", .running)]))
        clock = t0.addingTimeInterval(2)
        _ = await bridge.syncSnapshot(WatchSnapshotInput(updatedAtMs: 2, activeCount: 1, pendingApprovalCount: 0, items: [item("a", .starting)]))
        XCTAssertEqual(scheduler.entries.map(\.delay), [13])
        scheduler.fireAll()
        await bridge.waitForPendingPushes()
        XCTAssertEqual(driver.pushed.count, 2)

        driver.state = WatchSessionState(supported: true, paired: false, watchAppInstalled: true)
        clock = t0.addingTimeInterval(100)
        let sent = await bridge.syncSnapshot(WatchSnapshotInput(updatedAtMs: 3, activeCount: 0, pendingApprovalCount: 1, items: []))
        XCTAssertFalse(sent)
    }

    func testListenerAcknowledgesOutcomes() async {
        let driver = FakeWatchDriver()
        let bridge = GoatWatchCompanionBridge(driver: driver, scheduler: ManualScheduler(), now: { [unowned self] in self.clock }, isLowPowerMode: { false })
        let handler = WatchApprovalReplyHandler(now: { Int64(t0.timeIntervalSince1970 * 1000) }) { _ in }
        var outcomes: [WatchApprovalReplyOutcome] = []
        bridge.startListening(handler: handler) { outcomes.append($0) }
        var reply: [String: Any] = [
            "v": 1, "approvalId": "req", "actionToken": "tok", "decision": "approve", "environmentId": "e",
            "threadId": "t", "nonce": "n", "issuedAtMs": Int64(t0.timeIntervalSince1970 * 1000), "replyId": "r1",
        ]
        driver.listener?(WatchIncomingReply(payload: reply))
        await bridge.waitForPendingReplies()
        reply["replyId"] = "r2"
        reply["issuedAtMs"] = 1
        driver.listener?(WatchIncomingReply(payload: reply))
        await bridge.waitForPendingReplies()
        XCTAssertEqual(driver.acks, ["r1:true:applied", "r2:false:rejected_expired"])
        XCTAssertEqual(outcomes.count, 2)
        bridge.dispose()
        XCTAssertNil(driver.listener)
    }
}

// MARK: - Local agent activity coordinator (localAgentActivityRuntime.ts)

@MainActor
private final class StringLog {
    var items: [String] = []
}

@MainActor
private final class FakeCardSink: LiveActivityPublishing {
    var log: [String] = []
    func publish(_ content: AgentActivityContent) async { log.append("publish:\(content.activeCount)") }
    func clear(_ policy: LiveActivityDismissalPolicy) async { log.append("clear:\(policy)") }
    func flush() async { log.append("flush") }
}

@MainActor
final class Wave12DCoordinatorTests: XCTestCase {
    func testCardLifecycleAndWatchTokenGate() async throws {
        let sink = FakeCardSink()
        let responded = StringLog()
        var tokens = 0
        let coordinator = LocalAgentActivityCoordinator(
            liveActivity: sink,
            liveActivitySupported: { true },
            hasLiveActivity: { false },
            now: { t0 },
            newToken: { tokens += 1; return "tok-\(tokens)" },
            respondToApproval: { ref, decision in responded.items.append("\(ref.requestID):\(decision)") }
        )
        let working = LocalAgentActivityInput(threads: [thread("a")], approvals: [], liveActivitiesEnabled: nil)
        await coordinator.publish(working)
        XCTAssertEqual(sink.log, [])
        await coordinator.publish(LocalAgentActivityInput(threads: [thread("a", approvals: true)], approvals: [LocalApprovalRef(environmentID: "env-1", threadID: "a", requestID: "r1")], liveActivitiesEnabled: true))
        XCTAssertEqual(sink.log, ["publish:1"])
        XCTAssertEqual(coordinator.lastWatchSnapshot?.items.first?.actionToken, "tok-1")
        await coordinator.publish(LocalAgentActivityInput(threads: [], approvals: [], liveActivitiesEnabled: true))
        XCTAssertEqual(sink.log, ["publish:1", "clear:default"])
        await coordinator.appDidEnterBackground()
        XCTAssertEqual(sink.log.last, "flush")

        await coordinator.publish(LocalAgentActivityInput(threads: [thread("a", approvals: true)], approvals: [LocalApprovalRef(environmentID: "env-1", threadID: "a", requestID: "r9")], liveActivitiesEnabled: false))
        XCTAssertEqual(sink.log.last, "flush", "disabled preference never starts a card")
        let token = try XCTUnwrap(coordinator.lastWatchSnapshot?.items.first?.actionToken)
        try await coordinator.handleWatchDecision(
            WatchApprovalReply(approvalID: "r9", actionToken: token, decision: .deny, environmentID: "env-1", threadID: "a", nonce: "n", issuedAtMs: 1)
        )
        XCTAssertEqual(responded.items, ["r9:decline"])
        do {
            try await coordinator.handleWatchDecision(
                WatchApprovalReply(approvalID: "r9", actionToken: "forged", decision: .approve, environmentID: "env-1", threadID: "a", nonce: "n", issuedAtMs: 1)
            )
            XCTFail("a forged token must be refused")
        } catch {}
        coordinator.stop()
        do {
            try await coordinator.handleWatchDecision(
                WatchApprovalReply(approvalID: "r9", actionToken: token, decision: .approve, environmentID: "env-1", threadID: "a", nonce: "n", issuedAtMs: 1)
            )
            XCTFail("a stopped coordinator answers nothing")
        } catch {}
        XCTAssertEqual(responded.items, ["r9:decline"])
    }
}

// MARK: - iPad chrome view: design gate and opt-in ImageRenderer proof

@MainActor
final class Wave12DAdaptiveViewTests: XCTestCase {
    private struct SidebarRows: View {
        @Environment(\.goatPalette) private var palette
        let tab: WorkspaceTab
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(["Ship Wave 12D iPad chrome", "Live Activity parity", "Watch approval relay", "Release notes 2.4"], id: \.self) { title in
                    Text(title)
                        .font(GoatTokens.Typography.rowTitle)
                        .foregroundStyle(palette.foreground.color)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 16)
                }
            }
        }
    }

    private struct DetailPane: View {
        @Environment(\.goatPalette) private var palette
        let threadID: String
        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                Text("Agent: split-view parity verified on iPad mini, 11 and 13 inch.")
                    .font(GoatTokens.Typography.body)
                    .foregroundStyle(palette.foreground.color)
                Spacer()
            }
            .padding(20)
        }
    }

    private struct InspectorPane: View {
        @Environment(\.goatPalette) private var palette
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("Files").font(GoatTokens.Typography.sectionTitle).foregroundStyle(palette.foreground.color)
                Text("apps/mobile-ios/Sources").font(GoatTokens.Typography.mono).foregroundStyle(palette.foregroundMuted.color)
                Spacer()
            }
            .padding(16)
        }
    }

    private func makeView(_ state: AdaptiveWorkspaceState, _ viewport: AdaptiveViewport) -> some View {
        IPadAdaptiveWorkspaceView(
            state: state,
            viewport: viewport,
            accountInitials: "J",
            detailTitle: "Ship Wave 12D iPad chrome",
            needsYouCount: 3,
            onAccountTap: {},
            onNewThread: {},
            sidebarList: { tab in SidebarRows(tab: tab) },
            detail: { id in DetailPane(threadID: id) },
            inspector: { InspectorPane() }
        )
    }

    func testViewBuildsForEveryFormFactor() {
        let state = AdaptiveWorkspaceState()
        state.selectThread("thr-1")
        state.showInspector()
        for viewport in [AdaptiveViewport.iPadMiniPortrait, .iPadMiniLandscape, .iPadPro11Portrait, .iPadPro11Landscape, .iPadPro13Portrait, .iPadPro13Landscape, .iPhone] {
            let renderer = ImageRenderer(content: makeView(state, viewport).frame(width: viewport.width, height: viewport.height))
            renderer.proposedSize = ProposedViewSize(width: viewport.width, height: viewport.height)
            XCTAssertNotNil(renderer.cgImage, "\(viewport)")
        }
        XCTAssertEqual(state.draft(for: "thr-1"), "")
    }

    func testWriteIPadChromeSnapshots() throws {
        guard let path = ProcessInfo.processInfo.environment["GOAT_SNAPSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set GOAT_SNAPSHOT_DIR to write the iPad chrome evidence PNGs")
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var written = 0
        for (themeName, palette, scheme) in [("light", GoatColorPalette.light, ColorScheme.light), ("dark", GoatColorPalette.dark, ColorScheme.dark)] {
            let shots: [(String, AdaptiveViewport, Bool)] = [
                ("ipad13-landscape-3col", .iPadPro13Landscape, true),
                ("ipad-mini-portrait", .iPadMiniPortrait, false),
            ]
            for (name, viewport, inspector) in shots {
                let state = AdaptiveWorkspaceState()
                state.selectThread("thr-1")
                if inspector { state.showInspector() }
                let view = makeView(state, viewport)
                    .environment(\.goatPalette, palette)
                    .environment(\.colorScheme, scheme)
                    .frame(width: viewport.width, height: viewport.height)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                renderer.proposedSize = ProposedViewSize(width: viewport.width, height: viewport.height)
                let image = try XCTUnwrap(renderer.cgImage, "render failed for \(name)")
                let url = directory.appendingPathComponent("wave12d-\(name)-\(themeName)@2x.png")
                let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
                CGImageDestinationAddImage(destination, image, nil)
                XCTAssertTrue(CGImageDestinationFinalize(destination))
                XCTAssertEqual(image.width, Int(viewport.width * 2))
                written += 1
            }
        }
        XCTAssertEqual(written, 4)
    }
}

