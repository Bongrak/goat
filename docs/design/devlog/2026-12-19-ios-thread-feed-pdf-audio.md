# iOS thread feed: PDF and audio open the Files lane's viewers

Lane S7, branch `goat2_nt_ios_s7_feed_pass9`, stacked on #6650 (`56a06914cce`) with `goat2_native_ios_trunk` merged after #6651
(`dce317f0cf0`, Files viewers PR 2). RN: `lib/markdownMedia.ts:26-36,71-120,187-205`, `thread-feed/useThreadFeedMarkdown.tsx:196-239`.

| Row | Native |
|---|---|
| P8A2-01 (P0) web PDF and audio | `ThreadFeedLinkTarget.web` sends PDF and audio to the media viewer; its page draws the Files lane's `FilePdfPreview(url:)` and `FileAudioPreview(url:onRetry:)`. Office and delimited documents (csv, tsv, doc(x), xls(x), ppt(x)) still have no native viewer in the feed and stay plain text in the app. |
| Workspace PDF and audio links | Open the same viewer through `loadWorkspaceMedia`; with no loader they stay text, never the file screen. A workspace Office document is a plain file in RN and opens the file screen, as before. |
| Embedded PDF, audio and video | A file row (glyph and name, RN `markdownFileEmbedLabel`) that opens the viewer alone; before, PDF and audio showed alt text and video tried to draw as an image. |
| P8A2-02 | Already in #6650: the menu's open action runs the tap routing; a PDF link now offers it. |
| #6650 review P2 (inert PDF had no menu in the selectable text) | Closed: PDF and audio links are live links now. |
| Demo client | Serves the Files lane's demo PDF and a one-second silent WAV for PDF and audio paths. |

Native look deviations: a standalone audio or video embed is a row that opens the player; RN plays it inline. The PDF page does not
swipe to close (it scrolls itself); Close does.

Tests updated: three earlier assertions expected PDF and audio to stay inert or show alt text (`ThreadMediaPass6Tests`,
`ThreadFeedPass7Tests`, `ThreadFeedPass8Tests`); they now expect the viewer.
