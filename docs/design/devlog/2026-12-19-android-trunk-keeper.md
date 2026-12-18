# 2026-12-19 Android trunk keeper

Branch `goat2_native_android_trunk` integrates the open Android native branches for the native port
(Native Port Charter, 2026-12-19). This entry records the keeper's verification and changes.

## State on 2026-12-19

- Base: `origin/goat2` 35886fd5232 (merged once into the trunk at 68e4fe35784).
- Integrated branches (tip in trunk): wave7b_android_design_sync 5333d2862b4, wave7c_android_core_tabs ef864f97af5,
  wave7d_android_thread_feed 948a2e1055a, wave7e_android_m4a_dev_surfaces 11a88c6b729,
  wave7f_android_m4c_control_surfaces 489b411b9da, wave7g_android_m4b_domain_surfaces 9f097e43a9d,
  wave7i_android_provider_glyphs f6533a4c4bd, wave8c_android_usage_palettes_haptics 8599229aba1,
  wave8e_android_media_qr_picker c9ad87fcfe1, wave8f_native_i18n_catalogs d17d507172c.
- The textual merges compiled with no fixes: `:app:compilePreviewDebugUnitTestKotlin` reported zero errors.

## Debug-only demo launch

- `apps/mobile-android/app/src/debug/java/si/goat/mobile/DemoLaunch.kt` boots the app on `PreviewGoatCoreClient`
  fixtures when started with `--ez si.goat.mobile.DEMO true`. The `src/release` twin ignores the extra.
- `MainActivity` no longer passes `onTogglePreviewDemo`, so the "Enter interactive preview mode" button in Library
  settings and Pairing (no RN counterpart) stops rendering. The dead parameters remain in lane-owned files.
- Release proof: `DemoLaunchReleaseTest` (release unit-test source set) and
  `:app:verifyPreviewReleaseExcludesDemoLaunch`, which scans the minified preview release APK dex for the extra and
  fixture strings. Before the change that APK contained `@android-builder` (2 hits), the fixture bot subtitle (1) and
  "Enter interactive preview mode" (1).

Launch for captures:

```
adb shell am start -S -n si.goat.goat2.native/si.goat.mobile.MainActivity --ez si.goat.mobile.DEMO true
```

## Verification (head after the demo launch commit)

Environment: Linux build host, Temurin 17 from the Gradle JDK cache as `JAVA_HOME` (the system JDK 21 has no javac).

| Gradle task | Tests | Failures | Skipped |
|---|---|---|---|
| `:app:testPreviewDebugUnitTest` | 247 | 0 | 0 |
| `:app:testPreviewReleaseUnitTest` | 247 | 0 | 0 |
| `:app:testDevDebugUnitTest` (before the demo commit) | 244 | 0 | 0 |
| `:app:testProductionDebugUnitTest` (before the demo commit) | 244 | 0 | 0 |

`:app:assemblePreviewDebug`, `:app:assemblePreviewRelease` and `:app:verifyPreviewReleaseExcludesDemoLaunch` succeeded.

## Findings

- No CI job builds or tests `apps/mobile-android` or `apps/mobile-ios`; the opt-in labels cover Rust, web, RN
  (`apps/mobile/`) and Pen only. Local Gradle runs are the only proof for this tree.
- Activity recreation (rotation, dark mode) loses state: `WorkspaceShell.kt:183-189` clears the open thread in a
  `LaunchedEffect(coreClient)` that runs again after recreation, and the tab view models (`WorkspaceShell.kt:153`)
  are plain `remember` objects, so the Threads filter resets.
- Screens with no caller on the trunk: `M4CScreenFactory` (Settings, Machines, Fleet control, Notifications,
  Diagnostics), `M4BScreenFactory` (Git write, Notes, Memory, Media Studio, Live view), `UsageScreen`,
  `ImageLightboxView`, `LiveQRScannerView`, `PhotoAttachmentPickerSheet`.
- The core tabs carry the same class of invented UI as the iOS audit found (Threads "Grouped / Flat / Owned agents
  only" and status pills, Inbox buckets "Needs You / Running / Unread Done / Snoozed").

NOT RUN: `:app:testDevDebugUnitTest` and `:app:testProductionDebugUnitTest` after the demo launch commit (the change
adds no flavor-specific code); TalkBack walkthrough; foldable and tablet emulator captures.
