# 2026-12-19 — Wave 11F-Android: remote browser, device preview, voice input, find bar, thread board

## Goal

Native Android (`apps/mobile-android`, Jetpack Compose) ports of five RN surfaces, 1:1 with RN behavior and the
iOS Wave 11A/11B/11C views: the remote browser (normalized taps, scroll, address, tab switcher, control lease,
Emergency Stop, privacy curtain) with the computer-use strip, the device live preview (device picker, touch, swipe,
hardware keys, fail-closed curtain), voice input, in-thread find (Unicode/Hangul match counts, wrap-around), and the
multi-agent thread board (Needs you, stale items, resolve, Quick steer, overview).

## Baseline and scope

- Started stacked on `goat2_wave7b_android_design_sync` (#6474). #6474 merged into `goat2` by merge commit, so the
  branch merged `origin/goat2` `67b5a7b11ab` (includes #6522, the native Android trunk) cleanly and the PR targets
  `goat2`.
- New files only, in `features/{remotebrowser,devicepreview,voiceinput,conversationfind,threadboard}/` and
  `src/test/.../Wave11FRemoteAndInteractiveTest.kt`. No existing file is edited; nothing is wired into
  `MainActivity`/`WorkspaceShell` yet (the ViewModels take injected clients; wiring is a follow-up lane).
  Two files beyond the original list keep files under 600 lines: `RemoteBrowserAutomationStrip.kt` and
  `ThreadBoardOverview.kt`.

## Decisions

- Behavior truth is RN (`apps/mobile/src/features/{browser,devices,voice-input,board}`); visual truth moved on
  2026-12-19 (owner) to the native iOS trunk (`goat2_native_ios_trunk`, `apps/mobile-ios/Sources/Features/*`,
  #6521/#6546): iOS shapes built in Compose (inset-grouped 24dp overview card, 16dp flat cards with hairline rows,
  capsule recipients, round primary send button, iOS type sizes 18/15/13/12 with the platform font), Android
  behavior kept (BackHandler/predictive back, insets, IME, TalkBack, ModalBottomSheet). No blur, no new dependency.
- Remote browser: control and target epochs fence late `takeControl`/`openAddress` answers after Stop, revocation,
  retarget, disconnect and disposal; late grants are released; releases retry in a lifecycle-independent owner
  (RN `useGoat2LiveView.ts:193-208,309,426-445,622-636`). The requested tab id is kept apart from the resolved one;
  OFF keeps its own curtain reason across tab updates.
- Device preview: stream generation per selection and mount; callbacks with a stale key or generation are dropped;
  disposal clears focus (RN `DevicePreviewRouteScreen.tsx:306-314`). Identity-free `onFrame` overloads remain for
  tests only; production stream wiring must use the identity-bearing ones.
- Voice: the process-wide owner is held until the recorder has stopped and released (RN `VoiceInputProvider.tsx:190-204`).
- Board Quick steer is a rule-for-rule port of `boardSteerDraft.ts` plus the `MobileBoardSteer.tsx` guards: sends
  go only to the selected active member (`to = [memberId]`), drafts belong to their member, a departed recipient is
  never silently replaced, Hold blocks sending and keeps the draft, a failed send keeps its request id for Try again.
- Board overview ports `MobileBoardOverview.tsx`: Goal, first three outcomes with Show all, status/channel/host
  meta and jump, Add outcome sending the whole plan at its revision, `plan_conflict` notice, Try again re-attaching
  the board (`ThreadBoardClient.reload`), read-only notice, Members.

## Verification

Filled in at READY with the pinned head SHA, per-flavor test counts and the reviewer.

NOT RUN: Android emulator or device (lidge rule: no emulator); production wiring into `MainActivity` (out of scope).
