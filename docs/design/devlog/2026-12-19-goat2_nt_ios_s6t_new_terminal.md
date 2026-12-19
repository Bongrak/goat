# Devlog — Lane S6t: Native iOS `NewTerminalSheet` (`P7T2b-05`)

- **Date:** 2026-12-19
- **Branch:** `goat2_nt_ios_s6t_new_terminal`
- **Base / PR Target:** `origin/goat2_native_ios_trunk` (`c7e0d268dd7c`)
- **RN Truth:** `origin/goat2` (`apps/mobile/src/features/terminal/NewTerminalSheet.tsx`, `NewTerminalSheet.test.tsx`, `terminalLauncherMemory.ts`, `openThreadTerminal.ts`, `terminalLaunchContext.ts`, `terminalMenu.ts`, `components/ui/MachinePicker.tsx`, `state/execution-machine/mobileExecutionMachine.ts`, `state/lastExecutionMachine.ts`, `packages/goat2-client/src/mobileTerminalSheet.ts`, `packages/goat2-client/src/defaultExecutionMachine.ts`, `packages/goat2-client/src/shared/terminalLabels.ts`)
- **Closed Parity Row:** `P7T2b-05` (`[MISSING-VISIBLE]`, P1)

## Plan Table (P -> A -> B -> C -> D)

| Phase | Step | Owner / Model | Status | Notes |
|---|---|---|---|---|
| P | Read RN `NewTerminalSheet`, `@goat2/client` helpers, native `Terminal`/`Workspace`/`Protocols` | Lead (`antigravity / gemini-4-neon`, high) | Done | Verified `WorkspaceViewModel.newTerminalAction` hook, `.threadTerminal` route params, `GoatUnattachedStateView` pattern, RN golden index (`NewTerminal`: 0 captures; RN source is truth) |
| A | Contract & ownership audit | Lead (`antigravity / gemini-4-neon`, high) | Done | Zero edits to `Features/Workspace` or `Features/Threads`; 3 new `GoatCoreClientProtocol` methods with throwing defaults + Preview + Cutover; minimal staged-launch hook in `TerminalViewModel.swift` |
| B1 | Contracts, protocol defaults, Cutover forwarding, Preview demo data | Lead (`antigravity / gemini-4-neon`, high) | Done | `TerminalLauncherModels.swift`, `GoatCoreClientProtocol.swift`, `CutoverGatedGoatCoreClient.swift`, `PreviewGoatCoreClient+TerminalAndPrs.swift` |
| B2 | Pure logic, memory, staging + unit tests (parallel worker) | Worker A (`antigravity / gemini-4-neon`, high) | Done | `TerminalLauncherLogic.swift` (559L), `TerminalLauncherMemory.swift` (115L), `TerminalLauncherLogicTests.swift` (471L) |
| B3 | ViewModel, SwiftUI sheet & components + `TerminalViewModel` hook (parallel worker) | Worker B (`antigravity / gemini-4-neon`, high) | Done | `NewTerminalSheetViewModel.swift` (590L), `NewTerminalSheetView.swift` (229L), `NewTerminalSheetComponents.swift` (507L), `TerminalViewModel.swift` (485L) |
| B4 | ViewModel parity tests, handoff regression tests & headless snapshot tests | Lead (`antigravity / gemini-4-neon`, high) | Done | `NewTerminalSheetViewModelTests.swift` (553L), `TerminalLaunchHandoffTests.swift` (298L), `NewTerminalSheetSnapshotTests.swift` (159L) |
| C-Review | Independent code review (fresh reviewer, 2 rounds) | Reviewer (`antigravity / gemini-4-neon`, xhigh) | Done | R1 (`1dd10a73df`): 0 P0, 2 P1, 3 P2, 4 P3; all fixed in `0da3a78521`; R2 verdict: **APPROVE** (0 P0/P1/P2/P3) |
| C-Visual | Headless Light & Dark UIKit renders on `GOAT Dev iPhone` + visual audit | Lead (`antigravity / gemini-4-neon`, high) | Done | Caught & fixed white Light-mode `.navigationTitle` via explicit `ToolbarItem(placement: .principal)` and capsule layout rounding; re-rendered and verified all 12 PNGs |
| C-Gates | Final `swift build`, `swift test`, iOS Simulator `xcodebuild`, `check-discipline.ts` | Lead (`antigravity / gemini-4-neon`, high) | Done | Verified on final head SHA (see below) |
| D | Push branch, open PR via `pull_request.create`, upload screenshots via `pr-evidence-upload.sh` | Lead (`antigravity / gemini-4-neon`, high) | Done | Reported READY |

