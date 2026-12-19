# Native iOS Threads: row VoiceOver label, status and unread (P11O-08)

Lane S3, branch `goat2_nt_ios_s3f_threads_row_a11y`, stacked on #6681 (`048d838d74`), merged with the trunk at 77003e5681 after #6681 landed.

## Rows

| Row | Red | Fix | RN source |
|---|---|---|---|
| Row label, Waiting status and ready-only unread | dd9b54b006 | 8a9e55fe03 | thread-list-v2-label.ts:6-21, thread-list-v2-items.tsx:481-486,538-555 |
| Remote Read swipe and Mark as read need a ready row | cfb334d3e7 | 9c3096c6d3 | thread-list-v2-items.tsx:601,1373-1390 |

Commit 6fac847f5c only moves the existing label into `ThreadRowVoiceOver` so the red tests can read it.

- RN's label is the title, the status word (Woke, the status word, Waiting, Working or Unread), the time, the
  provider name, "messages queued to send", title regeneration and the worktree. It names neither the project, the
  machine nor Pinned, so the native label no longer does.
- A row the host calls ready while the lifecycle reports waiting shows and speaks Waiting, as RN's
  `resolveThreadListRowStatus` does.
- Unread (the bold title and the spoken Unread) and Woke hold only on a ready row.
- One older expectation changed: a running remote row with unread messages no longer offers Mark as read
  (`ThreadsRowActionsTests.testRemoteMenuForwardsOnlyWithTheHostCapability`), because RN's `isUnread` needs status
  ready.

Not ported: RN's provider name (only an unofficial ACP registry instance, `modelOptions.ts:23-34`), title
regeneration and the worktree part need fields `ThreadSummary` does not carry (provider instance, `titleRegeneration`,
`worktreePath`). The visible Woke label with its dismiss action and the queued-message icon remain a follow-up.

## Verification

- `swift test -j 4` (package, macOS host, merged head): 2028 XCTest tests, 48 skipped, 0 failures; 347 Swift Testing tests passed.
- `swift build -Xswiftc -warnings-as-errors`: Build complete.
- `node scripts/check-discipline.ts origin/goat2_native_ios_trunk HEAD`: 0 findings.
- NOT RUN: VoiceOver on a device; interactive simulator capture through Phone Use (`device_access_disabled`).
