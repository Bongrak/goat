package si.goat.mobile.features

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import si.goat.mobile.core.CoreValueResult
import si.goat.mobile.core.DiffFileDetail
import si.goat.mobile.core.DiffFileStatus
import si.goat.mobile.core.DiffFileSummaryItem
import si.goat.mobile.core.DiffHunkItem
import si.goat.mobile.core.DiffLineItem
import si.goat.mobile.core.DiffLineKind
import si.goat.mobile.core.DiffScope
import si.goat.mobile.core.FileEntryKind
import si.goat.mobile.core.FileLineItem
import si.goat.mobile.core.FileLineSliceItem
import si.goat.mobile.core.FilePreviewMetaItem
import si.goat.mobile.core.FilePreviewResult
import si.goat.mobile.core.FileSearchMatchItem
import si.goat.mobile.core.FileTreeEntryItem
import si.goat.mobile.core.FilesSnapshot
import si.goat.mobile.core.GoatCoreClient
import si.goat.mobile.core.PrCheckConclusion
import si.goat.mobile.core.PrCheckRollupItem
import si.goat.mobile.core.PrCheckRollupState
import si.goat.mobile.core.PrCheckStatus
import si.goat.mobile.core.PrMergeableState
import si.goat.mobile.core.PrState
import si.goat.mobile.core.PreviewGoatCoreClient
import si.goat.mobile.core.TerminalMetadata
import si.goat.mobile.core.TerminalOutputLine
import si.goat.mobile.core.TerminalSessionItem
import si.goat.mobile.core.TerminalSnapshot
import si.goat.mobile.core.TerminalStatus
import si.goat.mobile.features.diffviewer.DiffViewerViewModel
import si.goat.mobile.features.diffviewer.DiffVirtualItem
import si.goat.mobile.features.diffviewer.buildDiffVirtualItems
import si.goat.mobile.features.diffviewer.computeDiffHunkRowWidthDp
import si.goat.mobile.features.filesbrowser.FilePreviewLoadState
import si.goat.mobile.features.filesbrowser.FilesBrowserLoadState
import si.goat.mobile.features.filesbrowser.FilesBrowserViewModel
import si.goat.mobile.features.pullrequests.PrFeedbackTone
import si.goat.mobile.features.pullrequests.PullRequestsViewModel
import si.goat.mobile.features.pullrequests.humanizeCheckLabel
import si.goat.mobile.features.pullrequests.humanizeMergeableLabel
import si.goat.mobile.features.pullrequests.humanizeRollupSummary
import si.goat.mobile.features.terminal.TerminalAnsiColor
import si.goat.mobile.features.terminal.TerminalAnsiParser
import si.goat.mobile.features.terminal.TerminalControlSequence
import si.goat.mobile.features.terminal.TerminalPalette
import si.goat.mobile.features.terminal.TerminalQuickKey
import si.goat.mobile.features.terminal.TerminalViewModel
import si.goat.mobile.features.terminal.terminalSessionStatusDotColor
import si.goat.mobile.ui.theme.GoatTokens
import java.io.File
import kotlin.math.max
import kotlin.math.min

/**
 * Wave 7E M4-A Developer Surfaces Quality & Audit-N3 regression suite covering:
 * - P0-1: Scoped TerminalPalette ANSI tokens & dark-surface divider (#2F2F2F)
 * - P0-2: WCAG >= 3:1 abnormal session dot contrast & PHIL-02 silent healthy state
 * - P0-3: ANSI SGR 256-color, truecolor, SGR 22 bold-off, 30/37/97, and \r line overwrites
 * - P0-4: Empty Enter (\r) at interactive prompts, FIFO quick-key serialization, Ctrl modifier
 * - P0-6: Real androidx.lifecycle.ViewModel retention for all 4 M4-A surfaces
 * - P0-7: DiffViewer hunk line virtualization & edge-to-edge shared row width
 * - P0-8: FilesBrowser two-way pagination & stale async generation guards
 * - P0-9: PullRequests feedback severity separation, imePadding, & humanized labels
 * - P1-1..P1-6: >= 12sp typography floor & token hygiene across all 4 packages
 */
