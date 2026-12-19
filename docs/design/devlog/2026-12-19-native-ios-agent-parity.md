# Native iOS agent parity, pass 12

## Goal and baseline

Implement the agent and workflow parity fixes on base `9fde5b50013555760a280fbb9c6446754f73e28a`.
RN references at `5c2b8db0bd6720604ea6f78c48abfe60409068b2`:
`apps/mobile/src/features/threads/ThreadAgentsSheet.tsx:175`,
`apps/mobile/src/features/threads/ThreadWorkflowGroup.tsx:66`,
`apps/mobile/src/features/threads/threadAgentsPresentation.ts:130`,
`apps/mobile/src/features/threads/SubagentRow.tsx:76`,
`apps/mobile/src/features/threads/SubagentStatusDot.tsx:6`, and
`apps/mobile/src/features/threads/SubagentStopButton.tsx:58`.

## Evidence and decisions

- The pending-only workflow selection regression failed before the fix: one test, one failure,
  selecting `queued` instead of `working`. The same test passed after the workflow change.
- Before the destination fix, `ThreadAgentsRenderingTests` observed 16 child builders in two
  renders; `ThreadAgentsPreviewTests` found four missing child targets.
- Status color follows RN's semantic blue, green, rose, and muted tones using native palette tokens.
- Row details require core binding producers for provider driver, branch, folder, memory grant
  ceiling, current memory access, and its reason.

## Verification and open work

- `swift build --build-tests -Xswiftc -warnings-as-errors`: passed after the final test-class rename.
- `swift test --filter 'ThreadAgents|AgentAwareness|ThreadBackgroundWork'`: 44 tests, zero failures,
  one snapshot skipped because its output directory was not configured.
- `swift test`: exited 0 with 2,056 XCTest tests, 48 skipped and zero failures, and 354 Swift Testing
  tests passed. A previous run's wrapper failed to retain the exit status; the corrected rerun supplied it.
- `node scripts/check-discipline.ts origin/goat2_native_ios_trunk HEAD`: zero findings.

NOT RUN: simulator capture (the lead owns the simulator); a live one-second timeline tick was not
observed by the rendering regression, which renders the roster twice.
