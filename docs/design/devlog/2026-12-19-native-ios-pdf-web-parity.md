# Native iOS PDF and web preview parity

## Goal and baseline

Parity rows O1-6651-05, -06 and -11, based on `b7a67265f1a0c9361442963a2c40d27ab77acae3`.
On `origin/goat2`, `apps/mobile/src/components/PdfPreview.tsx:33-64,71-104` gates PDF
navigation and specifies loading and failure copy without a retry button;
`apps/mobile/src/features/files/WorkspaceFileWebPreview.tsx:135-151` retains the web view;
`apps/mobile/src/features/files/ThreadFilesRouteScreen.tsx:826-840` opens the PDF viewer.

## Evidence and open work

- Before O1-6651-06, `swift test --filter FilePdfPreviewTests.testPDFViewInstallsLinkDelegate`
  ran one test and failed because the PDF view had no delegate.
- After installing the delegate, `swift test --filter FilePdfPreviewTests` ran three tests with
  zero failures. A concurrency warning observed in that run was subsequently addressed;
  `swift build --build-tests -Xswiftc -warnings-as-errors` then passed.
- NOT RUN: iOS simulator tests: the shared simulator lock was already held.
- Before O1-6651-11, `swift test --filter FileWebPreviewTests.testLinkedPDFKeepsWebViewMounted`
  ran one test and failed because the original web view was unmounted. After the change, the
  same test ran once with zero failures.
- O1-6651-05 remains open.