@OptIn(ExperimentalCoroutinesApi::class)
class Wave7EM4ADevSurfacesQualityTest {

    // -------------------------------------------------------------------------
    // P0-3: ANSI SGR parser (256-color, truecolor, 22 bold-off, 30/37/97, \r)
    // -------------------------------------------------------------------------

    @Test
    fun ansiParserConsumes256ColorAndTruecolorWithoutLeakingParamCodesAsSgr() {
        // 38;5;31 must NOT be misinterpreted as SGR 31 (RED); it is xterm color index 31 (deep cyan-blue).
        val spans256 = TerminalAnsiParser.parse("\u001B[38;5;31mindexed\u001B[48;5;236m bg\u001B[0m plain")
        assertEquals("indexed bg plain", spans256.joinToString("") { it.text })
        assertEquals(TerminalAnsiColor.STANDARD, spans256[0].color)
        assertNotNull("expected 256-color foreground RGB", spans256[0].foregroundRgb)
        assertNull(spans256[0].backgroundRgb)
        assertNotNull("expected 256-color background RGB", spans256[1].backgroundRgb)
        assertNull("reset 0 must clear extended fg", spans256[2].foregroundRgb)
        assertNull("reset 0 must clear extended bg", spans256[2].backgroundRgb)

        // 38;2;0;1;32 must NOT trigger 0 (reset), 1 (bold), or 32 (GREEN) — it is RGB(0, 1, 32).
        val spansTrue = TerminalAnsiParser.parse("\u001B[38;2;0;1;32;48;2;10;20;30mrgb\u001B[39;49m end")
        assertEquals("rgb end", spansTrue.joinToString("") { it.text })
        assertFalse("38;2;0;1;32 must not set bold from g=1", spansTrue[0].isBold)
        assertEquals(TerminalAnsiColor.STANDARD, spansTrue[0].color)
        assertEquals(0x000120, spansTrue[0].foregroundRgb)
        assertEquals(0x0A141E, spansTrue[0].backgroundRgb)
        assertNull("39 must clear fgRgb", spansTrue[1].foregroundRgb)
        assertNull("49 must clear bgRgb", spansTrue[1].backgroundRgb)

        // Colon-separated subparameters (ITU T.416) must also parse cleanly.
        val colonSpans = TerminalAnsiParser.parse("\u001B[38:2::255:128:64mcolon\u001B[0m")
        assertEquals("colon", colonSpans.joinToString("") { it.text })
        assertEquals(0xFF8040, colonSpans[0].foregroundRgb)
    }

    @Test
    fun ansiParserHandlesBoldOff22AndStandard30_37_97Colors() {
        val spans = TerminalAnsiParser.parse(
            "\u001B[1;32mBOLD_GREEN\u001B[22m_PLAIN_GREEN\u001B[30m_BLK\u001B[37m_WHT\u001B[97m_BRWHT\u001B[0m",
        )
        assertEquals(5, spans.size)
        assertEquals("BOLD_GREEN", spans[0].text)
        assertTrue(spans[0].isBold)
        assertEquals(TerminalAnsiColor.GREEN, spans[0].color)

        assertEquals("_PLAIN_GREEN", spans[1].text)
        assertFalse("SGR 22 must disable bold", spans[1].isBold)
        assertEquals("SGR 22 must preserve active foreground color", TerminalAnsiColor.GREEN, spans[1].color)

        assertEquals("_BLK", spans[2].text)
        assertEquals(TerminalAnsiColor.BLACK, spans[2].color)

        assertEquals("_WHT", spans[3].text)
        assertEquals(TerminalAnsiColor.WHITE, spans[3].color)

        assertEquals("_BRWHT", spans[4].text)
        assertEquals(TerminalAnsiColor.BRIGHT_WHITE, spans[4].color)
    }

