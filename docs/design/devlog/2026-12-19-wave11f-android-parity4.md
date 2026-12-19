# 2026-12-19 — Wave 11F-Android: RN parity pass 4 follow-up

## Goal

Close the Wave 11F rows of RN vs native Android parity pass 4 (coordinator, trunk `77e359b447`): N5-203..N5-210 in
code, one commit per row with red-first tests, and N5-201 as mount lines for the lanes that own the thread screen
(A3) and the shell (A1), which this lane does not edit.

## Baseline

- Branch `goat2_wave11f_android_parity4`, cut from `origin/goat2_native_android_trunk` `24a069cba7c`; PR against
  the trunk.
- Behavior truth: RN `apps/mobile/src` (identical to `origin/goat2` `deab308d6b` per the audit). Look: the iOS trunk
  shapes already in these files; lane A4's shared components (#6577) are not merged, so nothing depends on them.

## Rows

| Row | Commit | Change |
|---|---|---|
| N5-204 (P0) | `ed20823db67` | Voice: `Stop and send` while recording (commit transcript, then send once); the mic hides when no transcriber exists, as RN Android does |
| N5-203 (P0) | `fc10c4bd484` | `ThreadBrowserPreview` carries `tabId` and `surface` (links `?tabId=`, `?surface=desktop`) into the browser view model. Hook in A1's `GoatRoute.kt` and `GoatLinkMatcher.kt`, marked `// Hook for Wave 11F` |
| N5-207 (P1) | `19c15e64dc5` | Find bar: focus on open, `placeholder` parameter, reveal once per settled query when matches exist (also after Load older), none when opened on a history hit, no inline clear button, `Search history` label |
| N5-208 (P1) | `8d6e355b30f` | Process-wide dictation registry and `GlobalVoiceInputControl` with the edge dictation pill |
| N5-206 (P1) | `4e6b4de8913` | Board handoff (Handoff details, Join board confirmation, Open thread) and the board sheet's loading and remote failure states with Try again |
| N5-210 (P2) | `16822c5f3ba` | Hold disabled on a board that is not writable; Release control disabled while a release, address open or Stop is in flight |
| N5-205 (P1) | `2ab2e03b963` | `ThreadDevicePreview` carries `deviceKey` (RN's `[hostId, deviceId]` JSON); device-list load failure with Retry |
| N5-209 (P2) | `3854fcf5fa6` | All Wave 11F copy moved to `res/values*/strings_w11f_*.xml`, generated from RN's catalogs in the eight app locales by `apps/mobile-android/scripts/w11f_strings.py` (refuses strings RN lacks). RN copy that RN never translates goes to `*_en_only.xml` (values only, checked verbatim against the cited RN file). Invented strings removed (e.g. "Dictate into composer", "Remote browser frame", "Opening address", "on remote host"). Models return `Wave11FText` (resource or host text) |

## Decisions

- N5-208: Live Voice (RN `LiveOrb.tsx`, `LiveCallSheet.tsx`, `LiveDock`) is not ported: it needs a realtime call
  transport Android does not have. Nothing is stubbed; the components stay listed here as open.
- N5-209: strings that RN shows but never wraps in `gt()` (some accessibility labels, `packages/client-runtime` voice
  messages, `useMobileBoard.ts` client errors) stay English in every locale, as in RN.
- Workers: four Gemini Neon (high) slices for the rows, three for N5-209 by area; the lead wrote the string tool,
  `Wave11FText`, the board client-error resources and the mount lines.

## N5-201: mounts for lanes A1 and A3 (Wave 11F does not edit their files)

Each line uses the composables and parameters as they exist on this branch (placeholders in angle brackets are the
owning lane's values). "Needs" names what must exist first; where a client has no Android binding yet, the mount
waits for it (no placeholder clients). The pill and find mounts need nothing else and can land now.

| RN entry point | Owner and file | One-line mount (composable call and parameters) | Needs |
|---|---|---|---|
| Header overflow "Find in thread" (RN `ThreadHeader.tsx:62-76`), overlay over the feed (RN `ThreadDetailScreen.tsx:1543-1557`, `ConversationFind.tsx:59-77`) | A3, `ui/features/thread/ThreadDetailScreen.kt`, inside the feed `Box(Modifier.weight(1f))` (line 225) | `if (findOpen) ConversationFindBar(entries = findEntries, hasOlderHistory = false, onRevealMatch = { m -> state.items.indexOfFirst { it.id == m.entryId }.takeIf { it >= 0 }?.let { i -> uiScope.launch { listState.animateScrollToItem(i) } } }, onClose = { findOpen = false }, modifier = Modifier.align(Alignment.TopCenter), openId = findOpenId)` with `val findEntries = remember(state.items) { state.items.asReversed().filter { (it.kind == ThreadMessageKind.USER \|\| it.kind == ThreadMessageKind.ASSISTANT) && it.body.isNotEmpty() }.map { ConversationFindEntry(it.id, it.body) } }` (`uiScope` is the screen's `rememberCoroutineScope()`, line 101); the overflow item sets `findOpen = true; findOpenId++` | Nothing: reads only the loaded thread items |
| Dictation in the composer (RN `ThreadComposer.tsx:1152-1178`, `ComposerDictationControl.tsx:438-455`) | A3, `ui/features/thread/ThreadComposerComponents.kt`, `ThreadComposerBar` (line 183), beside the send button | `VoiceInputBar(viewModel = voiceViewModel, onSend = onSend, ownerKey = "thread:$threadId", isFocused = composerFocused)` with `voiceViewModel = viewModel(key = "voice:$threadId") { VoiceInputViewModel(transcriber = defaultVoiceTranscriber(), draft = draftBinding, onSend = onSend, label = threadTitle) }` | A3 implements `VoiceDraftBinding` (`capture()`/`commit(text, caret)`) over the thread draft. `defaultVoiceTranscriber()` is null on Android (RN `native/voiceTranscription.ts:3-12`), so after mounting the bar renders nothing, exactly as RN Android hides the mic |
| Edge dictation pill at the app root (RN `App.tsx:447-482`, `GlobalVoiceInputControl.tsx:33-72`) | A1, `ui/workspace/WorkspaceShell.kt`, around `GoatNavigationHost` (line 205) | `GlobalVoiceInputControl { GoatNavigationHost(navigator = navigator, modifier = modifier) { ... } }` | Nothing; it shows only while a dictation owned by an unfocused composer is active |
| Header overflow "Board" (RN `ThreadHeader.tsx:55-59`, `lib/threadBoardEntry`, `MobileBoardHost.tsx:24`) | A3, `ThreadDetailScreen.kt`, sibling of the feed | `if (boardOpen) ThreadBoardSheet(viewModel = boardViewModel, onDismiss = { boardOpen = false }, onOpenEvent = { seq -> /* scroll the feed to seq */ })` with `boardViewModel = viewModel(key = "board:$threadId") { ThreadBoardViewModel(client = <ThreadBoardClient>, boardId = <board id>, canWrite = <can operate thread>, threadId = threadId) }`; the menu item shows only while the thread's board is available | A `ThreadBoardClient` over the core client (board read, ack, post, plan): none on Android yet |
| Bot work "Board" handoff (RN `MobileBotWork.tsx:900`) | Bots lane (A2) bot work sheet | `ThreadBoardHandoff(viewModel = handoffViewModel, onBack = { board = null }, onOpenThread = { env, id -> navigator.navigate(GoatRoute.Thread(GoatThreadTarget.Existing(GoatThreadRef(env, id)))) })` with `ThreadBoardHandoffViewModel(client = <BoardHandoffClient>, environmentId, boardThreadId = routineThreadId, boardTitle = botName, threadId = workerThreadId, canOperate = canUpdate)` | A `BoardHandoffClient` (peek, join): none on Android yet |
| Computer-use strip above the composer (RN `ThreadDetailScreen.tsx:1460`, `MobileAutomationStrip.tsx:176-254`) | A3, `ThreadDetailScreen.kt`, above `ThreadComposerBar` (line 329) | `RemoteBrowserAutomationStrip(environmentId = envId, feed = <automation feed entries>, supportsStop = <host advertises computer-use stop>, viewModel = viewModel(key = "automation:$threadId") { AutomationStripViewModel(<ComputerUseStopClient>) }, threadId = threadId, machine = <remote machine or null>)` | The thread's automation feed and a `ComputerUseStopClient`: none on Android yet |
| Device preview from the header and work log (RN `ThreadDetailScreen.tsx:342-345`, `thread-inspector-preview.tsx:62`) | A3, `ThreadDetailScreen.kt` | `if (navigator.canOpen(GoatRouteName.ThreadDevicePreview)) navigator.navigate(GoatRoute.ThreadDevicePreview(GoatThreadRef(envId, threadId), deviceKey = key?.toRouteKey()))` | The route opens only once the shell passes a `DevicePreviewSource` (next row) |
| Browser preview from the header and work log (RN `ThreadDetailScreen.tsx:355-361`, `thread-work-log.tsx:1136`) | A3, `ThreadDetailScreen.kt` | `if (navigator.canOpen(GoatRouteName.ThreadBrowserPreview)) navigator.navigate(GoatRoute.ThreadBrowserPreview(GoatThreadRef(envId, threadId), tabId = tabId))` (`surface = RemoteBrowserSurface.DESKTOP` for the desktop live view) | As below |
| Route registration | A1, `WorkspaceShell.kt:186` | `registerWorkspaceDestinations(coreClient, draftStore, isPreviewDemoActive, remoteBrowserSource = <source>, devicePreviewSource = <source>) { selectedThreadId }` | A `RemoteBrowserSource` and `DevicePreviewSource` backed by a host transport: `GoatCoreClient` has none on Android yet |

## Verification

Filled in at READY.
