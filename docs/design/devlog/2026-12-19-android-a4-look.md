# Android A4: the native Android look follows the iOS trunk

## Goal

Owner decision (2026-12-19): "Android should follow the Swift app to some degree instead of keeping the
stock native default set." This replaces the earlier rule "Material 3 components, no imitation of iOS".
Lane A4 ships the shared theme and components other Android lanes consume (deliverable 1), then
replaces the remaining stock Material chrome on the trunk outside the files lanes A1/A2/A3 rewrite
(deliverable 2). Behaviour and navigation stay the shipping React Native app's; Android platform
behaviour stays (predictive back, edge to edge, insets, IME, TalkBack, system pickers and permission
dialogs, ripple). Platform font, no new dependency.

## Baseline & audit evidence

- Base: `origin/goat2_native_android_trunk` @ `67b5a7b11abc` (observed, `git log -1`).
- Visual reference: `origin/goat2_native_ios_trunk` @ `ac3704be4bfd`, `apps/mobile-ios/Sources`
  (read: `DesignSystem/GoatTokens.swift`, `DesignSystem/GoatChromeComponents.swift`,
  `Features/Workspace/WorkspaceGlassChrome.swift`, `WorkspaceMuseDock.swift`, `WorkspaceRetainedSlots.swift`,
  `WorkspaceTabHeader.swift`, `WorkspaceCardPrimitives.swift`, `WorkspaceShellView.swift`,
  `Features/Library/LibraryTabView.swift`, `Features/Thread/ThreadComposerComponents.swift`,
  `Features/Thread/ComposerPickerState.swift`).
- Baseline gate (observed): `:app:testDebugUnitTest :app:assemblePreviewDebug` exit 0 on the base.
- Inferred from reading code: the Android default palette had drifted from the iOS palette (dark card
  `#141418` vs iOS `#24262C`, ink `#0D0D0D` vs `#15171B`, sheet radius 28dp vs 20pt), the shell used
  stock `NavigationBar`/`NavigationRail`, and `ui/components` had only a search field, filter pill, badge,
  banner and state card, all on stock Material controls.

## Decisions

1. Default palette values move to the iOS `GoatColorPalette` (`GoatTokens.kt`); new derived roles
   (`icon`, `iconMuted`, `hairline`, `sheet`, `dockSelectedPill`, `cardAlt`, `glassTint`, `glassBorder`)
   are extension properties so the six curated palettes and Material You dynamic colour stay consistent
   without widening `GoatColorTokens`.
2. Radii, layout, glass, composer and type tokens live in `ui/theme/GoatChromeTokens.kt`, each citing its
   Swift `file:line`; `IosParityTokensTest` asserts every mirrored value with the same citation.
3. Floating chrome is a translucent tint of the card colour + hairline + top highlight + soft shadow drawn
   outside the shape only. No backdrop blur: Compose has no cheap backdrop blur for in-window content.
4. Touch floor stays 48dp (Android) where iOS uses 44pt; the segmented track grows from 44 to 48dp.
5. Sheets keep material3 `ModalBottomSheet` (system drag, scrim, predictive back, IME insets) restyled
   with 20dp top corners, the iOS sheet colour and a 36x5 grabber.

## Token mapping (Android <- iOS)

