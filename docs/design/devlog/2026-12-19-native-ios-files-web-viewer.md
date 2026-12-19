# Native iOS Files web viewer

Base: `8abd63afe4fe81272b318d78b9140a05358dd6ab` (`origin/goat2_nt_ios_s6c_files_viewers`). The assigned slice ports Files preview classification, navigation policy, asset resolution and web/PDF presentation from RN.

## Progress

- Classification follows `apps/mobile/src/features/files/ThreadFilesRouteScreen.tsx:108-118,568-592,948`, `packages/goat2-client/src/shared/filePreview.ts` and `mediaPreview.ts`; this is not complete until the screen renders each classified kind correctly.
- Initial `swift test --filter FilesPresentationTests/testDefaultModesAndSwitch` ran 1 test with 6 failures; after classification it ran 1 test with 0 failures.
- Initial navigation/menu run (`swift test --filter 'FileNavigationPolicyTests|FilesPresentationTests/testMenuModeActionsMatchPreviewableKinds'`) ran 2 tests with 8 failures: two traversal decisions and six missing mode actions. Fixes are pending a fresh run.
- Asset-state and WebKit tests are in progress. The initial asset test did not compile because `FileAssetState` was missing; its behavior and the integration remain unverified.

NOT RUN: Full Swift suite, warnings-as-errors build, discipline check, simulator WebKit tests and Light/Dark renders. Runtime redirect test requires an HTTP endpoint. Live host integration belongs to the FFI owners.

## Later checks

- Focused `swift test --filter 'FileAssetStateTests|FileNavigationPolicyTests|FilePdfPreviewTests|FilesPresentationTests'`: 19 tests, 0 failures before fixture additions. Traversal and menu tests changed from red to green.
- `swift test --filter FileAssetStateTests/testPreviewClientProvidesHTMLAndPDFFixtures`: 1 test, 1 failure before adding fixtures. Subsequent asset/PDF/configuration run: asset 3 tests and PDF 2 tests passed; configuration 1 test failed with 2 assertions because macOS WebKit did not expose either requested preference key. Simulator behavior remains unverified.
- The first WebKit build warned that the navigation-delegate signature did not match; it was changed to the actor/sendable signature. Runtime dispatch still requires simulator evidence.

## Simulator and visual checks

- `xcodebuild test` for `FileNavigationPolicyTests`, `FileWebPreviewTests` and `FileViewerSnapshotTests`: 7 tests, 0 failures. WKWebView was nonpersistent; automatic windows and its two private file-access defaults were false. The defaults are exposed as `_allowFileAccessFromFileURLs` on `WKPreferences` and `_allowUniversalAccessFromFileURLs` on `WKWebViewConfiguration` on the tested iOS runtime.
- Real WKWebView blocked a same-host non-asset path and sent a cross-origin HTTPS navigation to the external handler; no external handoff occurred while the fixture included a cross-origin frame and an HTTP image. A synthetic new-window `WKNavigationAction` exercised `createWebViewWith`, returned nil and routed the external URL. A scripted `_blank` click without a user gesture did not yield a handoff; an actual user tap remains unverified. Process-termination state was tested by invoking the delegate callback.
- Six opt-in headless captures were inspected: Light and Dark HTML show the example document and mode control; PDF shows the generated page; preview error shows the centered message and retry. The first capture approach produced black images and was replaced; the snapshot test now rejects blank images.
- `swift build --build-tests -Xswiftc -warnings-as-errors`: exit 0.

NOT RUN: server redirect runtime test (no HTTP endpoint); live-host integration (FFI owner); a real user tap on a `_blank` link.

## Package gates

- `swift test`: 1,322 tests, 0 failures, 29 skipped. Skips were opt-in evidence snapshots and UIKit/iOS-only tests; the six viewer images were exercised separately on iOS.
- `swift build --build-tests -Xswiftc -warnings-as-errors`: exit 0 after the test changes.
- `node scripts/check-discipline.ts origin/goat2_native_ios_trunk HEAD`: 0 findings at `bb4151731e`.
- After readiness polling changed, the simulator snapshot test ran 1 test with 0 failures; all six images were inspected. The HTML capture composites the actual rendered WebKit layer and checks the document area for visible ink. The earlier seven-test simulator run covered the unchanged navigation and WebKit suites.