## Architecture, Hooks & Missing Host Calls

1. **No route (`NewTerminalSheet` is a local sheet):** RN renders `<NewTerminalSheet onClose={...} />` as a `ModalSheet` with no route (`WorkspaceRootScreen.tsx:561`). Native iOS implements `NewTerminalSheetView` inside `NavigationStack` with `.presentationDetents([.medium, .large], selection: $detent)` (initial `.large`) and `.presentationDragIndicator(.visible)`.
2. **Shell wiring hook (owned by shell lane; `Features/Workspace` and `Features/Threads` untouched):**
   - `WorkspaceViewModel.newTerminalAction` already drives both the Threads dock `New terminal` pill (`WorkspaceAccountMenu.swift:186,199-211`) and the Terminals roster (`ThreadsDestinations.swift:70`).
   - One-line hook for shell lane in `WorkspaceShellView.swift`: add `@State private var isNewTerminalPresented = false`, assign `viewModel.newTerminalAction = { isNewTerminalPresented = true }` (e.g. in `.onAppear`), and present `.sheet(isPresented: $isNewTerminalPresented) { NewTerminalSheetView(workspace: viewModel).environment(\.goatPalette, palette) }`.
3. **Hook added outside `Features/TerminalLauncher`:**
   - `apps/mobile-ios/Sources/Features/Terminal/TerminalViewModel.swift`: caches consumed `PendingTerminalLaunchStore.shared.take(...)` per `terminalID` across `loadRoute()` retries, calls `client.openTerminal(environmentID:threadID:terminalID:cwd:initialInput:)`, and commits `onOpened` once the launched `terminalID` reaches `.running` (clearing pending state on `load()`, session switch, or close).
4. **Host calls added to `GoatCoreClientProtocol`** (all default to throwing `GoatCoreError.coreBindingNotAttached`, forwarded in `CutoverGatedGoatCoreClient`, demo-backed in `PreviewGoatCoreClient`):
   - `loadTerminalLauncherSnapshot() async throws -> TerminalLauncherSnapshot` — RN: `NewTerminalSheet.tsx:83-88,133,153-154` (`useFleetMachines`, `useThreadShells`, `useProjects`, `readEnvironmentScope(AuthTerminalOperateScope)`, `useExecutionMachine` [`GOAT2_NOTIFICATIONS_METHODS.get`], `useEnvironmentServerConfig`, `useTerminalSummariesAcross`)
   - `createTerminalBackingThread(_ request: CreateTerminalBackingThreadRequest) async throws -> String` — RN: `NewTerminalSheet.tsx:218-235` (`threadEnvironment.create`)
   - `openTerminal(environmentID:threadID:terminalID:cwd:initialInput:) async throws -> TerminalSnapshot` — RN: `openThreadTerminal.ts:31-40` + `ThreadTerminalRouteScreen.tsx:238-362` (`stagePendingTerminalLaunch` / `useAttachedTerminalSession` with `cwd` and `initialInput`)
5. **Without a host:** `NewTerminalSheetViewModel` catches `GoatCoreError.coreBindingNotAttached` and renders `NewTerminalUnattachedView` (standard not-attached state with no Retry button; creates nothing).
6. **Gating unregistered `"New thread on {machine}"`:** Gated on `workspace.navigator.registry.canDraw(.thread(.draft(GoatThreadDraft())))` so it stays hidden until the new-task lane registers `.thread(.draft(...))` (zero dead controls).

## Verification Results

- Independent Review (`antigravity / gemini-4-neon`, `xhigh`):
  - Round 1 on `1dd10a73df80a7e4ba833d26d70bcd52d3c795fa`: 0 P0, 2 P1 (`TerminalViewModel` staged launch retry loss & wrong-session `onOpened`), 3 P2, 4 P3.
  - Round 2 on `0da3a785210ebcef14c10242809803fb6dd0d1e2`: **APPROVE** (0 P0, 0 P1, 0 P2, 0 P3).
- Visual polish (`NewTerminalSheetView.swift` principal toolbar title in Light mode + `NewTerminalSheetComponents.swift` capsule layout rounding) verified via fresh Light/Dark simulator snapshot renders (`12 PNGs` emitted, 0 failures).
- `NOT RUN:` live paired GOAT host E2E (pending M3-INT production bindings for the 3 new `GoatCoreClientProtocol` methods and shell lane `WorkspaceShellView.newTerminalAction` hook).