| Android token | Value (Light / Dark) | iOS source |
|---|---|---|
| `GoatColorTokens.screen` | `#F1F2F4` / `#0B0B0D` | `GoatTokens.swift:107` / `:144` |
| `card` | `#FDFDFE` / `#24262C` | `:108` / `:145` |
| `groupedCard`, `secondarySurface` | `#EAECF0` / `#2B2E35` | `:109` / `:146` |
| `border` | `#DCDFE5` / `#2D3038` | `:110` / `:147` |
| `navSelectedIndicator` (rowSelected) | `#E0E4EB` / `#2C3038` | `:113` / `:150` |
| `foreground`, `primary`, `icon` | `#15171B` / `#F1F2F5` | `:114,:116,:118` / `:151,:153,:155` |
| `foregroundMuted` | `#363E49` / `#BCC2CF` | `:115` / `:152` |
| `onPrimary` | `#FFFFFF` / `#15171B` | `:117` / `:154` |
| `foregroundTertiary`, `iconMuted` | `#555E6B` / `#9BA3B3` | `:119` / `:156` |
| `attention`, `statusOnline`, `danger`, `prMerged` | unchanged, already equal | `:121-129` / `:157-163` |
| `focus` dark | `#339CFF` lifted to `#3DA2FF`: on the lighter iOS dark card the diff hunk header measured 4.42:1 under its 12% focus wash, now 4.65:1 (WCAG AA) | `:157` |
| `prDraft` | `#5D5D5D` / `#A3A3A3` | `:131` / `:165` |
| `sheet` (derived = screen) | `#F1F2F4` / `#0B0B0D` | `:111` / `:148` |
| `hairline` (derived) | border at 70% | `:183` |
| `dockSelectedPill` (derived) | `#FFFFFF` / rowSelected | `WorkspaceCardPrimitives.swift:12-16` |
| `cardAlt` (derived) | card / groupedCard | `WorkspaceCardPrimitives.swift:19-23` |
| `glassTint` (derived) | card at 0.74 / 0.72 | `WorkspaceGlassChrome.swift:20` |
| `glassBorder` (derived) | border at 0.85 | `WorkspaceGlassChrome.swift:107` |
| `GoatGlass` shadow | radius 16, y 8, alpha 0.08 / 0.36 | `WorkspaceGlassChrome.swift:12-16` |
| `GoatGlass` highlight | white 0.9→0.25 / 0.22→0.04, 0.75dp | `WorkspaceGlassChrome.swift:24-34, :112` |
| `GoatRadius.Card / ExpandedCard / PairingCard` | 16 / 22 / 24dp | `GoatTokens.swift:191-195` |
| `GoatRadius.Dock / DockWithComposer` | 30 / 28dp | `WorkspaceMuseDock.swift:56` |
| `GoatRadius.ComposerCompact / Multiline` | 27 / 31dp | `GoatTokens.swift:199-201` |
| `GoatRadius.Chip / InsetSection / InboxCard` | 16 / 24 / 20dp | `WorkspaceCardPrimitives.swift:59, :139, :157` |
| `GoatRadius.SegmentedTrack / Segment` | 12 / 8dp | `LibraryTabView.swift:130, :121` |
| `GoatRadius.SearchField` | 24dp | `WorkspaceTabHeader.swift:201` |
| `GoatRadius.Sheet` (`GoatTokens.SheetRadius`) | 20dp (was 28) | `ComposerPickerState.swift:418` |
| `GoatLayout.MinTouchTarget` | 48dp (iOS 44pt) | `GoatTokens.swift:208` (deviation) |
| `GoatLayout.HeaderHeight / ScreenHorizontalPadding` | 52 / 16dp | `GoatTokens.swift:210-212` |
| `GoatLayout.HeaderActionButtonSize / HeaderIconSize` | 38 / 18dp | `GoatTokens.swift:214-216` |
| `GoatLayout.CardPadding / SectionSpacing` | 14 / 12dp | `GoatTokens.swift:222-224` |
| `GoatLayout.BorderWidth / HairlineWidth` | 1 / 0.5dp | `GoatTokens.swift:226-228` |
| `GoatLayout.DockPadding / DockRowSpacing / DockHorizontalInset` | 7 / 6 / 14dp | `WorkspaceMuseDock.swift:53, :16`, `WorkspaceShellView.swift:173` |
| `GoatLayout.SegmentMinHeight` | 40dp (iOS 36pt) | `LibraryTabView.swift:119` (deviation) |
| `GoatLayout.ComposerActionCircle / StopSquare` | 32 / 11dp (r 2.5) | `ThreadComposerComponents.swift:156-158` |
| `GoatComposerStyle` | border 0.85 / 0.68, shadow 0.08 r12 / 0.30 r16, y 4 | `ThreadComposerComponents.swift:183-192` |
| `GoatType.HeaderTitle … Mono` | 18 SB, 15 SB, 16 M, 15, 13, 12 SB, 13 M, 13 mono | `GoatTokens.swift:232-239` |

Unchanged on purpose: terminal canvases stay `#16171A` / `#101013` (the palette registry forbids the
legacy `#181818` iOS still uses), and Material You dynamic colour stays opt-in.

## Work log

- 2026-12-19: red-first `IosParityTokensTest` (4 of 8 failed on the base palette and the 28dp sheet
  radius), then the palette and radius moved to the iOS values.
