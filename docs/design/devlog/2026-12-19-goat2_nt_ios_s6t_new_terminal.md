# Devlog — Lane S6t: Native iOS `NewTerminalSheet` (`P7T2b-05`)

- **Date:** 2026-12-19
- **Branch:** `goat2_nt_ios_s6t_new_terminal`
- **Base / PR Target:** `origin/goat2_native_ios_trunk` (`c7e0d268dd7c`)
- **RN Truth:** `origin/goat2` (`apps/mobile/src/features/terminal/NewTerminalSheet.tsx`, `terminalLauncherMemory.ts`, `openThreadTerminal.ts`, `terminalLaunchContext.ts`, `terminalMenu.ts`, `components/ui/MachinePicker.tsx`, `state/execution-machine/mobileExecutionMachine.ts`, `state/lastExecutionMachine.ts`, `packages/goat2-client/src/mobileTerminalSheet.ts`, `packages/goat2-client/src/defaultExecutionMachine.ts`)
- **Closed Parity Row:** `P7T2b-05` (`[MISSING-VISIBLE]`, P1)

## Plan Table (P -> A -> B -> C -> D)

| Phase | Step | Owner / Model | Status | Notes |
|---|---|---|---|---|
| P | Read RN `NewTerminalSheet`, `@goat2/client` helpers, native `Terminal`/`Workspace`/`Protocols` | Lead (Gemini Neon High) | Done | Verified `WorkspaceViewModel.newTerminalAction` hook, `.threadTerminal` route params, `GoatUnattachedStateView` pattern, RN golden index (`NewTerminal`: 0 captures, RN source is truth) |
| A | Contract & ownership audit | Lead (Gemini Neon High) | Done | Zero edits to `Features/Workspace` or `Features/Threads`; 3 new `GoatCoreClientProtocol` methods with throwing defaults + Preview + Cutover; 1 small staged-launch hook in `TerminalViewModel.swift` |
| B1 | Contracts, protocol defaults, Cutover forwarding, Preview demo data | Lead (Gemini Neon High) | In progress | `TerminalLauncherModels.swift`, `GoatCoreClientProtocol.swift`, `CutoverGatedGoatCoreClient.swift`, `PreviewGoatCoreClient+TerminalAndPrs.swift` |
| B2 | Pure logic, memory, staging + unit tests (parallel worker) | Worker A (Gemini Neon High) | Pending | `TerminalLauncherLogic.swift`, `TerminalLauncherMemory.swift`, `TerminalLauncherLogicTests.swift` |
| B3 | ViewModel, SwiftUI sheet & components + `TerminalViewModel` hook (parallel worker) | Worker B (Gemini Neon High) | Pending | `NewTerminalSheetViewModel.swift`, `NewTerminalSheetView.swift`, `NewTerminalSheetComponents.swift`, `TerminalViewModel.swift` |
| B4 | ViewModel parity tests & headless Light/Dark snapshot tests | Lead (Gemini Neon High) | Pending | `NewTerminalSheetViewModelTests.swift`, `NewTerminalSheetSnapshotTests.swift` |
| C | Gates (`swift build`, `swift test`, iOS Simulator `xcodebuild`, `check-discipline.ts`) | Lead (Gemini Neon High) | Pending | One build/test at a time, load/core < 1.5, free disk >= 20 GB, arm64 simulator |
| C-Review | Independent code review (fresh reviewer) | Reviewer (Gemini Neon XHigh) | Pending | Fresh context, max 2 rounds, P0/P1 block |
| D | Capture Light/Dark PNGs, upload via `pr-evidence-upload.sh`, open PR via `pull_request.create` | Lead (Gemini Neon High) | Pending | Report READY with full summary |

## Architecture & Decisions

1. **No route (`NewTerminalSheet` is a local sheet):** RN renders `<NewTerminalSheet onClose={...} />` as a `ModalSheet` (`formSheet` on iOS) with no navigation route (`WorkspaceRootScreen.tsx:561`). Native iOS implements `NewTerminalSheetView` as a SwiftUI sheet inside `NavigationStack` with `.presentationDetents([.medium, .large], selection: ...)` (defaulting to `.large`) and `.presentationDragIndicator(.visible)`.
2. **Shell wiring hook (owned by shell lane, not edited here):**
   - `WorkspaceViewModel.newTerminalAction` is already wired to both the Threads dock `New terminal` pill (`WorkspaceAccountMenu.swift:186,199-211`) and the Terminals roster (`ThreadsDestinations.swift:70`).
   - One-line hook for shell lane in `WorkspaceShellView`: add `@State private var isNewTerminalPresented = false`, set `viewModel.newTerminalAction = { isNewTerminalPresented = true }` (on appear), and attach `.sheet(isPresented: $isNewTerminalPresented) { NewTerminalSheetView(workspace: viewModel) }`.
3. **Host calls added to `GoatCoreClientProtocol`** (all fail closed with `GoatCoreError.coreBindingNotAttached`):
   - `loadTerminalLauncherSnapshot() async throws -> TerminalLauncherSnapshot` (RN: `useFleetMachines`, `useThreadShells`, `useProjects`, `readEnvironmentScope(AuthTerminalOperateScope)`, `useExecutionMachine` [`GOAT2_NOTIFICATIONS_METHODS.get`], `useEnvironmentServerConfig`, `useTerminalSummariesAcross`)
   - `createTerminalBackingThread(_ request: CreateTerminalBackingThreadRequest) async throws -> String` (RN: `NewTerminalSheet.tsx:218-235`, `threadEnvironment.create`)
   - `openTerminal(environmentID:threadID:terminalID:cwd:initialInput:) async throws -> TerminalSnapshot` (RN: `openThreadTerminal.ts:31-40` + `ThreadTerminalRouteScreen.tsx:238-362`)
4. **Without a host:** `NewTerminalSheetViewModel` catches `GoatCoreError.coreBindingNotAttached` and displays the standard unattached state (no Retry button, never raw bridge error, creates nothing).
5. **Staged launch handoff to `ThreadTerminal`:** `PendingTerminalLaunchStore` carries `cwd`, `initialInput` (`cd ~/...`), and `onOpened` (which commits `TerminalLauncherFolderMemory` and `LastExecutionMachineStore` only once the opened session reaches `.running`, matching RN `ThreadTerminalRouteScreen.tsx:358-362`). `TerminalViewModel.loadRoute()` consumes this staged launch via a minimal hook.
6. **Gating unregistered `"New thread on {machine}"`:** RN offers `New thread on {machine}` when a linked machine is online and has terminal access but no chat (`NewTerminalSheet.tsx:378-392`). Native gates this button on `navigator.registry.canDraw(.thread(.draft(...)))` so it stays hidden while drafts remain unregistered on trunk (zero dead controls).

## Verification Results

_Pending execution._