    @Test
    fun ansiParserHandlesCarriageReturnOverwritesAndEraseLine() {
        // Progress overwrite without erase: longer new text fully replaces old text.
        val progress = TerminalAnsiParser.parse("Downloading  10%\rDownloading 100%")
        assertEquals("Downloading 100%", progress.joinToString("") { it.text })
        assertFalse(progress.joinToString("") { it.text }.contains('\r'))

        // Carriage return + CSI K (erase to EOL) removes trailing chars from longer prior text.
        val erased = TerminalAnsiParser.parse("\u001B[33mCompiling crates...\u001B[0m\r\u001B[K\u001B[32mDone\u001B[0m")
        assertEquals("Done", erased.joinToString("") { it.text })
        assertEquals(TerminalAnsiColor.GREEN, erased.single().color)

        // Trailing CR does NOT erase the line; CRLF preserves newline.
        assertEquals("hello", TerminalAnsiParser.parse("hello\r").joinToString("") { it.text })
        assertEquals("a\nb", TerminalAnsiParser.parse("a\r\nb").joinToString("") { it.text })

        // Shorter overwrite without CSI K follows VT100 cell-overwrite semantics.
        assertEquals("XYcde", TerminalAnsiParser.parse("abcde\rXY").joinToString("") { it.text })
    }

    // -------------------------------------------------------------------------
    // P0-1 & P0-2: TerminalPalette dark divider & WCAG >= 3:1 tab dot contrast
    // -------------------------------------------------------------------------

