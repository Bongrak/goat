# Native iOS Threads tab: row meta line and pager budget scope (s3e)

Branch `goat2_nt_ios_s3e_threads_row_meta`, stacked on #6671 (`goat2_nt_ios_s3d_threads_pass9` at 5f21957922).

## Rows (red commit, then fix commit)

| row | red | fix | RN source |
|---|---|---|---|
| PR badge at the trailing edge of the meta line | 1efadb62bb | e3f0a6842b | `thread-list-v2-items.tsx:987-1262` |
| Project change asks for the base page (review P2 on #6671) | 010382b8d3 | 9d75e92f87 | `useRustShellQueries.ts:338-359` |

## Notes

- The keeper's walk on GOAT Dev iPhone (trunk be027a7443) tapped the middle of the Keychain row and opened the pull
  request: the badge followed a short origin inline, and RN's 10 pt touch target covered the row's centre. The
  origin now takes the flexible leading space, then the badge, then the machine label, as RN lays the meta line
  out; the touch target is unchanged.
- The machine label is always shown; RN shows the environment label only when two or more environments exist.
- The UUID-shaped project title stays unprinted on the row (review P3 on #6671), under the never-print-an-id rule.

## Verification

- `swift test` (package, macOS host): 1712 tests, 38 skipped, 0 failures.
- NOT RUN: interactive simulator capture through Phone Use (`device_access_disabled`); a run against a live host.
