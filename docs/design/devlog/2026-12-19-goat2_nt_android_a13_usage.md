# 2026-12-19 — Android lane A13: Usage, Account, Widget & Theme Palettes

## Goal

Bring native Android (`apps/mobile-android`) to full React Native parity (`origin/goat2:apps/mobile/src/**`, Android variant) for the Usage feature (`SettingsUsage` and `SettingsUsageAccount`), Android home-screen subscription usage widget (`U4-29`), and theme palettes + Material You (`U1-40`), following the iOS PR #6557 look reference (`origin/pr6557`) while keeping Android platform behavior (edge-to-edge, insets, predictive back, TalkBack, zero new dependencies, every file <= 600 lines).

## Baseline

- Base & PR target: `origin/goat2_native_android_trunk` at `5454b173fc` (includes `#6547` lane A1 navigator and `#6545` Wave 12F).
- Branch: `goat2_nt_android_a13_usage`.
- RN truth: `origin/goat2` (`apps/mobile/src/features/usage/**`, `apps/mobile/src/widgets/**`, `apps/mobile/src/lib/mobileTheme.ts`, `apps/mobile/src/Stack.tsx`).
- iOS look reference: PR #6557 (`origin/pr6557` at `4fcfb7ba7c`, `apps/mobile-ios/Sources/Features/Usage/**`).
- Scope rows: `U4-26`, `U4-27`, `U4-28`, `U4-29`, `U1-40`, plus destinations behind `U1-16` / `U4-25` (`SettingsUsage` and `SettingsUsageAccount`).

## Plan Table

| # | Slice | Files | Closes / Purpose | Status |
|---|---|---|---|---|
| 1 | Core usage contracts, preview fixtures & U1-40 theme hook | `core/UsageModels.kt`, `core/PreviewUsageFixtures.kt`, `core/GoatCoreClient.kt`, `core/PairingAndSettingsModels.kt`, `core/PreviewGoatCoreClient.kt`, `core/UnboundGoatCoreClient.kt`, `MainActivity.kt` | Not-attached defaults + Preview demo data for Usage; `themeId` (`stock`, `goat-chat`, `grove`, `ocean`, `ember`, `iris`, `material-you`) wired to `GoatPaletteTheme` / `GoatNativeTheme(dynamicColor)` without editing `ui/theme/` (`U1-40`) | Planned |
| 2 | Usage math, formatting, tabs, series & ViewModel | `features/usage/UsageRangeMath.kt`, `UsageFormatting.kt`, `UsageTabsAndSeries.kt`, `UsageViewModel.kt` + unit tests | 1D/7D/30D/All clock-aware ranges (DST-safe & midnight re-read), bar/line/heatmap math, tab visibility & default resolution, environment filtering, scoped fleet/machine ledger, pull-to-refresh, reset credits, Cursor keychain (`U4-26`, `U4-27`, `U4-28`) | Planned |
| 3 | Usage UI, charts, Account screen & route wiring | `features/usage/UsageSegmentedControl.kt`, `UsageChartViews.kt`, `UsageTokensPane.kt`, `UsageLimitsPane.kt`, `UsageAccountScreen.kt`, `UsageFleetPane.kt`, `UsageScreen.kt`, `ui/workspace/WorkspaceDestinations.kt` (delete obsolete `UsageState.kt` / `UsageComponents.kt`) | Fleet / Remaining / Tokens & cost tabs, interactive Bar / Line / Heatmap tap-to-inspect charts, providers, totals, cost by type & speed, by model, limits & reset credits, RN empty/error/not-attached copy, `SettingsUsageAccount`, route registration (`U4-26`, `U4-27`, `U4-28`, `U1-16`/`U4-25` destinations) | Planned |
| 4 | Android home-screen Subscription Usage widget | `features/usage/widget/*`, `res/values/widget_strings.xml`, `res/xml/subscription_usage_widget_info.xml`, `res/layout/widget_subscription_usage*.xml`, `res/drawable/widget_*.xml`, `AndroidManifest.xml` + unit tests | Native `AppWidgetProvider` + `AlarmManager` expiry receiver matching RN `SubscriptionUsage.android.tsx` (Codex/Claude rows, `<=10%` danger, 15m stale expiry, unpaired copy, cold-start deep link `settings/usage?tab=limits`) (`U4-29`) | Planned |
| 5 | Verification, headless renders & independent review | `testPreviewDebug/.../contactsheet/UsageHeadlessRenderTest.kt`, `Wave8CUsagePalettesHapticsTest.kt`, `ThemePaletteU140Test.kt` | `:app:testDebugUnitTest :app:assemblePreviewDebug`, `scripts/check-discipline.ts`, Light & Dark headless renders uploaded from PR head, `codex / anthropic/claude-opus-5-5` (high) independent review | Planned |

## Results

_Updated as slices complete._