    @Test
    fun terminalDividerIsDarkSurfaceTokenAndTabDotsObeyPhil02AndWcagContrast() {
        assertEquals(Color(0xFF2F2F2F), TerminalPalette.Divider)

        val themes = listOf(GoatTokens.LightColors, GoatTokens.DarkColors)
        for (colors in themes) {
            // PHIL-02: Healthy running / starting tabs must NOT render a status dot.
            for (selected in listOf(false, true)) {
                assertNull(
                    "RUNNING tab dot must be omitted (PHIL-02)",
                    terminalSessionStatusDotColor(TerminalStatus.RUNNING, selected, colors),
                )
                assertNull(
                    "STARTING tab dot must be omitted (PHIL-02)",
                    terminalSessionStatusDotColor(TerminalStatus.STARTING, selected, colors),
                )

                val tabBg = if (selected) colors.primary else colors.groupedCard
                val abnormalStatuses = listOf(
                    TerminalStatus.RECONNECTING,
                    TerminalStatus.ERROR,
                    TerminalStatus.CLOSED,
                    TerminalStatus.EXITED,
                )
                for (status in abnormalStatuses) {
                    val dot = terminalSessionStatusDotColor(status, selected, colors)
                    assertNotNull("Abnormal status $status must render a dot", dot)
                    val ratio = contrastRatio(dot!!, tabBg)
                    assertTrue(
                        "Expected >= 3.0:1 for $status (selected=$selected, dark=${colors.isDark}), got $ratio",
                        ratio >= 3.0,
                    )
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // P0-4 & P1-6: Empty Enter, FIFO quick keys, sticky Ctrl modifier
    // -------------------------------------------------------------------------

    @Test
    fun terminalAllowsEmptyEnterAndSerializesRapidQuickKeysInFifoOrder() = runTest(UnconfinedTestDispatcher()) {
        val sentPayloads = mutableListOf<String>()
        val gates = mutableListOf<CompletableDeferred<Unit>>()
        val baseClient = PreviewGoatCoreClient()
        val gatingClient = object : GoatCoreClient by baseClient {
            override suspend fun sendTerminalInput(
                sessionId: String,
                input: String,
            ): CoreValueResult<TerminalSessionItem> {
                sentPayloads.add(input)
                val gate = CompletableDeferred<Unit>()
                gates.add(gate)
                gate.await()
                return baseClient.sendTerminalInput(sessionId, input)
            }
        }

        val vm = TerminalViewModel(threadId = "thread-m3b", coreClient = gatingClient, scope = backgroundScope)
        vm.load()

        // Empty commandInput must submit carriage return (\r) for interactive prompts.
        assertEquals("", vm.uiState.value.commandInput)
        vm.submitCommand()
        // Rapidly enqueue quick keys while the first send is still in-flight!
        vm.sendQuickKey(TerminalQuickKey.ARROW_UP)
        vm.sendQuickKey(TerminalQuickKey.ARROW_UP)
        vm.sendQuickKey(TerminalQuickKey.TAB)
        vm.sendQuickKey(TerminalQuickKey.CTRL_C)

        // Only the first payload should be in-flight at a time (strict FIFO serialization).
        assertEquals(listOf("\r"), sentPayloads)
        assertTrue(vm.uiState.value.isSendingInput)

        // Release each gate in sequence and verify strict FIFO ordering.
        gates[0].complete(Unit)
        assertEquals(listOf("\r", "\u001B[A"), sentPayloads)

        gates[1].complete(Unit)
        assertEquals(listOf("\r", "\u001B[A", "\u001B[A"), sentPayloads)

        gates[2].complete(Unit)
        assertEquals(listOf("\r", "\u001B[A", "\u001B[A", "\t"), sentPayloads)

        gates[3].complete(Unit)
        assertEquals(listOf("\r", "\u001B[A", "\u001B[A", "\t", "\u0003"), sentPayloads)

        gates[4].complete(Unit)
        assertFalse(vm.uiState.value.isSendingInput)
    }

    @Test
    fun terminalStickyCtrlModifierEncodesControlCharactersAndDisarms() = runTest(UnconfinedTestDispatcher()) {
        assertEquals("\u0003", TerminalControlSequence.encodeCtrl('c'))
        assertEquals("\u0004", TerminalControlSequence.encodeCtrl('D'))
        assertEquals("\u000C", TerminalControlSequence.encodeCtrl('l'))
        assertEquals("\u001A", TerminalControlSequence.encodeCtrl('z'))
        assertNull(TerminalControlSequence.encodeCtrl('5'))

        val sent = mutableListOf<String>()
        val baseClient = PreviewGoatCoreClient()
        val spyClient = object : GoatCoreClient by baseClient {
            override suspend fun sendTerminalInput(
                sessionId: String,
                input: String,
            ): CoreValueResult<TerminalSessionItem> {
                sent.add(input)
                return baseClient.sendTerminalInput(sessionId, input)
            }
        }

        val vm = TerminalViewModel(threadId = "thread-m3b", coreClient = spyClient, scope = backgroundScope)
        vm.load()

        vm.toggleCtrlModifier()
        assertTrue(vm.uiState.value.ctrlModifierActive)

        // Typing 'd' while Ctrl is armed sends Ctrl+D (\u0004), clears input, and disarms Ctrl.
        vm.updateCommandInput("d")
        assertEquals(listOf("\u0004"), sent)
        assertEquals("", vm.uiState.value.commandInput)
        assertFalse(vm.uiState.value.ctrlModifierActive)
    }

    // -------------------------------------------------------------------------
    // P0-6: Real androidx.lifecycle.ViewModel + ViewModelStore retention
    // -------------------------------------------------------------------------

    @Test
    fun allFourDevSurfaceViewModelsExtendAndroidxViewModelAndSurviveStoreRequery() {
        val client = PreviewGoatCoreClient()
        val store = ViewModelStore()

        val diffProvider = ViewModelProvider(
            store,
            DiffViewerViewModel.factory(threadId = "t1", initialScope = DiffScope.WORKING_TREE, coreClient = client),
        )
        val diffVm1 = diffProvider[DiffViewerViewModel::class.java]
        val diffVm2 = diffProvider[DiffViewerViewModel::class.java]
        assertTrue(diffVm1 is ViewModel)
        assertSame("DiffViewerViewModel must be retained across config changes", diffVm1, diffVm2)
        diffVm1.updateSearchQuery("preserved-query")
        assertEquals("preserved-query", diffVm2.uiState.value.searchQuery)

        val filesProvider = ViewModelProvider(
            store,
            FilesBrowserViewModel.factory(threadId = "t1", coreClient = client),
        )
        val filesVm1 = filesProvider[FilesBrowserViewModel::class.java]
        val filesVm2 = filesProvider[FilesBrowserViewModel::class.java]
        assertTrue(filesVm1 is ViewModel)
        assertSame("FilesBrowserViewModel must be retained across config changes", filesVm1, filesVm2)

        val termProvider = ViewModelProvider(
            store,
            TerminalViewModel.factory(threadId = "t1", coreClient = client),
        )
        val termVm1 = termProvider[TerminalViewModel::class.java]
        val termVm2 = termProvider[TerminalViewModel::class.java]
        assertTrue(termVm1 is ViewModel)
        assertSame("TerminalViewModel must be retained across config changes", termVm1, termVm2)
        termVm1.updateCommandInput("cargo test")
        assertEquals("cargo test", termVm2.uiState.value.commandInput)

        val prProvider = ViewModelProvider(
            store,
            PullRequestsViewModel.factory(coreClient = client),
        )
        val prVm1 = prProvider[PullRequestsViewModel::class.java]
        val prVm2 = prProvider[PullRequestsViewModel::class.java]
        assertTrue(prVm1 is ViewModel)
        assertSame("PullRequestsViewModel must be retained across config changes", prVm1, prVm2)
        prVm1.updateReviewFeedbackDraft("retain draft")
        assertEquals("retain draft", prVm2.uiState.value.reviewFeedbackDraft)

        store.clear()
    }

    // -------------------------------------------------------------------------
    // P0-7: DiffViewer virtualization & edge-to-edge shared row width
    // -------------------------------------------------------------------------

    @Test
    fun diffVirtualItemsFlattenExpandedLinesAndComputeFullSharedRowWidth() {
        val lines = (1..250).map { idx ->
            DiffLineItem(
                id = "l-$idx",
                kind = if (idx % 2 == 0) DiffLineKind.ADDITION else DiffLineKind.DELETION,
                oldLine = if (idx % 2 == 1) idx else null,
                newLine = if (idx % 2 == 0) idx else null,
                content = if (idx == 42) "val veryLongIdentifier = " + "x".repeat(120) else "}",
            )
        }
        val hunk = DiffHunkItem(
            id = "h1",
            header = "@@ -1,125 +1,125 @@",
            oldStart = 1,
            oldCount = 125,
            newStart = 1,
            newCount = 125,
            lines = lines,
        )
        val detail = DiffFileDetail(
            summary = DiffFileSummaryItem(
                path = "src/Big.kt",
                status = DiffFileStatus.MODIFIED,
                additions = 125,
                deletions = 125,
            ),
            hunks = listOf(hunk),
        )

        val expanded = buildDiffVirtualItems(detail, collapsedHunkIds = emptySet(), commentsForHunk = { emptyList() })
        // 1 header + 250 individual virtualized line items
        assertEquals(251, expanded.size)
        assertTrue(expanded.first() is DiffVirtualItem.HunkHeader)
        assertEquals(250, expanded.count { it is DiffVirtualItem.CodeLine })

        val collapsed = buildDiffVirtualItems(detail, collapsedHunkIds = setOf("h1"), commentsForHunk = { emptyList() })
        assertEquals(1, collapsed.size)
        assertTrue(collapsed.single() is DiffVirtualItem.HunkHeader)

        // Short lines must still span at least viewportWidth (no stair-step ragged bars).
        assertEquals(360f, computeDiffHunkRowWidthDp(viewportWidthDp = 360f, maxCodeWidthDp = 40f, gutterAndPaddingDp = 100f))
        // Wide lines must expand shared row width beyond viewport so every line matches edge-to-edge.
        assertEquals(720f, computeDiffHunkRowWidthDp(viewportWidthDp = 360f, maxCodeWidthDp = 620f, gutterAndPaddingDp = 100f))
    }

    // -------------------------------------------------------------------------
    // P0-8: FilesBrowser two-way pagination & stale async response guards
    // -------------------------------------------------------------------------

    @Test
    fun filesBrowserSupportsBidirectionalPaginationAndDropsStaleAsyncResponses() =
        runTest(UnconfinedTestDispatcher()) {
            val totalLines = 500
            val baseClient = PreviewGoatCoreClient()
            val dirGateA = CompletableDeferred<CoreValueResult<FilesSnapshot>>()
            val dirGateB = CompletableDeferred<CoreValueResult<FilesSnapshot>>()
            val previewGateOld = CompletableDeferred<CoreValueResult<FilePreviewResult>>()
            val searchGateOld = CompletableDeferred<CoreValueResult<List<FileSearchMatchItem>>>()
            var slowPreviewEnabled = false
            var slowSearchEnabled = false

            val fakeClient = object : GoatCoreClient by baseClient {
                override suspend fun setDirectoryExpanded(
                    threadId: String?,
                    path: String,
                    expanded: Boolean,
                ): CoreValueResult<FilesSnapshot> = when (path) {
                    "dir-a" -> dirGateA.await()
                    "dir-b" -> dirGateB.await()
                    else -> baseClient.setDirectoryExpanded(threadId, path, expanded)
                }

                override suspend fun loadFilePreview(
                    threadId: String?,
                    path: String,
                    startLine: Int,
                    endLine: Int,
                ): CoreValueResult<FilePreviewResult> {
                    if (slowPreviewEnabled && path == "slow.kt") {
                        return previewGateOld.await()
                    }
                    val actualEnd = minOf(totalLines, endLine)
                    val sliceLines = (startLine..actualEnd).map { FileLineItem(it, "line $it") }
                    return CoreValueResult.Success(
                        FilePreviewResult(
                            meta = FilePreviewMetaItem(
                                path = path,
                                totalBytes = 16_000L,
                                totalLines = totalLines,
                                isBinary = false,
                                truncated = true,
                            ),
                            slice = FileLineSliceItem(
                                path = path,
                                startLine = startLine,
                                endLine = actualEnd,
                                totalLines = totalLines,
                                isBinary = false,
                                hasMore = actualEnd < totalLines,
                                lines = sliceLines,
                            ),
                            syntaxHint = "kotlin",
                        ),
                    )
                }

                override suspend fun searchFiles(
                    threadId: String?,
                    query: String,
                    limit: Int,
                ): CoreValueResult<List<FileSearchMatchItem>> {
                    if (slowSearchEnabled && query == "stale") {
                        return searchGateOld.await()
                    }
                    return baseClient.searchFiles(threadId, query, limit)
                }
            }

            val vm = FilesBrowserViewModel(threadId = "t1", coreClient = fakeClient, scope = backgroundScope)

            // Two-way pagination: page 1 (1..200) -> page 2 (201..400) -> back to page 1 (1..200).
            vm.openFilePreview("big.kt")
            val page1 = (vm.uiState.value.previewState as FilePreviewLoadState.Loaded).result.slice!!
            assertEquals(1, page1.startLine)
            assertEquals(200, page1.endLine)
            assertTrue(page1.hasMore)

            vm.loadNextPreviewPage()
            val page2 = (vm.uiState.value.previewState as FilePreviewLoadState.Loaded).result.slice!!
            assertEquals(201, page2.startLine)
            assertEquals(400, page2.endLine)
            assertTrue(page2.hasMore)

            vm.loadPreviousPreviewPage()
            val backToPage1 = (vm.uiState.value.previewState as FilePreviewLoadState.Loaded).result.slice!!
            assertEquals(1, backToPage1.startLine)
            assertEquals(200, backToPage1.endLine)

            // Stale navigateToDirectory response (dir-a resolving AFTER dir-b) must be dropped.
            vm.navigateToDirectory("dir-a")
            vm.navigateToDirectory("dir-b")
            val snapB = FilesSnapshot(
                revision = 2L,
                cachedDirectoryCount = 1,
                cachedPreviewCount = 0,
                visibleEntries = listOf(FileTreeEntryItem("dir-b/b.kt", "b.kt", FileEntryKind.FILE, depth = 1)),
            )
            val snapA = FilesSnapshot(
                revision = 1L,
                cachedDirectoryCount = 1,
                cachedPreviewCount = 0,
                visibleEntries = listOf(FileTreeEntryItem("dir-a/a.kt", "a.kt", FileEntryKind.FILE, depth = 1)),
            )
            dirGateB.complete(CoreValueResult.Success(snapB))
            dirGateA.complete(CoreValueResult.Success(snapA))
            assertEquals("dir-b", vm.uiState.value.currentDirectoryPath)
            assertEquals(snapB, (vm.uiState.value.treeState as FilesBrowserLoadState.Loaded).snapshot)

            // Stale preview resolving AFTER closePreview() must NOT resurrect the preview.
            slowPreviewEnabled = true
            vm.openFilePreview("slow.kt")
            vm.closePreview()
            previewGateOld.complete(
                CoreValueResult.Success(
                    FilePreviewResult(
                        meta = FilePreviewMetaItem("slow.kt", 10, 1, false, false),
                        slice = FileLineSliceItem("slow.kt", 1, 1, 1, false, false, listOf(FileLineItem(1, "x"))),
                    ),
                ),
            )
            assertNull(vm.uiState.value.selectedFilePath)
            assertEquals(FilePreviewLoadState.Idle, vm.uiState.value.previewState)

            // Stale search resolving AFTER clearing query must NOT populate searchResults.
            slowSearchEnabled = true
            vm.updateSearchQuery("stale")
            vm.updateSearchQuery("")
            searchGateOld.complete(
                CoreValueResult.Success(
                    listOf(FileSearchMatchItem("stale.kt", "stale.kt", FileEntryKind.FILE, 100)),
                ),
            )
            assertFalse(vm.uiState.value.isSearchActive)
            assertTrue(vm.uiState.value.searchResults.isEmpty())
        }

    // -------------------------------------------------------------------------
    // P0-9: PullRequests feedback severity & humanized labels
    // -------------------------------------------------------------------------

    @Test
    fun pullRequestsSeparatesSuccessWarningDangerFeedbackAndHumanizesLabels() =
        runTest(UnconfinedTestDispatcher()) {
            val client = PreviewGoatCoreClient()
            val vm = PullRequestsViewModel(coreClient = client, scope = backgroundScope)
            vm.load()

            // Watch toggle is informational success, never an amber warning.
            vm.toggleWatch("pr-6436", currentlyWatched = false)
            assertEquals(PrFeedbackTone.INFO, vm.uiState.value.actionMessageTone)

            // Empty request-changes feedback is a user validation warning.
            vm.openDetail("pr-6436")
            vm.updateReviewFeedbackDraft("   ")
            vm.requestChangesConfirmation()
            assertEquals(PrFeedbackTone.WARNING, vm.uiState.value.actionMessageTone)

            // Successful merge update is INFO (not amber warning).
            vm.requestMergeConfirmation()
            vm.confirmPendingAction()
            assertEquals(PrFeedbackTone.INFO, vm.uiState.value.actionMessageTone)

            // Failing backend call is DANGER.
            vm.toggleWatch("non-existent-pr", currentlyWatched = false)
            assertEquals(PrFeedbackTone.DANGER, vm.uiState.value.actionMessageTone)

            // Humanized check & state labels.
            assertEquals("Queued", humanizeCheckLabel(PrCheckStatus.QUEUED, PrCheckConclusion.PENDING))
            assertEquals("In progress", humanizeCheckLabel(PrCheckStatus.IN_PROGRESS, PrCheckConclusion.PENDING))
            assertEquals("Passed", humanizeCheckLabel(PrCheckStatus.COMPLETED, PrCheckConclusion.SUCCESS))
            assertEquals("Failed", humanizeCheckLabel(PrCheckStatus.COMPLETED, PrCheckConclusion.FAILURE))
            assertEquals("Timed out", humanizeCheckLabel(PrCheckStatus.COMPLETED, PrCheckConclusion.TIMED_OUT))

            // Merged/closed PRs never show "Checking mergeability" noise.
            assertNull(humanizeMergeableLabel(PrState.MERGED, PrMergeableState.UNKNOWN))
            assertNull(humanizeMergeableLabel(PrState.CLOSED, PrMergeableState.UNKNOWN))
            assertEquals("Has conflicts", humanizeMergeableLabel(PrState.OPEN, PrMergeableState.CONFLICTING))

            assertEquals(
                "No checks",
                humanizeRollupSummary(PrCheckRollupItem(PrCheckRollupState.EMPTY, 0, 0, 0, 0)),
            )
            assertEquals(
                "All 4 passed",
                humanizeRollupSummary(PrCheckRollupItem(PrCheckRollupState.PASSING, 4, 4, 0, 0)),
            )
            assertEquals(
                "1 of 4 failed",
                humanizeRollupSummary(PrCheckRollupItem(PrCheckRollupState.FAILING, 4, 3, 1, 0)),
            )
        }

    // -------------------------------------------------------------------------
    // P1: Static source hygiene (no 11sp / labelSmall, imePadding, Ascii IME)
    // -------------------------------------------------------------------------

    @Test
    fun m4aFeatureSourcesEnforce12spFloorImePaddingAndTerminalKeyboardOptions() {
        val root = m4aFeaturesRoot()
        val packages = listOf("diffviewer", "filesbrowser", "terminal", "pullrequests")
        val subFloorSpRegex = Regex("""\b([0-9]|10|11)\.sp\b""")

        for (pkg in packages) {
            val dir = File(root, pkg)
            assertTrue("Expected directory $dir", dir.isDirectory)
            val files = dir.listFiles { f -> f.isFile && f.extension == "kt" }?.toList().orEmpty()
            assertTrue("Expected Kotlin files in $pkg", files.isNotEmpty())
            for (file in files) {
                val text = file.readText()
                if (text.contains("labelSmall")) {
                    fail("${file.name} uses MaterialTheme.typography.labelSmall (11.sp sub-floor); use labelMedium (>= 12.sp)")
                }
                if (subFloorSpRegex.containsMatchIn(text)) {
                    fail("${file.name} uses sub-12sp typography literal")
                }
            }
        }

        val prComponents = File(root, "pullrequests/PullRequestsComponents.kt").readText()
        assertTrue(
            "PrDetailOverlayScreen must apply imePadding() so soft keyboard never obscures review composer",
            prComponents.contains("imePadding()"),
        )

        val terminalScreen = File(root, "terminal/TerminalScreen.kt").readText()
        assertTrue("Terminal input must use KeyboardType.Ascii", terminalScreen.contains("KeyboardType.Ascii"))
        assertTrue("Terminal input must disable autoCorrect", terminalScreen.contains("autoCorrectEnabled = false"))
        assertTrue("Terminal input must set ImeAction.Send", terminalScreen.contains("ImeAction.Send"))
        assertTrue("Terminal input must wire KeyboardActions", terminalScreen.contains("onSend"))
    }

    private fun contrastRatio(a: Color, b: Color): Double {
        val l1 = a.luminance().toDouble()
        val l2 = b.luminance().toDouble()
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    private fun m4aFeaturesRoot(): File {
        val candidates = listOf(
            File("src/main/java/si/goat/mobile/features"),
            File("app/src/main/java/si/goat/mobile/features"),
            File("apps/mobile-android/app/src/main/java/si/goat/mobile/features"),
        )
        return candidates.firstOrNull { it.isDirectory }
            ?: error("M4-A features directory not found from ${File(".").absolutePath}")
    }
}
