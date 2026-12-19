# 2026-12-19: Android lane A10, large screens and the hardware keyboard

## Goal

Port the React Native app's Android large-screen behaviour to the native Android app (`apps/mobile-android`): the
600-839dp split and the 480dp height rule, the rail and its menu, the detail stack in the split, Back and predictive
Back, folding, rotation, hinge and tabletop posture, the soft keyboard rule, hardware chords, the Ctrl+K command
palette, launcher shortcuts and the reading width. RN truth: `apps/mobile/src` on `origin/goat2`
(`features/layout/AdaptiveWorkspaceLayout.tsx`, `features/layout/createWorkspaceStackNavigator.android.tsx`,
`lib/layout.ts`, `lib/adaptive-viewport.ts`). Rows: pass-2 U6-01..U6-21 except U6-06 (lane 12F); pass-1 TICKET-69..77.

## Baseline

- Base: `origin/goat2_native_android_trunk` `67b5a7b11a`, with lane A1's navigator branch
  `origin/goat2_nt_android_a1_shell_nav` `98ae355bd1` merged first (the trunk did not contain it yet).
- Lane A1 owns `WorkspaceShell.kt` and the phone shell, so the adaptive layout lives in new files under
  `app/src/main/java/si/goat/mobile/ui/adaptive/` with one entry point, `AdaptiveWorkspaceRoot`, for A1 to mount.

## Plan (P) and audit (A)

| Unit | Rows | Owner | Files |
|---|---|---|---|
| Window math: split, rail and list widths, hinge, fold band, keyboard rule | U6-01, U6-02, U6-03, U6-16, U6-17 | lead | `AdaptiveWorkspaceMetrics.kt`, `AdaptiveWorkspacePanes.kt` |
| Split host: rail, list, detail stack, overlays, Back | U6-04, U6-05, U6-07..U6-15 | lead | `AdaptiveSplitHost.kt`, `AdaptiveSplitStack.kt`, `SplitBackRouter.kt`, `WorkspaceNavigationRail.kt`, `WorkspaceEmptyDetail.kt`, `AdaptiveWorkspaceLayout.kt` |
| Fold observer (Jetpack WindowManager) | U6-16 | lead | `WindowFoldObserver.kt` |
| Hardware chords | U6-18 | worker W2 | `keyboard/*` |
| Palette search and ranking | U6-19 | worker W1 | `palette/PaletteSearch*.kt`, `palette/PaletteThreadSearch.kt`, `palette/CommandPaletteItems.kt` |
| Palette screen and host calls | U6-19 | lead | `palette/CommandPalette*.kt`, `core/PaletteHostModels.kt` |
| Launcher shortcuts | U6-20 | worker W3 | `shortcuts/*` |
| Reading width | U6-21 | lead | `ChatColumn.kt` (applied by lane A3) |

Decisions:

- Fold input: RN reads Jetpack WindowManager (`apps/mobile/modules/goat-native-controls/android/build.gradle:46`,
  `androidx.window:window:1.5.1`). The lane rules forbid new dependencies, so the coordinator was asked and ruled
  (2026-12-19): add `androidx.window:window` at RN's 1.5.1 if it builds with AGP 8.7.3 and compileSdk 35. It does
  (compile and `:app:assemblePreviewDebug` with its AAR metadata check pass), so 1.5.1 is declared once in
  `gradle/libs.versions.toml` and `app/build.gradle.kts`, and only `WindowFoldObserver.kt` uses it, behind the
  `WindowFoldSource` interface; tests and renders pass a fixed fold through `LocalWindowFoldSource`.
- In a split, card routes up to the first sheet or modal render in the detail column, and sheets and modals over the
  whole window (RN `WorkspaceStackView`). A1's `GoatNavigationHost` draws every entry over Home, so the split has its
  own host and Back router; both read the same `GoatNavigationState`, so the open route survives fold, unfold and
  rotation.
- Hardware chords: Compose delivers key events only to a focused node, and with nothing focused Ctrl+K never arrived
  (observed in the Robolectric test). RN's root view intercepts in `dispatchKeyEvent` regardless of focus, so the
  host wraps the activity window's key dispatch while composed and restores it on dispose.
- The rail resets the root stack to Home (or the Settings list) on every selection, sheets included
  (`AndroidWorkspaceNavigation.android.tsx:173-186`), unlike the dock's `selectTab`, which keeps overlays.
- Controls whose screen is not registered stay hidden: rail Settings (lane 12F), the empty detail's Scan QR code
  (pairing page), palette rows for Notes, Add project, the Settings pages and project drafts.
- The palette leaves out "Open memory": RN shows it only when a host reports memory, and no native host call says so.
- Ctrl+Shift+C (copy PR link or thread) stays off: RN copies a composer-context thread chip
  (`packages/client-runtime/src/threadReference.ts`), a format the native app does not have yet.
- U6-17: "composer editing" is any focus inside the open thread's detail column; RN sets it from the composer alone.

## Build (B) and check (C)

Results are filled in below as they run.

