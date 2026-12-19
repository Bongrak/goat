package si.goat.mobile

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import org.junit.Assume
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import android.view.View
import android.view.WindowManager
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import si.goat.mobile.features.agentawareness.PullRequestCandidate
import si.goat.mobile.features.agentawareness.ComposerTriggerMenu
import si.goat.mobile.features.agentawareness.SubagentFloatingCapsule
import si.goat.mobile.features.cloudprojects.ApprovalKeyBindResult
import si.goat.mobile.features.cloudprojects.ApprovalSigningException
import si.goat.mobile.features.cloudprojects.CloudWorkspacesScreen
import si.goat.mobile.features.cloudprojects.IncomingShareSheet
import si.goat.mobile.features.cloudprojects.PreviewCloudProjectsRepository
import si.goat.mobile.features.cloudprojects.ProjectsManagerScreen
import si.goat.mobile.features.cloudprojects.QrApprovalSheet
import si.goat.mobile.features.reviewdecisions.DecisionEnvironment
import si.goat.mobile.features.reviewdecisions.DecisionHistoryScreen
import si.goat.mobile.features.reviewdecisions.PRInlineReviewScreen
import si.goat.mobile.features.reviewdecisions.PreviewReviewDecisionsRepository
import si.goat.mobile.ui.theme.GoatNativeTheme
import si.goat.mobile.ui.theme.GoatTheme
import java.time.Duration
import si.goat.mobile.features.agentawareness.AgentAwarenessRepository
import si.goat.mobile.features.agentawareness.AgentAwarenessViewModel
import si.goat.mobile.features.agentawareness.BackgroundTask
import si.goat.mobile.features.agentawareness.CapsuleStopKind
import si.goat.mobile.features.agentawareness.CapsuleStopPolicy
import si.goat.mobile.features.agentawareness.ComposerTriggerAction
import si.goat.mobile.features.agentawareness.ComposerTriggerDetector
import si.goat.mobile.features.agentawareness.ComposerTriggerKind
import si.goat.mobile.features.agentawareness.ComposerTriggerMenuLogic
import si.goat.mobile.features.agentawareness.MentionKind
import si.goat.mobile.features.agentawareness.MentionQuery
import si.goat.mobile.features.agentawareness.ProviderSlashCommand
import si.goat.mobile.features.agentawareness.RunStopState
import si.goat.mobile.features.agentawareness.SlashCommandContext
import si.goat.mobile.features.agentawareness.StopOutcome
import si.goat.mobile.features.agentawareness.SubagentEntry
import si.goat.mobile.features.agentawareness.SubagentRoster
import si.goat.mobile.features.agentawareness.SubagentStatus
import si.goat.mobile.features.agentawareness.TriggerCandidate
import si.goat.mobile.features.agentawareness.TurnRun
import si.goat.mobile.features.cloudprojects.ApprovalSigner
import si.goat.mobile.features.cloudprojects.BindApprovalKeyRequest
import si.goat.mobile.features.cloudprojects.MeshApprovalRequest
import si.goat.mobile.features.cloudprojects.TempWebApprovalRequest
import si.goat.mobile.features.cloudprojects.ApprovalSignerStatus
import si.goat.mobile.features.cloudprojects.ApproveQrClassification
import si.goat.mobile.features.cloudprojects.ApproveQrParser
import si.goat.mobile.features.cloudprojects.ApproveQrPayload
import si.goat.mobile.features.cloudprojects.BrowserFlowState
import si.goat.mobile.features.cloudprojects.CloudAccount
import si.goat.mobile.features.cloudprojects.CloudAccountFormat
import si.goat.mobile.features.cloudprojects.CloudAccountSnapshot
import si.goat.mobile.features.cloudprojects.CloudAccountStatus
import si.goat.mobile.features.cloudprojects.CloudAndProjectsViewModel
import si.goat.mobile.features.cloudprojects.CloudMachine
import si.goat.mobile.features.cloudprojects.CloudProjectsRepository
import si.goat.mobile.features.cloudprojects.CloudRoomState
import si.goat.mobile.features.cloudprojects.CloudRunActionKind
import si.goat.mobile.features.cloudprojects.CloudRunCard
import si.goat.mobile.features.cloudprojects.CloudRunPhase
import si.goat.mobile.features.cloudprojects.CloudRunPresenter
import si.goat.mobile.features.cloudprojects.CloudRunStage
import si.goat.mobile.features.cloudprojects.CloudRunStageStatus
import si.goat.mobile.features.cloudprojects.IncomingShareDraft
import si.goat.mobile.features.cloudprojects.IncomingShareModel
import si.goat.mobile.features.cloudprojects.ProjectCheckout
import si.goat.mobile.features.cloudprojects.ProjectGroup
import si.goat.mobile.features.cloudprojects.ProjectRemovalPlanner
import si.goat.mobile.features.cloudprojects.ProjectRemovalTarget
import si.goat.mobile.features.cloudprojects.CheckoutKey
import si.goat.mobile.features.cloudprojects.ProjectThreadRef
import si.goat.mobile.features.cloudprojects.QrApprovalPhase
import si.goat.mobile.features.cloudprojects.QrHostOption
import si.goat.mobile.features.cloudprojects.QrVerification
import si.goat.mobile.features.cloudprojects.SigningProtection
import si.goat.mobile.features.cloudprojects.UnavailableApprovalSigner
import si.goat.mobile.features.reviewdecisions.DecisionHistoryFormat
import si.goat.mobile.features.reviewdecisions.DecisionHistoryPage
import si.goat.mobile.features.reviewdecisions.DecisionHistoryQuery
import si.goat.mobile.features.reviewdecisions.DecisionOption
import si.goat.mobile.features.reviewdecisions.DecisionRecord
import si.goat.mobile.features.reviewdecisions.DecisionStatus
import si.goat.mobile.features.reviewdecisions.LinkedDraftAction
import si.goat.mobile.features.reviewdecisions.PromptLinkParse
import si.goat.mobile.features.reviewdecisions.PromptLinksResolver
import si.goat.mobile.features.reviewdecisions.ReviewAndDecisionsViewModel
import si.goat.mobile.features.reviewdecisions.ReviewChange
import si.goat.mobile.features.reviewdecisions.ReviewCommentFormat
import si.goat.mobile.features.reviewdecisions.ReviewCommentTarget
import si.goat.mobile.features.reviewdecisions.ReviewDecisionsRepository
import si.goat.mobile.features.reviewdecisions.ReviewDiffParser
import si.goat.mobile.features.reviewdecisions.ReviewFilePreview
import si.goat.mobile.features.reviewdecisions.ReviewPreviewPolicy
import si.goat.mobile.features.reviewdecisions.ReviewRow
import si.goat.mobile.features.reviewdecisions.ReviewSuppressReason
import si.goat.mobile.features.reviewdecisions.ReviewWordDiff
import java.io.File
import java.security.MessageDigest
import java.util.Base64

/**
 * Wave 12G-Android: 1:1 React Native parity for agent awareness (subagent capsule + composer triggers),
 * PR inline hunk review + decision history + prompt links, and the cloud account/run cards, project removal,
 * QR approval and incoming share inbox. RN anchors are cited per test; the plan lives in
 * devlog/_plan/261219_wave12g_android_awareness_review_cloud.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class Wave12GAgentReviewCloudTest {

    @Before
    fun setUpMain() {
        Dispatchers.setMain(UnconfinedTestDispatcher())
    }

    @After
    fun tearDownMain() {
        Dispatchers.resetMain()
    }

    // ---------------------------------------------------------------------------------------------
    // 1. Agent awareness (threadSubagents.ts, floating-working-status.ts, composerTriggerParity.ts)
    // ---------------------------------------------------------------------------------------------

    private fun agent(
        id: String,
        runId: String?,
        status: SubagentStatus,
        startedAt: Long? = null,
        updatedAt: Long = 0,
        workflow: String? = null,
    ) = SubagentEntry(id = id, label = id, runId = runId, status = status, startedAtMs = startedAt, updatedAtMs = updatedAt, workflow = workflow)

    @Test
    fun pillShowsLiveOverRosterWhileWorkingThenSettledDoneWithSingularPlural() {
        val runs = listOf(TurnRun(id = "r1", ordinal = 1, startedAtMs = 10, active = true))
        val one = SubagentRoster.derive(runs, listOf(agent("a", "r1", SubagentStatus.RUNNING, startedAt = 11)))
        assertEquals("1/1", SubagentRoster.pillSegment(one)?.label)
        assertEquals("1 of 1 agent working", SubagentRoster.pillSegment(one)?.accessibilityLabel)

        val three = SubagentRoster.derive(
            runs,
            listOf(
                agent("a", "r1", SubagentStatus.RUNNING, startedAt = 11),
                agent("b", "r1", SubagentStatus.COMPLETED, startedAt = 12),
                agent("c", "r1", SubagentStatus.WAITING, startedAt = 13),
            ),
        )!!
        assertEquals(2, three.liveCount)
        assertEquals(1, three.settledCount)
        assertEquals("2/3", SubagentRoster.pillSegment(three)?.label)
        assertEquals("2 of 3 agents working", SubagentRoster.pillSegment(three)?.accessibilityLabel)

        // idle counts in the denominator, never in the done count
        val settled = SubagentRoster.derive(
            listOf(TurnRun(id = "r1", ordinal = 1, startedAtMs = 10)),
            listOf(
                agent("a", "r1", SubagentStatus.COMPLETED, startedAt = 11),
                agent("b", "r1", SubagentStatus.IDLE, startedAt = 12),
            ),
        )
        assertEquals("1 done", SubagentRoster.pillSegment(settled)?.label)
        assertEquals("1 agent done", SubagentRoster.pillSegment(settled)?.accessibilityLabel)
    }

    @Test
    fun rosterDropsRolledBackRunsOrdersByStartAndLaterAgentlessTurnHidesPill() {
        val runs = listOf(
            TurnRun(id = "r1", ordinal = 1, startedAtMs = 10),
            TurnRun(id = "r2", ordinal = 2, startedAtMs = 20, rolledBack = true),
        )
        val turn = SubagentRoster.derive(
            runs,
            listOf(
                agent("z", "r1", SubagentStatus.COMPLETED, startedAt = 15),
                agent("y", "r1", SubagentStatus.FAILED, startedAt = 12),
                agent("x", "r2", SubagentStatus.RUNNING, startedAt = 21),
            ),
        )!!
        assertEquals(listOf("y", "z"), turn.subagents.map { it.id })
        assertEquals("2 done", SubagentRoster.pillSegment(turn)?.label)

        val later = listOf(TurnRun(id = "r1", ordinal = 1, startedAtMs = 10), TurnRun(id = "r3", ordinal = 3, startedAtMs = 30))
        val stale = SubagentRoster.derive(later, listOf(agent("z", "r1", SubagentStatus.COMPLETED, startedAt = 15, updatedAt = 16)))
        assertNull(SubagentRoster.pillSegment(stale))
        val workflow = SubagentRoster.derive(
            later,
            listOf(agent("w", "r1", SubagentStatus.COMPLETED, startedAt = 15, updatedAt = 16, workflow = "wf")),
        )
        assertEquals("1 done", SubagentRoster.pillSegment(workflow)?.label)
        assertNull(SubagentRoster.derive(later, emptyList()))
    }

    @Test
    fun capsuleStatusPrecedenceStopAndForceStopRules() {
        // healthy working turn: "Working …" label and no Stop on the capsule
        assertNull(CapsuleStopPolicy.resolve(runStop = null, background = emptyList(), stopping = false, canOperate = true, working = true))
        assertEquals("Working 12s", CapsuleStopPolicy.statusLabel(null, emptyList(), workingStartedAtMs = 0, nowMs = 12_999))
        assertEquals("Working 3m 04s", CapsuleStopPolicy.workingLabel(0, 184_000))
        assertEquals("Working 0s", CapsuleStopPolicy.workingLabel(5_000, 1_000))
        assertEquals("Working 1h 1m 0s", CapsuleStopPolicy.workingLabel(0, 3_660_000))

        val tasks = listOf(
            BackgroundTask(id = "t1", label = "lint", kind = "subagent", childThreadId = "c1"),
            BackgroundTask(id = "t2", label = "test", kind = "subagent", childThreadId = "c2"),
            BackgroundTask(id = "t3", label = "watch", kind = "command", childThreadId = null),
        )
        // background work does not preempt a working turn
        assertNull(CapsuleStopPolicy.resolve(null, tasks, stopping = false, canOperate = true, working = true))
        assertEquals("Working 1s", CapsuleStopPolicy.statusLabel(null, tasks, workingStartedAtMs = 0, nowMs = 1_000))

        val stop = CapsuleStopPolicy.resolve(null, tasks, stopping = false, canOperate = true)!!
        assertEquals(CapsuleStopKind.BACKGROUND_STOP, stop.kind)
        assertEquals("Stop", stop.label)
        assertEquals("Stop background work", stop.accessibilityLabel)
        assertTrue(stop.enabled)
        assertEquals("Running · lint +2", CapsuleStopPolicy.statusLabel(null, tasks))
        assertEquals("Waiting · lint +2", CapsuleStopPolicy.statusLabel(null, tasks, backgroundWaiting = true))
        val prWatch = listOf(BackgroundTask(id = "pull-request-watch:42", label = "Watching pull request #42", kind = "monitor", childThreadId = null),
            BackgroundTask(id = "t9", label = "build", kind = "command", childThreadId = null))
        assertEquals("Running · PR #42 +1", CapsuleStopPolicy.statusLabel(null, prWatch))
        val stoppingAction = CapsuleStopPolicy.resolve(null, tasks, stopping = true, canOperate = true)!!
        assertEquals("Stopping...", stoppingAction.label)
        assertFalse(stoppingAction.enabled)
        assertFalse(CapsuleStopPolicy.resolve(null, tasks, stopping = false, canOperate = false)!!.enabled)

        // stop in flight and still honored: no button; unresponsive + permitted + supported: Force stop
        val honoring = RunStopState(runId = "r1", unresponsive = false, forceStopSupported = true)
        assertNull(CapsuleStopPolicy.resolve(honoring, tasks, stopping = false, canOperate = true, working = true))
        assertEquals("Stopping…", CapsuleStopPolicy.statusLabel(honoring, tasks, workingStartedAtMs = 0, nowMs = 5_000))
        val stuck = RunStopState(runId = "r1", unresponsive = true, forceStopSupported = true, canForceStop = true)
        val force = CapsuleStopPolicy.resolve(stuck, emptyList(), stopping = false, canOperate = true)!!
        assertEquals(CapsuleStopKind.FORCE_STOP, force.kind)
        assertEquals("Force stop", force.label)
        assertEquals("Force stop the agent", force.accessibilityLabel)
        assertTrue(force.enabled)
        assertEquals("Force stopping...", CapsuleStopPolicy.resolve(stuck.copy(forceStopping = true), emptyList(), false, true)!!.label)
        assertFalse(CapsuleStopPolicy.resolve(stuck.copy(forceStopping = true), emptyList(), false, true)!!.enabled)
        assertEquals("Not responding to Stop", CapsuleStopPolicy.statusLabel(stuck, emptyList()))
        assertNull(CapsuleStopPolicy.resolve(stuck.copy(forceStopSupported = false), emptyList(), false, true))
        assertNull(CapsuleStopPolicy.resolve(stuck.copy(canForceStop = false), emptyList(), false, true))
        assertEquals("Force stop the agent?", CapsuleStopPolicy.FORCE_STOP_CONFIRM_TITLE)

        // idle parent: interrupt subagent children then parent; busy parent or no tasks: only parent
        assertEquals(listOf("c1", "c2", "p"), CapsuleStopPolicy.backgroundStopThreadIds("p", parentBusy = false, tasks = tasks))
        assertEquals(listOf("p"), CapsuleStopPolicy.backgroundStopThreadIds("p", parentBusy = true, tasks = tasks))
        assertEquals(listOf("p"), CapsuleStopPolicy.backgroundStopThreadIds("p", parentBusy = false, tasks = emptyList()))

        assertNull(CapsuleStopPolicy.stopFailureSummary(listOf(StopOutcome("c1", "lint", success = true))))
        assertEquals(
            "Stopped 1 of 3; could not stop test: boom; this thread",
            CapsuleStopPolicy.stopFailureSummary(
                listOf(
                    StopOutcome("c1", "lint", success = true),
                    StopOutcome("c2", "test", success = false, detail = "boom"),
                    StopOutcome("p", "this thread", success = false),
                ),
            ),
        )
        assertEquals(
            "Could not stop lint; test",
            CapsuleStopPolicy.stopFailureSummary(listOf(StopOutcome("c1", "lint", false), StopOutcome("c2", "test", false))),
        )
        assertEquals("nope", CapsuleStopPolicy.stopFailureSummary(listOf(StopOutcome("p", "this thread", false, "nope"))))
    }

    // composerTriggerParity.test.ts:15-98
    @Test
    fun triggerDetectionBoundariesSpacesCurrencyPathsAndCodeSuppression() {
        val at = ComposerTriggerDetector.detect("hi @vis", 7)!!
        assertEquals(ComposerTriggerKind.PATH, at.kind)
        assertEquals("vis", at.query)
        assertEquals(3, at.rangeStart)
        assertEquals(7, at.rangeEnd)
        assertEquals("pr 123", ComposerTriggerDetector.detect("(@pr 123", 8)?.query)
        assertEquals("visual studio code", ComposerTriggerDetector.detect("@visual studio code", 19)?.query)
        assertNull(ComposerTriggerDetector.detect("@a b c d", 8)) // three spaces
        assertNull(ComposerTriggerDetector.detect("@a  b", 5)) // double space
        assertNull(ComposerTriggerDetector.detect("@a\nb", 4)) // newline
        assertNull(ComposerTriggerDetector.detect("a@b.com", 7))
        assertNull(ComposerTriggerDetector.detect("@x", 0))

        assertEquals(ComposerTriggerKind.SKILL, ComposerTriggerDetector.detect("run \$cxc", 8)?.kind)
        assertEquals("cxc", ComposerTriggerDetector.detect("(\$cxc", 5)?.query)
        assertEquals("", ComposerTriggerDetector.detect("\$", 1)?.query)
        assertEquals("_skill", ComposerTriggerDetector.detect("\$_skill", 7)?.query)
        assertEquals(ComposerTriggerKind.SKILL, ComposerTriggerDetector.detect("€abc", 4)?.kind)
        listOf("\$5", "\$10k", "\$9.99", "\$!", "foo\$bar", "(\$5)").forEach { text ->
            assertNull("must not trigger: $text", ComposerTriggerDetector.detect(text, text.length)?.takeIf { it.kind == ComposerTriggerKind.SKILL })
        }
        assertTrue(ComposerTriggerDetector.isCurrencyAmountQuery("10k."))
        assertFalse(ComposerTriggerDetector.isCurrencyAmountQuery("cxc"))

        val slash = ComposerTriggerDetector.detect("/mod", 4)!!
        assertEquals(ComposerTriggerKind.SLASH_COMMAND, slash.kind)
        assertEquals("mod", slash.query)
        assertNull(ComposerTriggerDetector.detect("/usr/bin", 4))
        assertNull(ComposerTriggerDetector.detect("/dir/file", 9))
        assertNull(ComposerTriggerDetector.detect("./file", 6))
        assertEquals(ComposerTriggerKind.PULL_REQUEST, ComposerTriggerDetector.detect("fix #12", 7)?.kind)
        assertEquals("12", ComposerTriggerDetector.detect("fix #12", 7)?.query)

        assertNull(ComposerTriggerDetector.detect("see `@x", 7))
        assertNull(ComposerTriggerDetector.detect("```\n@fi", 7))
        assertTrue(ComposerTriggerDetector.isCursorInMarkdownCode("```kotlin\nval a", 15))
        assertFalse(ComposerTriggerDetector.isCursorInMarkdownCode("`a` @x", 6))
        assertEquals("x", ComposerTriggerDetector.detect("`a` @x", 6)?.query)
        assertEquals("x", ComposerTriggerDetector.detect("```\ncode\n```\n@x", 15)?.query)
    }

    @Test
    fun mentionPrefixesCategoriesRankingCapsAndFolding() {
        assertEquals(MentionQuery(MentionKind.FILE, "main"), ComposerTriggerMenuLogic.parseMentionQuery("files:main"))
        assertEquals(MentionKind.THREAD, ComposerTriggerMenuLogic.parseMentionQuery("Thread:x").kind)
        assertEquals(MentionQuery(null, "foo:bar"), ComposerTriggerMenuLogic.parseMentionQuery("foo:bar"))

        val categories = ComposerTriggerMenuLogic.bareAtCategories()
        assertEquals("Categories", categories.label)
        assertEquals(listOf("Skills", "Apps", "Files", "Threads"), categories.rows.map { it.title })
        assertEquals(listOf("@skill:", "@app:", "@file:", "@thread:"), categories.rows.map { it.insertText })
        assertEquals("Search files and folders in this workspace", categories.rows[2].description)
        assertTrue(categories.rows.all { it.keepsMenuOpen })

        assertEquals("cafe", ComposerTriggerMenuLogic.foldSearchText("Café"))
        assertEquals(1.0, ComposerTriggerMenuLogic.scoreText("readme", "README")!!, 1e-9)
        assertEquals(0.92, ComposerTriggerMenuLogic.scoreText("read", "readme.md")!!, 1e-9)
        assertTrue(ComposerTriggerMenuLogic.scoreText("tvm", "ThreadViewModel")!! >= 0.78)
        assertTrue(ComposerTriggerMenuLogic.scoreText("ㅎㄱ", "한국어")!! >= 0.84)
        assertNull(ComposerTriggerMenuLogic.scoreText("zzz", "readme"))
        assertNull(ComposerTriggerMenuLogic.scoreText("read zzz", "readme notes"))

        val files = (1..5).map { TriggerCandidate(id = "f$it", kind = MentionKind.FILE, title = "app$it.kt", insertText = "app$it.kt") }
        val threads = (1..5).map { TriggerCandidate(id = "t$it", kind = MentionKind.THREAD, title = "app thread $it", insertText = "t$it") }
        val skills = (1..5).map { TriggerCandidate(id = "s$it", kind = MentionKind.SKILL, title = "app-skill$it", insertText = "s$it") }
        val ranked = ComposerTriggerMenuLogic.rankMentions(MentionQuery(null, "app"), files + threads + skills, nowMs = 0)
        assertEquals(8, ranked.sumOf { it.rows.size })
        assertTrue(ranked.all { it.rows.size <= 3 })
        assertEquals("Skills", ranked.first().label)
        val prefixed = ComposerTriggerMenuLogic.rankMentions(MentionQuery(MentionKind.FILE, "app"), files + threads, nowMs = 0)
        assertEquals(listOf("Files & folders"), prefixed.map { it.label })
        assertEquals(5, prefixed.single().rows.size)

        val model = TriggerCandidate(id = "m1", kind = MentionKind.MODEL, title = "gpt", insertText = "gpt")
        assertTrue(ComposerTriggerMenuLogic.rankMentions(MentionQuery(null, "g"), listOf(model), nowMs = 0).isEmpty())
        assertEquals(1, ComposerTriggerMenuLogic.rankMentions(MentionQuery(null, "gp"), listOf(model), nowMs = 0).sumOf { it.rows.size })
    }

    @Test
    fun slashMenuGatingEmptyCopyFileLinksAndCleanReplacement() {
        val bareTitles = ComposerTriggerMenuLogic.slashCommands("", SlashCommandContext(atMessageStart = false)).flatMap { it.rows }.map { it.title }
        assertTrue(bareTitles.containsAll(listOf("/model", "/status")))
        assertFalse(bareTitles.contains("/board"))
        assertFalse(bareTitles.contains("/fork"))
        val ctx = SlashCommandContext(
            atMessageStart = true, offersBoard = true, offersPlanMode = true, offersFork = true, offersClear = true, offersSideChat = true,
            providerCommands = listOf(ProviderSlashCommand("review", "Review changes"), ProviderSlashCommand("fork", "provider fork")),
        )
        val full = ComposerTriggerMenuLogic.slashCommands("", ctx).flatMap { it.rows }
        assertEquals(ComposerTriggerAction.SET_PLAN_MODE, full.first { it.title == "/plan" }.action)
        assertEquals(ComposerTriggerAction.CLEAR, full.first { it.title == "/clear" }.action)
        assertEquals(ComposerTriggerAction.OPEN_BOARD, full.first { it.title == "/board" }.action)
        assertEquals("Switch model", full.first { it.title == "/model" }.description)
        assertEquals("Show session status", full.first { it.title == "/status" }.description)
        assertEquals("/side ", full.first { it.title == "/side" }.insertText)
        assertEquals("Same as /side", full.first { it.title == "/btw" }.description)
        assertEquals("/review ", full.first { it.title == "/review" }.insertText)
        assertEquals(1, full.count { it.title == "/fork" }) // provider fork skipped when GOAT offers fork
        val notStart = ComposerTriggerMenuLogic.slashCommands("", ctx.copy(atMessageStart = false)).flatMap { it.rows }.map { it.title }
        assertFalse(notStart.contains("/side"))
        assertFalse(notStart.contains("/review"))
        assertTrue(notStart.contains("/plan"))
        val filtered = ComposerTriggerMenuLogic.slashCommands("mod", SlashCommandContext(atMessageStart = true)).flatMap { it.rows }
        assertEquals("/model", filtered.first().title)

        assertEquals("No skills matching \"\$xy\".", ComposerTriggerMenuLogic.emptyMessage(ComposerTriggerKind.SKILL, "xy", loading = false))
        assertEquals("No matching mentions.", ComposerTriggerMenuLogic.emptyMessage(ComposerTriggerKind.PATH, "", loading = false))
        assertEquals("Searching files…", ComposerTriggerMenuLogic.emptyMessage(ComposerTriggerKind.PATH, "a", loading = true))
        assertEquals("Loading…", ComposerTriggerMenuLogic.emptyMessage(ComposerTriggerKind.SKILL, "a", loading = true))
        assertEquals("No command or skill matching \"/zz\".", ComposerTriggerMenuLogic.emptyMessage(ComposerTriggerKind.SLASH_COMMAND, "zz", false))
        assertEquals("No pull requests matching \"#9\".", ComposerTriggerMenuLogic.emptyMessage(ComposerTriggerKind.PULL_REQUEST, "9", false))

        assertEquals("[My File.kt](src/My%20File.kt)", ComposerTriggerMenuLogic.serializeFileLink("src/My File.kt"))
        val trigger = ComposerTriggerDetector.detect("see @rea now", 8)!!
        val (text, cursor) = ComposerTriggerMenuLogic.replaceTrigger("see @rea now", trigger, "[README.md](README.md)")
        assertEquals("see [README.md](README.md) now", text)
        assertEquals("see [README.md](README.md) ".length, cursor)
    }

    private class FakeAgentRepo : AgentAwarenessRepository {
        val pendingSkills = mutableMapOf<String, CompletableDeferred<List<TriggerCandidate>>>()
        val interrupted = mutableListOf<String>()
        val forceStopped = mutableListOf<String>()
        var failIds = setOf<String>()
        override suspend fun mentionCandidates(query: MentionQuery) =
            listOf(TriggerCandidate(id = "f1", kind = MentionKind.FILE, title = "README.md", insertText = "README.md"))
        override suspend fun skillCandidates(query: String) =
            pendingSkills[query]?.await() ?: listOf(TriggerCandidate(id = "s1", kind = MentionKind.SKILL, title = "cxc-dev", insertText = "\$cxc-dev"))
        override suspend fun interruptThread(threadId: String): Result<Unit> {
            interrupted += threadId
            return if (threadId in failIds) Result.failure(IllegalStateException("nope")) else Result.success(Unit)
        }
        override suspend fun forceStop(runId: String): Result<Unit> {
            forceStopped += runId
            return Result.success(Unit)
        }
    }

    @Test
    fun staleComposerLookupCannotRestoreOldDraft() {
        val repo = FakeAgentRepo()
        val old = CompletableDeferred<List<TriggerCandidate>>()
        repo.pendingSkills["old"] = old
        val vm = AgentAwarenessViewModel(repo, "thread")
        vm.onDraftChanged("\$old", 4)
        vm.onDraftChanged("new", 3)
        old.complete(emptyList())
        assertEquals("new", vm.uiState.value.draft)
        assertEquals(3, vm.uiState.value.cursor)
        assertNull(vm.uiState.value.trigger)
    }

    @Test
    fun agentAwarenessViewModelDrivesMenuActionsStopAndForceStopConfirm() {
        val repo = FakeAgentRepo()
        val vm = AgentAwarenessViewModel(repository = repo, parentThreadId = "p", nowMs = { 0L })
        assertTrue(vm is androidx.lifecycle.ViewModel)

        vm.onDraftChanged("@", 1)
        assertEquals("Categories", vm.uiState.value.sections.first().label)
        vm.selectRow(vm.uiState.value.sections.first().rows.first { it.title == "Files" })
        assertEquals("@file:", vm.uiState.value.draft)
        assertNotNull(vm.uiState.value.trigger)

        vm.onDraftChanged("/mod", 4)
        val model = vm.uiState.value.sections.flatMap { it.rows }.first { it.title == "/model" }
        vm.selectRow(model)
        assertEquals("", vm.uiState.value.draft)
        assertEquals(ComposerTriggerAction.OPEN_MODEL_PICKER, vm.uiState.value.pendingAction)
        vm.consumePendingAction()
        assertNull(vm.uiState.value.pendingAction)

        vm.onDraftChanged("use \$cx", 7)
        val skill = vm.uiState.value.sections.flatMap { it.rows }.first { it.title == "cxc-dev" }
        vm.selectRow(skill)
        assertEquals("use \$cxc-dev ", vm.uiState.value.draft)
        assertNull(vm.uiState.value.trigger)

        val tasks = listOf(
            BackgroundTask(id = "t1", label = "lint", kind = "subagent", childThreadId = "c1"),
            BackgroundTask(id = "t2", label = "test", kind = "subagent", childThreadId = "c2"),
        )
        vm.updateRoster(
            runs = listOf(TurnRun(id = "r1", ordinal = 1, startedAtMs = 1)),
            subagents = listOf(agent("a", "r1", SubagentStatus.RUNNING, startedAt = 2)),
            background = tasks,
            runStop = null,
            parentBusy = false,
        )
        assertEquals("1/1", vm.uiState.value.pill?.label)
        assertEquals("Stop", vm.uiState.value.stopAction?.label)
        repo.failIds = setOf("c2")
        vm.stopBackgroundWork()
        assertEquals(listOf("c1", "c2", "p"), repo.interrupted)
        assertEquals("Stopped 2 of 3; could not stop test: nope", vm.uiState.value.stopMessage)
        assertFalse(vm.uiState.value.stopping)

        vm.updateRoster(
            runs = listOf(TurnRun(id = "r1", ordinal = 1, startedAtMs = 1, active = true)),
            subagents = emptyList(),
            background = emptyList(),
            runStop = RunStopState(runId = "r1", unresponsive = true, forceStopSupported = true, canForceStop = true),
            parentBusy = true,
        )
        assertEquals(CapsuleStopKind.FORCE_STOP, vm.uiState.value.stopAction?.kind)
        vm.requestForceStop()
        assertTrue(vm.uiState.value.confirmForceStop)
        assertTrue(repo.forceStopped.isEmpty())
        vm.cancelForceStop()
        assertFalse(vm.uiState.value.confirmForceStop)
        vm.requestForceStop()
        vm.confirmForceStop()
        assertEquals(listOf("r1"), repo.forceStopped)
        assertFalse(vm.uiState.value.confirmForceStop)
    }

    // ---------------------------------------------------------------------------------------------
    // 2. PR inline review (apps/mobile/src/features/review)
    // ---------------------------------------------------------------------------------------------

    private val samplePatch = listOf(
        "diff --git a/src/App.kt b/src/App.kt",
        "index 1111111..2222222 100644",
        "--- a/src/App.kt",
        "+++ b/src/App.kt",
        "@@ -1,4 +1,5 @@ fun main()",
        " line one",
        "-old two",
        "-old three",
        "+new two",
        "+new three",
        "+new four",
        " line four",
    ).joinToString("\n")

    @Test
    fun parserEmitsHunkRowsDeletesBeforeAddsPairsAndPreviewPolicy() {
        val file = ReviewDiffParser.parseFilePatch("f1", "src/App.kt", samplePatch)
        val hunk = file.rows.first() as ReviewRow.Hunk
        assertEquals("@@ -1,4 +1,5 @@", hunk.header)
        assertEquals("fun main()", hunk.context)
        assertEquals("f1:hunk:0", hunk.id)
        val lines = file.lines
        assertEquals(
            listOf(ReviewChange.CONTEXT, ReviewChange.DELETE, ReviewChange.DELETE, ReviewChange.ADD, ReviewChange.ADD, ReviewChange.ADD, ReviewChange.CONTEXT),
            lines.map { it.change },
        )
        assertEquals(1 to 1, lines[0].oldLineNumber to lines[0].newLineNumber)
        assertEquals(2 to null, lines[1].oldLineNumber to lines[1].newLineNumber)
        assertEquals(null to 2, lines[3].oldLineNumber to lines[3].newLineNumber)
        assertEquals(4 to 5, lines[6].oldLineNumber to lines[6].newLineNumber)
        assertEquals("new two", lines[3].content)
        assertEquals(3, lines[1].comparisonIndex)
        assertEquals(1, lines[3].comparisonIndex)
        assertNull(lines[5].comparisonIndex)
        assertNull(lines[0].comparisonIndex)

        val (oldRanges, newRanges) = ReviewWordDiff.ranges("old two", "new two")
        assertEquals(listOf(0..2), oldRanges)
        assertEquals(listOf(0..2), newRanges)
        assertEquals(emptyList<IntRange>() to emptyList<IntRange>(), ReviewWordDiff.ranges("a".repeat(1_001), "b"))

        assertEquals(ReviewFilePreview.Render, ReviewPreviewPolicy.previewState(file))
        val image = ReviewPreviewPolicy.previewState(file.copy(path = "assets/logo.png")) as ReviewFilePreview.Suppressed
        assertEquals(ReviewSuppressReason.NON_TEXT, image.reason)
        assertEquals("Non-text file", image.title)
        assertEquals("Diff preview is not available for this file format.", image.message)
        assertNull(image.actionLabel)
        val bigPatch = "@@ -1,500 +1,500 @@\n" + (1..500).joinToString("\n") { " line $it" }
        val big = ReviewDiffParser.parseFilePatch("f2", "big.kt", bigPatch)
        val large = ReviewPreviewPolicy.previewState(big) as ReviewFilePreview.Suppressed
        assertEquals(ReviewSuppressReason.LARGE, large.reason)
        assertEquals("Large diff", large.title)
        assertEquals("Load diff", large.actionLabel)
        assertEquals(ReviewFilePreview.Render, ReviewPreviewPolicy.previewState(big, revealed = true))
    }

    @Test
    fun rangeLabelsSelectedDiffContextBlockRoundTripAndFailClosedParse() {
        val lines = ReviewDiffParser.parseFilePatch("f1", "src/App.kt", samplePatch).lines
        fun target(s: Int, e: Int) = ReviewCommentTarget("git:branch-range", "Changes", "src/App.kt", lines, s, e)
        assertEquals("+2 to +4", ReviewCommentFormat.rangeLabel(target(3, 5)))
        assertEquals("-2", ReviewCommentFormat.rangeLabel(target(1, 1)))
        // unified number = newLineNumber ?? oldLineNumber (reviewCommentSelection.ts:181-183)
        assertEquals("1 to 5", ReviewCommentFormat.rangeLabel(target(0, 6)))
        assertEquals("Line 2", ReviewCommentFormat.selectionLabel(target(3, 3)))
        assertEquals("Lines 2-4", ReviewCommentFormat.selectionLabel(target(3, 5)))
        assertEquals("No selection", ReviewCommentFormat.selectionLabel(null))
        assertEquals("@@ -2,2 +2,1 @@\n-old two\n-old three\n+new two", ReviewCommentFormat.selectedDiff(target(1, 3)))

        assertEquals("a &amp; &quot;b&quot; &lt;c&gt;", ReviewCommentFormat.escapeAttribute("a & \"b\" <c>"))
        assertEquals("a & \"b\" <c>", ReviewCommentFormat.unescapeAttribute("a &amp; &quot;b&quot; &lt;c&gt;"))
        assertEquals("&amp;lt;", ReviewCommentFormat.unescapeAttribute("&amp;amp;lt;"))

        val block = ReviewCommentFormat.formatContext(target(3, 4), "  Rename this  ")
        assertTrue(block.startsWith("<review_comment sectionId=\"git:branch-range\" sectionTitle=\"Changes\" filePath=\"src/App.kt\" startIndex=\"3\" endIndex=\"4\" rangeLabel=\"+2 to +3\">\nRename this\n```diff\n"))
        assertTrue(block.endsWith("```\n</review_comment>"))
        val parsed = ReviewCommentFormat.parse(block)!!
        assertEquals("src/App.kt", parsed.filePath)
        assertEquals(3, parsed.startIndex)
        assertEquals(4, parsed.endIndex)
        assertEquals("Rename this", parsed.comment)
        assertEquals("diff", parsed.fenceLanguage)
        assertNull(ReviewCommentFormat.parse("<review_comment sectionId=\"s\" startIndex=\"1\" endIndex=\"2\">x</review_comment>"))
        assertNull(ReviewCommentFormat.parse("<review_comment sectionId=\"s\" filePath=\"a\" startIndex=\"-1\" endIndex=\"2\">x</review_comment>"))

        val backticks = lines.toMutableList().also { it[0] = it[0].copy(content = "a ```` b") }
        val fenced = ReviewCommentFormat.formatContext(ReviewCommentTarget("s", "T", "p", backticks, 0, 0), "c")
        assertTrue(fenced.contains("`````diff\n"))
    }

    private class FakeDecisionRepo(var result: Result<DecisionHistoryPage>) : ReviewDecisionsRepository {
        val pending = mutableMapOf<String, CompletableDeferred<Result<DecisionHistoryPage>>>()
        val queries = mutableListOf<DecisionHistoryQuery>()
        override suspend fun loadDecisions(query: DecisionHistoryQuery): Result<DecisionHistoryPage> {
            queries += query
            return pending[query.status ?: "all"]?.await() ?: result
        }
    }

    @Test
    fun staleHistoryResponseCannotOverwriteNewFilter() {
        for (oldCompletesFirst in listOf(true, false)) {
            val repo = FakeDecisionRepo(Result.success(DecisionHistoryPage(emptyList())))
            val old = CompletableDeferred<Result<DecisionHistoryPage>>()
            val latest = CompletableDeferred<Result<DecisionHistoryPage>>()
            repo.pending["all"] = old
            repo.pending["open"] = latest
            val vm = ReviewAndDecisionsViewModel(repo, listOf(DecisionEnvironment("e1", "mbp")))
            vm.setIncludeClosed(true)
            vm.setIncludeClosed(false)
            val oldPage = Result.success(DecisionHistoryPage(listOf(decision(DecisionStatus.ANSWERED))))
            val newPage = Result.success(DecisionHistoryPage(listOf(decision(DecisionStatus.OPEN))))
            if (oldCompletesFirst) { old.complete(oldPage); latest.complete(newPage) }
            else { latest.complete(newPage); old.complete(oldPage) }
            assertEquals(DecisionStatus.OPEN, vm.uiState.value.history.sections.single().page!!.items.single().status)
        }
    }

    private fun decision(status: DecisionStatus, answer: String? = null) = DecisionRecord(
        id = "d1", environmentId = "e1", host = "mbp", title = "Ship it?", context = "Release cut",
        options = listOf(DecisionOption("yes", "Yes", "Deploys now"), DecisionOption("no", "No")), recommended = "yes",
        requiredProfile = "readonly", expiresAtMs = null, status = status, answer = answer, answeredBy = "jun",
        answeredByLabel = null, createdAtMs = 1, updatedAtMs = 2, humanRequired = true,
    )

    @Test
    fun reviewViewModelSelectionGesturesInsertCommentAtCaretAndHistoryToggle() {
        val repo = FakeDecisionRepo(Result.success(DecisionHistoryPage(listOf(decision(DecisionStatus.OPEN)))))
        val vm = ReviewAndDecisionsViewModel(repo, listOf(DecisionEnvironment("e1", "mbp")))
        assertTrue(vm is androidx.lifecycle.ViewModel)
        val file = ReviewDiffParser.parseFilePatch("f1", "src/App.kt", samplePatch)
        vm.loadReview("git:branch-range", "Changes", listOf(file))

        vm.longPressLine("src/App.kt", 3)
        assertNotNull(vm.uiState.value.pendingRange)
        assertNull(vm.uiState.value.target)
        assertFalse(vm.uiState.value.composerOpen)
        vm.tapLine("src/App.kt", 5)
        assertEquals(3 to 5, vm.uiState.value.target?.startIndex to vm.uiState.value.target?.endIndex)
        assertNotNull(vm.uiState.value.pendingRange)
        vm.tapLine("src/App.kt", 1)
        assertEquals(1 to 3, vm.uiState.value.target?.startIndex to vm.uiState.value.target?.endIndex)

        vm.openComposer()
        vm.updateComment("   ")
        assertFalse(vm.uiState.value.canSubmitComment)
        vm.updateComment("Please split this")
        assertTrue(vm.uiState.value.canSubmitComment)
        vm.setComposerDraft("Look:", caret = 5)
        vm.submitComment()
        val draft = vm.uiState.value.composerDraft
        assertTrue(draft.startsWith("Look: <review_comment "))
        assertTrue(draft.endsWith("</review_comment> "))
        assertTrue(draft.contains("Please split this"))
        assertEquals(draft.length, vm.uiState.value.composerCaret)
        assertEquals(1, vm.uiState.value.contextRecordCount)
        assertNull(vm.uiState.value.target)
        assertFalse(vm.uiState.value.composerOpen)
        assertEquals("", vm.uiState.value.commentDraft)

        // a second comment at the caret needs no extra leading space
        vm.loadReview("git:branch-range", "Changes", listOf(file))
        vm.tapLine("src/App.kt", 0)
        assertTrue(vm.uiState.value.composerOpen)
        vm.updateComment("ctx")
        vm.submitComment()
        assertEquals(2, Regex("<review_comment ").findAll(vm.uiState.value.composerDraft).count())
        assertTrue(vm.uiState.value.composerDraft.contains("</review_comment> <review_comment "))

        // COMPOSER_CONTEXT_MAX_RECORDS = 200: the 201st record is refused with an alert
        repeat(198) {
            vm.tapLine("src/App.kt", 0)
            vm.updateComment("c$it")
            vm.submitComment()
        }
        assertEquals(200, vm.uiState.value.contextRecordCount)
        assertNull(vm.uiState.value.alert)
        val before = vm.uiState.value.composerDraft
        vm.tapLine("src/App.kt", 0)
        vm.updateComment("one too many")
        vm.submitComment()
        assertEquals(before, vm.uiState.value.composerDraft)
        assertEquals(200, vm.uiState.value.contextRecordCount)
        assertEquals("Too many context items", vm.uiState.value.alert?.title)
        assertEquals("Remove some context from the draft and try again.", vm.uiState.value.alert?.message)
        vm.dismissAlert()
        assertNull(vm.uiState.value.alert)

        vm.refreshHistory()
        assertEquals(DecisionHistoryQuery(environmentId = "e1", status = "open", limit = 100), repo.queries.last())
        assertEquals(1, vm.uiState.value.history.sections.single().page!!.items.size)
        vm.setIncludeClosed(true)
        assertEquals(DecisionHistoryQuery(environmentId = "e1", status = null, limit = 100), repo.queries.last())
        repo.result = Result.failure(IllegalStateException("boom"))
        vm.refreshHistory()
        assertEquals("Could not load decisions. Try Refresh.", vm.uiState.value.history.sections.single().error)
        assertFalse(vm.uiState.value.history.sections.single().loading)
    }

    @Test
    fun decisionHistoryCopyMatchesSettingsDecisionInboxScreen() {
        assertEquals("Decision inbox", DecisionHistoryFormat.SCREEN_TITLE)
        assertEquals("Decision history", DecisionHistoryFormat.CLOCK_ACCESSIBILITY_LABEL)
        assertEquals("Decisions your agents asked for. Answer open decisions in the Inbox tab.", DecisionHistoryFormat.INTRO)
        assertEquals("Show answered and expired", DecisionHistoryFormat.toggleLabel(false))
        assertEquals("Show open only", DecisionHistoryFormat.toggleLabel(true))
        assertEquals(DecisionHistoryQuery("e1", "open", 100), DecisionHistoryQuery.of("e1", false))
        assertEquals(DecisionHistoryQuery("e1", null, 100), DecisionHistoryQuery.of("e1", true))
        assertEquals("Read-only", DecisionHistoryFormat.profileLabel("readonly"))
        assertEquals("Read-only", DecisionHistoryFormat.profileLabel("read-only"))
        assertEquals("Owner", DecisionHistoryFormat.profileLabel("owner"))
        assertEquals("Answer as: pilot", DecisionHistoryFormat.profileLabel("pilot"))
        assertEquals("Open · Read-only · Human response required · mbp", DecisionHistoryFormat.metaLine(decision(DecisionStatus.OPEN)))
        assertEquals(listOf("Yes (recommended): Deploys now", "No"), DecisionHistoryFormat.optionLines(decision(DecisionStatus.OPEN)))
        assertNull(DecisionHistoryFormat.answerLine(decision(DecisionStatus.OPEN)))
        assertEquals("Answered: Yes · jun", DecisionHistoryFormat.answerLine(decision(DecisionStatus.ANSWERED, answer = "yes")))
        assertEquals("Answered: custom · jun", DecisionHistoryFormat.answerLine(decision(DecisionStatus.ANSWERED, answer = "custom")))
        assertEquals("No open decisions.", DecisionHistoryFormat.emptyTitle(false))
        assertEquals("No decisions yet.", DecisionHistoryFormat.emptyTitle(true))
        assertEquals("When an agent needs a choice or approval, it appears here and in the Inbox tab.", DecisionHistoryFormat.emptyBody(false))
        assertEquals("Decisions requested by agents on this machine will appear here.", DecisionHistoryFormat.emptyBody(true))
    }

    // packages/shared/src/promptLinks.ts + promptLinks.test.ts, prompt-link-model.ts, usePromptLinkResolver.ts
    @Test
    fun promptLinksAcceptAppSchemesResolveOutcomesAndRefuseUnsafeInput() {
        assertEquals("/new", PromptLinksResolver.appPath("goat2://new?prompt=hi")?.path)
        assertEquals("hi", PromptLinksResolver.appPath("goat2-dev://new?prompt=hi")?.query?.get("prompt"))
        assertEquals("/env1/thr1", PromptLinksResolver.appPath("t3code://threads/env1/thr1?prompt=x")?.path)
        assertEquals("/new", PromptLinksResolver.appPath("goat://new?prompt=x")?.path)
        assertEquals("/new", PromptLinksResolver.appPath("https://app.t3.codes/new?prompt=x")?.path)
        assertNull(PromptLinksResolver.appPath("https://evil.test/new?prompt=x"))
        assertNull(PromptLinksResolver.appPath("goat2://app/index.html"))
        assertNull(PromptLinksResolver.appPath("goat3://new"))
        assertNull(PromptLinksResolver.appPath("goat2://threads/a/b/c"))

        val ok = PromptLinksResolver.resolve("goat2://new?prompt=Fix%20the%20bug&repo=jun/goat&provider=Codex") as PromptLinkParse.NewThread
        assertEquals("Fix the bug", ok.prompt.text)
        assertEquals("jun/goat", ok.repository)
        assertEquals("codex", ok.provider)
        assertEquals("This prompt came from a link. Read it before you send.", PromptLinksResolver.promptNotice(ok.prompt))
        val thread = PromptLinksResolver.resolve("goat2://threads/env1/thr1?prompt=hello") as PromptLinkParse.ThreadPrompt
        assertEquals("env1" to "thr1", thread.environmentId to thread.threadId)
        assertEquals("hello", thread.prompt.text)
        val missing = PromptLinksResolver.resolve("goat2://new?prompt=x&repo=jun/goat", hasRepository = { false }) as PromptLinkParse.MissingRepository
        assertEquals("You don't have jun/goat", missing.title)
        assertEquals(listOf("Cancel", "Use without project", "Clone"), missing.choices)
        val missingPr = PromptLinksResolver.resolve("goat2://new?pr=jun/goat%2342", hasRepository = { false }) as PromptLinkParse.MissingRepository
        assertEquals(listOf("Cancel", "Clone"), missingPr.choices)

        assertEquals("Could not open link", (PromptLinksResolver.resolve("goat2://new") as PromptLinkParse.Refused).title)
        assertEquals("This link has no prompt.", (PromptLinksResolver.resolve("goat2://new") as PromptLinkParse.Refused).message)
        assertNull(PromptLinksResolver.resolve("https://example.com/new?prompt=x"))
        assertEquals(
            "This link names a repository GOAT cannot read.",
            (PromptLinksResolver.parseNewThreadLink(mapOf("prompt" to "x", "repo" to "../etc")) as PromptLinkParse.Refused).message,
        )
        assertEquals(
            "This prompt is longer than 8,000 characters, so GOAT did not open it.",
            (PromptLinksResolver.parseNewThreadLink(mapOf("prompt" to "a".repeat(8_001))) as PromptLinkParse.Refused).message,
        )
        assertEquals(
            "This prompt had only hidden characters, so it may be malicious. GOAT did not open it.",
            (PromptLinksResolver.parseNewThreadLink(mapOf("prompt" to "\u200B\u200E")) as PromptLinkParse.Refused).message,
        )
        val pr = PromptLinksResolver.parseNewThreadLink(mapOf("pr" to "https://github.com/jun/goat/pull/42")) as PromptLinkParse.PullRequest
        assertEquals(42, pr.pullRequest.number)
        assertNull(pr.prompt)
        assertEquals(
            "This link names a pull request GOAT cannot read.",
            (PromptLinksResolver.parseNewThreadLink(mapOf("pr" to "jun/goat#0")) as PromptLinkParse.Refused).message,
        )
        assertEquals("jun/goat", PromptLinksResolver.parseRepository("https://github.com/jun/goat.git"))
        assertNull(PromptLinksResolver.parseRepository("a/.."))
        val hidden = PromptLinksResolver.sanitizePrompt("\u200Bhi\u200B")
        assertEquals("hi", hidden.text)
        assertEquals(2, hidden.removedHiddenCount)
        assertEquals(
            "This prompt had hidden characters, it may be malicious. They were removed. Read it before you send.",
            PromptLinksResolver.promptNotice(hidden),
        )
        assertEquals(LinkedDraftAction.FILL, PromptLinksResolver.linkedDraftAction("  ", "x"))
        assertEquals(LinkedDraftAction.KEEP, PromptLinksResolver.linkedDraftAction("x", "x"))
        assertEquals(LinkedDraftAction.ASK, PromptLinksResolver.linkedDraftAction("other", "x"))
    }

    // ---------------------------------------------------------------------------------------------
    // 3. Cloud account + run card, projects, QR approval, incoming shares
    // ---------------------------------------------------------------------------------------------

    @Test
    fun cloudRunCardCopyDurationAndActionsMatchCloudTaskStatus() {
        assertEquals("Codex is working", CloudRunPresenter.headline("Codex", CloudRunPhase.RUNNING))
        assertEquals("Codex finished", CloudRunPresenter.headline("Codex", CloudRunPhase.SUCCEEDED))
        assertEquals("Codex stopped with an error", CloudRunPresenter.headline("Codex", CloudRunPhase.FAILED))
        assertEquals("Codex run cancelled", CloudRunPresenter.headline("Codex", CloudRunPhase.CANCELLED))
        assertEquals("Codex status unknown", CloudRunPresenter.headline("Codex", CloudRunPhase.UNKNOWN))
        assertEquals("Pull request ready", CloudRunPresenter.resultStageLabel(CloudRunPhase.SUCCEEDED, hasPullRequest = true))
        assertEquals("Finished", CloudRunPresenter.resultStageLabel(CloudRunPhase.SUCCEEDED, hasPullRequest = false))
        assertEquals("Return result", CloudRunPresenter.resultStageLabel(CloudRunPhase.RUNNING, hasPullRequest = false))
        assertEquals("450ms", CloudRunPresenter.formatDuration(450))
        assertEquals("2.5s", CloudRunPresenter.formatDuration(2_500))
        assertEquals("1m 5s", CloudRunPresenter.formatDuration(65_000))
        assertEquals("1h", CloudRunPresenter.formatDuration(3_600_000))
        assertEquals("1h 5s", CloudRunPresenter.formatDuration(3_605_000))
        assertEquals("1h 1m 0s", CloudRunPresenter.formatDuration(3_660_000))

        val running = CloudRunCard(
            provider = "Codex", phase = CloudRunPhase.RUNNING, title = "Codex is working", message = null,
            stages = listOf(
                CloudRunStage("prepare", "Prepare launch", CloudRunStageStatus.DONE),
                CloudRunStage("run", "Run in the cloud", CloudRunStageStatus.RUNNING, detail = "Running tests"),
            ),
            startedAtMs = null, endedAtMs = null, taskUrl = "https://cloud.example/t/1", prUrl = null,
        )
        assertEquals("Codex is working", CloudRunPresenter.titleLine(running))
        assertEquals("Run in the cloud · Running tests", CloudRunPresenter.currentStageLine(running))
        assertEquals(listOf(CloudRunActionKind.OPEN_TASK), CloudRunPresenter.actions(running, canRetry = false).map { it.kind })
        val done = running.copy(
            phase = CloudRunPhase.SUCCEEDED, title = "Codex finished", startedAtMs = 0, endedAtMs = 65_000, prUrl = "https://github.com/a/b/pull/1",
            stages = running.stages.map { it.copy(status = CloudRunStageStatus.DONE, detail = null) },
        )
        assertEquals("Codex finished · 1m 5s", CloudRunPresenter.titleLine(done))
        assertNull(CloudRunPresenter.currentStageLine(done))
        assertEquals(listOf("Retry", "Open pull request", "Open in Codex"), CloudRunPresenter.actions(done, canRetry = true).map { it.label })
    }

    @Test
    fun accountCardStatesMatchMobileAccountSignInCard() {
        assertEquals("Live", CloudAccountFormat.roomLabel(CloudRoomState.CONNECTED))
        assertEquals("Connecting", CloudAccountFormat.roomLabel(CloudRoomState.CONNECTING))
        assertEquals("Paused", CloudAccountFormat.roomLabel(CloudRoomState.PAUSED))
        assertEquals("Pen 2 E2EE", CloudAccountFormat.roomLabel(CloudRoomState.IDLE))
        val signedOut = CloudAccountSnapshot()
        assertEquals("Connect with Google", CloudAccountFormat.title(signedOut))
        assertEquals("Find your signed-in machines automatically", CloudAccountFormat.subtitle(signedOut))
        val signedIn = CloudAccountSnapshot(status = CloudAccountStatus.SIGNED_IN, account = CloudAccount("acc-1", null, emptyList()))
        assertEquals("GOAT Account", CloudAccountFormat.title(signedIn))
        assertEquals("acc-1", CloudAccountFormat.subtitle(signedIn))
        assertEquals("j@x.ai", CloudAccountFormat.subtitle(signedIn.copy(account = CloudAccount("acc-1", "j@x.ai", emptyList()))))
        assertEquals("Online on your account", CloudAccountFormat.machineStatus(CloudMachine("n1", "mbp", online = true)))
        assertEquals("Offline", CloudAccountFormat.machineStatus(CloudMachine("n1", "mbp", online = false)))
        assertEquals("Removed from machine", CloudAccountFormat.machineStatus(CloudMachine("n1", "mbp", online = true, revoked = true)))
        assertEquals("123 456", CloudAccountFormat.formatSasCode("123456"))
        assertEquals("12345", CloudAccountFormat.formatSasCode("12345"))
        assertEquals("Approve on mbp", CloudAccountFormat.approvalTitle("mbp"))
        assertEquals("Continue with Google", CloudAccountFormat.googleButtonLabel(signingIn = false))
        assertEquals("Opening browser…", CloudAccountFormat.googleButtonLabel(signingIn = true))
        assertEquals("Finish sign-in in your browser", CloudAccountFormat.browserFlowTitle(BrowserFlowState.WAITING))
        assertEquals("Sign-in isn't finished", CloudAccountFormat.browserFlowTitle(BrowserFlowState.PAUSED))
        assertEquals("Connect", CloudAccountFormat.machineButtonLabel(busy = false))
        assertEquals("Requesting…", CloudAccountFormat.machineButtonLabel(busy = true))
        assertTrue(CloudAccountFormat.EMPTY_MACHINES.startsWith("No online machines found on this account yet."))
    }

    private fun checkout(id: String, title: String = "goat", env: String = "mbp", root: String = "/src/$id", canOperate: Boolean = true) =
        ProjectCheckout(projectId = id, title = title, environmentId = "env-$env", environmentLabel = env, workspaceRoot = root, canOperate = canOperate)

    @Test
    fun projectRemovalPlannerEnglishLinesAndDangerRowsMatchRn() {
        val single = ProjectGroup(id = "g1", name = "goat", members = listOf(checkout("p1")))
        val threads = listOf(
            ProjectThreadRef("t1", "p1", "env-mbp"), ProjectThreadRef("t2", "p1", "env-mbp"),
            ProjectThreadRef("t3", "p1", "env-mbp", isSubagent = true), ProjectThreadRef("t4", "p1", "env-mbp", sideChatOf = "t1"),
            ProjectThreadRef("t5", "other", "env-mbp"),
        )
        val plan = ProjectRemovalPlanner.plan(single, single.members, threads, unloadedThreadCount = 1)
        assertEquals(ProjectRemovalTarget.PROJECT, plan.target)
        assertEquals(3, plan.threadCount)
        assertEquals("Remove project", plan.title)
        assertEquals("Remove project", plan.confirmLabel)
        assertEquals(
            listOf(
                "Remove project \"goat\" and delete its 3 threads?",
                "Path: /src/p1",
                "Environment: mbp",
                "Those threads and any archived threads are deleted from GOAT. Provider sessions are kept.",
                "This removes only the project entries, not the files on disk.",
                "This action cannot be undone.",
            ).joinToString("\n"),
            plan.message,
        )
        assertNull(ProjectRemovalPlanner.plan(single, single.members, threads, unloadedThreadCount = null).threadCount)
        assertTrue(ProjectRemovalPlanner.plan(single, single.members, threads, null).message.startsWith("Remove project \"goat\" and delete its threads?"))
        assertTrue(ProjectRemovalPlanner.plan(single, single.members, listOf(threads[0]), 0).message.startsWith("Remove project \"goat\" and delete its 1 thread?"))
        val none = ProjectRemovalPlanner.plan(single, single.members, emptyList(), unloadedThreadCount = 0)
        assertTrue(none.message.startsWith("Remove project \"goat\"?\n"))
        assertTrue(none.message.contains("Any archived threads are deleted from GOAT. Provider sessions are kept."))

        val group = ProjectGroup(id = "g2", name = "goat", members = listOf(checkout("p1"), checkout("p2", env = "mini")))
        val partial = ProjectRemovalPlanner.plan(group, listOf(group.members[1]), emptyList(), unloadedThreadCount = 0)
        assertEquals(ProjectRemovalTarget.CHECKOUT, partial.target)
        assertEquals("Remove checkout", partial.confirmLabel)
        assertTrue(partial.message.contains("Other entries in this grouped project are unaffected."))
        val whole = ProjectRemovalPlanner.plan(group, group.members, emptyList(), unloadedThreadCount = 0)
        assertTrue(whole.message.contains("This removes 2 grouped project entries."))
        val withOthers = ProjectRemovalPlanner.plan(single.copy(hasOtherMembers = true), single.members, emptyList(), 0)
        assertEquals(ProjectRemovalTarget.CHECKOUT, withOthers.target)

        assertEquals("Remove this project everywhere", ProjectRemovalPlanner.dangerRow(group).label)
        assertEquals("Deletes all 2 checkout entries and their threads on every machine. Files on disk are not touched.", ProjectRemovalPlanner.dangerRow(group).description)
        assertEquals("Remove project", ProjectRemovalPlanner.dangerRow(single).label)
        assertEquals("Deletes the project entry and its threads. Files on disk are not touched.", ProjectRemovalPlanner.dangerRow(single).description)
        assertEquals("Remove checkout", ProjectRemovalPlanner.dangerRow(single.copy(hasOtherMembers = true)).label)
        assertFalse(ProjectRemovalPlanner.showsPerCheckoutRemove(single))
        assertTrue(ProjectRemovalPlanner.showsPerCheckoutRemove(single.copy(hasOtherMembers = true)))
        assertTrue(ProjectRemovalPlanner.showsPerCheckoutRemove(group))
    }

    private val c22 = "A".repeat(22)
    private val p43 = "10EoZztkvF3xo8nKwSIaTXZ9Uqhkf8_olLh7-Q7SA6c"
    private val r16 = "C".repeat(16)

    @Test
    fun approveQrParserStrictKeysLengthsTtlOriginAndExternalLinks() {
        val now = 1_000_000L
        val mesh = "goat2-approve:mesh/v1?c=$c22&p=$p43&m=mesh-1&a=node.a&r=$r16&e=${now + 90}"
        val valid = ApproveQrParser.classify(mesh, now) as ApproveQrClassification.Valid
        assertEquals("mesh-1", (valid.payload as ApproveQrPayload.MeshJoin).meshId)
        assertEquals("Mesh-join QR code has expired", (ApproveQrParser.classify(mesh.replace("e=${now + 90}", "e=$now"), now) as ApproveQrClassification.Expired).reason)
        assertTrue(ApproveQrParser.classify(mesh.replace("e=${now + 90}", "e=${now + 125}"), now) is ApproveQrClassification.Valid)
        assertTrue(ApproveQrParser.classify(mesh.replace("e=${now + 90}", "e=${now + 126}"), now) is ApproveQrClassification.Invalid)
        assertTrue(ApproveQrParser.classify("$mesh&x=1", now) is ApproveQrClassification.Invalid)
        assertTrue(ApproveQrParser.classify("$mesh&m=dup", now) is ApproveQrClassification.Invalid)
        assertTrue(ApproveQrParser.classify(mesh.replace("&r=$r16", ""), now) is ApproveQrClassification.Invalid)
        assertTrue(ApproveQrParser.classify(mesh.replace("c=$c22", "c=${c22}A"), now) is ApproveQrClassification.Invalid)
        assertTrue(ApproveQrParser.classify("$mesh&token=abc", now) is ApproveQrClassification.Invalid)
        assertTrue(ApproveQrParser.classify(mesh.replace("m=mesh-1", "m=mesh+1"), now) is ApproveQrClassification.Invalid)

        val web = "goat2-approve:web/v1?s=$r16&n=$c22&p=$p43&o=https%3A%2F%2Fapp.trygoat.ai&e=${now + 60}"
        assertTrue(ApproveQrParser.classify(web, now) is ApproveQrClassification.Valid)
        assertTrue(ApproveQrParser.classify(web.replace("e=${now + 60}", "e=${now + 66}"), now) is ApproveQrClassification.Invalid)
        assertEquals("Temporary web QR code has expired", (ApproveQrParser.classify(web.replace("e=${now + 60}", "e=${now - 1}"), now) as ApproveQrClassification.Expired).reason)
        assertTrue(ApproveQrParser.classify(web.replace("app.trygoat.ai", "app.trygoat.ai.evil.com"), now) is ApproveQrClassification.Invalid)
        assertTrue(ApproveQrParser.validateTempWebOrigin("https://nightly.app.trygoat.ai"))
        assertFalse(ApproveQrParser.validateTempWebOrigin("http://app.trygoat.ai"))
        assertFalse(ApproveQrParser.validateTempWebOrigin("https://app.trygoat.ai/"))
        assertFalse(ApproveQrParser.validateTempWebOrigin("https://user@app.trygoat.ai"))
        assertFalse(ApproveQrParser.validateTempWebOrigin("http://127.0.0.1:8080"))
        assertTrue(ApproveQrParser.validateTempWebOrigin("http://127.0.0.1:8080", allowLoopbackForTests = true))

        assertNull(ApproveQrParser.classify("hello world", now))
        assertNull(ApproveQrParser.classify("goat2://pair?x=1", now))
        val external = ApproveQrParser.classify("goat2://approve?x=1", now) as ApproveQrClassification.Invalid
        assertEquals("External deep-link approval URLs are not allowed; scan the in-app QR code", external.reason)
        assertTrue(ApproveQrParser.isBlockedExternalApprovalDeepLink("goat2-dev://mesh-join/abc"))
        assertTrue(ApproveQrParser.isBlockedExternalApprovalDeepLink("GOAT2-APPROVE:mesh/v1"))
        assertFalse(ApproveQrParser.isBlockedExternalApprovalDeepLink("goat2://new?prompt=x"))
    }

    @Test
    fun verificationCodesKeyHashAndErrorCopyFailClosed() {
        assertEquals("123 456", QrVerification.normalizeMeshCode("12-34 56"))
        assertNull(QrVerification.normalizeMeshCode("12345"))
        assertNull(QrVerification.normalizeMeshCode("1234567"))
        assertTrue(QrVerification.isValidWebMatch("07"))
        assertTrue(QrVerification.isValidWebMatch("0 7"))
        assertFalse(QrVerification.isValidWebMatch("7"))
        assertFalse(QrVerification.isValidWebMatch("0a"))
        assertFalse(QrVerification.isValidWebMatch("123"))

        val sign = ByteArray(32) { it.toByte() }
        val noise = ByteArray(32) { (it + 100).toByte() }
        val b64 = Base64.getUrlEncoder().withoutPadding()
        val hash = b64.encodeToString(MessageDigest.getInstance("SHA-256").digest(sign + byteArrayOf(0) + noise))
        assertTrue(QrVerification.pubKeyHashMatches(b64.encodeToString(sign), b64.encodeToString(noise), hash))
        assertFalse(QrVerification.pubKeyHashMatches(b64.encodeToString(noise), b64.encodeToString(sign), hash))
        assertFalse(QrVerification.pubKeyHashMatches("!!!", b64.encodeToString(noise), hash))

        assertEquals("This QR code expired. Show a fresh QR code and scan again.", QrVerification.userMessage("qr_challenge_expired", null))
        assertEquals("This QR code expired. Show a fresh QR code and scan again.", QrVerification.userMessage("challenge_expired", null))
        assertEquals("The 6-digit code did not match. Show a new QR code and try again.", QrVerification.userMessage("invalid_verify_code", null))
        assertEquals("This website origin is not allowed for temporary web login.", QrVerification.userMessage("origin_not_allowed", null))
        assertEquals("Biometric confirmation was canceled.", QrVerification.userMessage("ERR_BIOMETRIC_CANCELLED", null))
        assertEquals("Face ID or device biometrics must be enabled to approve.", QrVerification.userMessage("ERR_BIOMETRIC_UNAVAILABLE", null))
        assertEquals("server said no", QrVerification.userMessage("weird", "server said no"))
        assertEquals("Could not complete approval.", QrVerification.userMessage(null, null))

        val status = UnavailableApprovalSigner.status()
        assertFalse(status.provisioned)
        assertFalse(status.biometricAvailable)
        assertEquals(SigningProtection.UNAVAILABLE, status.protection)
    }

    @Test
    fun incomingShareAndroidDeletionRuleAndNewestFirstDedupe() {
        assertTrue(IncomingShareModel.isAcceptedFileUri("file:///data/user/0/si.goat/cache/shared-1/a.png"))
        assertFalse(IncomingShareModel.isAcceptedFileUri("content://media/external/1"))
        assertFalse(IncomingShareModel.isAcceptedFileUri("file:///data/x/../y"))
        assertFalse(IncomingShareModel.isAcceptedFileUri("file:///data/x/%2E%2E/y"))
        val cache = "file:///data/user/0/si.goat/cache"
        val uuid = "0f8fad5b-d9cb-469f-a165-70867728950e"
        assertTrue(IncomingShareModel.canDeleteSharedFile("file:///data/data/si.goat/cache/shared-$uuid/a.png", cache))
        assertTrue(IncomingShareModel.canDeleteSharedFile("file:///data/user/0/si.goat/cache/shared-$uuid/a.png", cache))
        assertFalse(IncomingShareModel.canDeleteSharedFile("file:///data/user/0/si.goat/cache/other/a.png", cache))
        assertFalse(IncomingShareModel.canDeleteSharedFile("file:///data/user/0/si.goat/cache/shared-$uuid/sub/a.png", cache))
        assertFalse(IncomingShareModel.canDeleteSharedFile("file:///sdcard/Download/a.png", cache))
        assertFalse(IncomingShareModel.canDeleteSharedFile("file:///data/user/0/si.goat/cache/shared-$uuid/../a.png", cache))
        val a = IncomingShareDraft("a", 1, "old", emptyList(), emptyList())
        val b = IncomingShareDraft("b", 3, "new", emptyList(), emptyList())
        val a2 = IncomingShareDraft("a", 2, "dup", emptyList(), emptyList())
        assertEquals(listOf("b", "a"), IncomingShareModel.sortAndDedupe(listOf(a, b, a2)).map { it.id })
        assertEquals("dup", IncomingShareModel.sortAndDedupe(listOf(a, b, a2)).last().text)
    }

    private class FakeCloudRepo : CloudProjectsRepository {
        var pendingSignIn: CompletableDeferred<Result<CloudAccountSnapshot>>? = null
        var pendingDelete: CompletableDeferred<Result<Unit>>? = null
        var groups = mutableListOf<ProjectGroup>()
        val deleted = mutableListOf<Pair<String, Boolean>>()
        var failDelete: String? = null
        val approvals = mutableListOf<String>()
        var computers = listOf(QrHostOption("env-mbp", "mbp", "node-mbp"))
        var approveError: Throwable? = null
        var bindResult: Result<ApprovalKeyBindResult>? = null
        var bindCalls = 0
        override suspend fun requestApprovalKeyBinding(nodeId: String, body: BindApprovalKeyRequest): Result<ApprovalKeyBindResult> {
            bindCalls++
            return bindResult ?: Result.failure(IllegalStateException("not configured"))
        }
        override suspend fun refreshAccount() = Result.success(CloudAccountSnapshot())
        override suspend fun signIn() = pendingSignIn?.await() ?: Result.success(CloudAccountSnapshot(status = CloudAccountStatus.SIGNED_IN, account = CloudAccount("acc", "j@x.ai", emptyList())))
        override suspend fun signOut() = Result.success(Unit)
        override suspend fun requestMachineApproval(nodeId: String) = Result.success(CloudAccountSnapshot())
        override suspend fun latestCloudRun(threadId: String) = Result.success<CloudRunCard?>(null)
        override suspend fun retryCloudRun(threadId: String) = Result.success(Unit)
        override suspend fun projects() = Result.success(groups.toList())
        override suspend fun projectThreads(groupId: String, members: Set<CheckoutKey>) = Result.success(emptyList<ProjectThreadRef>() to 0)
        override suspend fun deleteProject(environmentId: String, projectId: String, force: Boolean): Result<Unit> {
            deleted += projectId to force
            pendingDelete?.let { return it.await() }
            return if (projectId == failDelete) Result.failure(IllegalStateException("disk busy")) else Result.success(Unit)
        }
        private val preview = PreviewCloudProjectsRepository()
        override suspend fun resolvePhoneApprovalContext(nodeId: String) = preview.resolvePhoneApprovalContext(nodeId)
        override suspend fun inspectMeshJoin(payload: ApproveQrPayload.MeshJoin) =
            preview.inspectMeshJoin(payload).map { it.copy(deviceName = "Studio") }
        override suspend fun inspectTempWeb(payload: ApproveQrPayload.TempWeb) =
            preview.inspectTempWeb(payload).map { it.copy(computers = computers) }
        override suspend fun approveMeshJoin(nodeId: String, body: MeshApprovalRequest) =
            recordApproval(body.signature, body.verifyCode)
        override suspend fun approveTempWeb(body: TempWebApprovalRequest) =
            recordApproval(requireNotNull(body.grant.sig), body.numberMatch)
        private fun recordApproval(signature: String, code: String): Result<Unit> {
            approveError?.let { return Result.failure(it) }
            approvals += "$signature|$code"
            return Result.success(Unit)
        }
        override suspend fun pendingShares() = Result.success(emptyList<IncomingShareDraft>())
        override suspend fun dismissShare(id: String) = Result.success(Unit)
    }

    @Test
    fun removingProjectCannotBeDismissedOrReplaced() {
        val repo = FakeCloudRepo()
        repo.groups += ProjectGroup("g1", "goat", listOf(checkout("p1", title = "goat")))
        repo.pendingDelete = CompletableDeferred()
        val vm = CloudAndProjectsViewModel(repo)
        vm.loadProjects()
        vm.requestRemoval("g1")
        val plan = vm.uiState.value.pendingRemoval
        vm.confirmRemoval()
        vm.cancelRemoval()
        vm.requestRemoval("g1")
        assertTrue(vm.uiState.value.removing)
        assertEquals(plan, vm.uiState.value.pendingRemoval)
        repo.pendingDelete!!.complete(Result.success(Unit))
    }

    @Test
    fun lateSignInSuccessDoesNotUndoCancellation() {
        val repo = FakeCloudRepo()
        val pending = CompletableDeferred<Result<CloudAccountSnapshot>>()
        repo.pendingSignIn = pending
        val vm = CloudAndProjectsViewModel(repo)
        vm.signIn()
        vm.cancelSignIn()
        pending.complete(Result.success(CloudAccountSnapshot(status = CloudAccountStatus.SIGNED_IN, account = CloudAccount("acc", "j@x.ai", emptyList()))))
        assertEquals(CloudAccountStatus.SIGNED_OUT, vm.uiState.value.account.status)
    }

    private class FakeSigner(
        private val biometricAvailable: Boolean,
        private val protection: SigningProtection = if (biometricAvailable) SigningProtection.ANDROID_KEYSTORE_BIOMETRIC_AES else SigningProtection.UNAVAILABLE,
    ) : ApprovalSigner {
        var signed = 0
        override fun status() = ApprovalSignerStatus(provisioned = biometricAvailable, biometricAvailable = biometricAvailable,
            protection = protection, signPub = "MzMzMzMzMzMzMzMzMzMzMzMzMzMzMzMzMzMzMzMzMzM")
        override suspend fun sign(transcriptBase64Url: String, reason: String): Result<String> {
            signed++
            assertTrue(reason.isNotBlank())
            assertTrue(Regex("^[A-Za-z0-9_-]+$").matches(transcriptBase64Url))
            return Result.success("sig")
        }
    }

    @Test
    fun projectsViewModelConfirmsRemovalDeletesWithForceAndStopsAtFirstFailure() {
        val repo = FakeCloudRepo()
        repo.groups += ProjectGroup("g1", "goat", listOf(checkout("p1", title = "goat"), checkout("p2", title = "goat", env = "mini")))
        repo.groups += ProjectGroup("g2", "locked", listOf(checkout("p9", title = "locked", canOperate = false)))
        val vm = CloudAndProjectsViewModel(repo, signer = FakeSigner(true), nowSec = { 1_000_000L })
        assertTrue(vm is androidx.lifecycle.ViewModel)
        vm.loadProjects()
        assertEquals(2, vm.uiState.value.projects.size)

        vm.requestRemoval("g2")
        assertNull(vm.uiState.value.pendingRemoval)
        assertEquals("Failed to remove project", vm.uiState.value.alert?.title)
        assertEquals("This connection cannot change projects in mbp.", vm.uiState.value.alert?.message)
        vm.dismissAlert()

        vm.requestRemoval("g1")
        assertEquals(ProjectRemovalTarget.PROJECT, vm.uiState.value.pendingRemoval?.target)
        vm.cancelRemoval()
        assertNull(vm.uiState.value.pendingRemoval)
        assertTrue(repo.deleted.isEmpty())

        repo.failDelete = "p1"
        vm.requestRemoval("g1")
        vm.confirmRemoval()
        assertEquals(listOf("p1" to true), repo.deleted)
        assertEquals("Failed to remove \"goat\"", vm.uiState.value.alert?.title)
        assertEquals("disk busy", vm.uiState.value.alert?.message)
        assertFalse(vm.uiState.value.removing)

        repo.failDelete = null
        vm.dismissAlert()
        vm.requestRemoval("g1", CheckoutKey("env-mini", "p2"))
        assertEquals(ProjectRemovalTarget.CHECKOUT, vm.uiState.value.pendingRemoval?.target)
        vm.confirmRemoval()
        assertEquals("p2" to true, repo.deleted.last())
        assertNull(vm.uiState.value.alert)
    }

    @Test
    fun qrApprovalViewModelFailsClosedWithoutKeystoreBiometricsAndEnforcesCodeExpiryAndHost() {
        var now = 1_000_000L
        val mesh = "goat2-approve:mesh/v1?c=$c22&p=$p43&m=mesh-1&a=node.a&r=$r16&e=${now + 90}"

        listOf(UnavailableApprovalSigner, FakeSigner(biometricAvailable = true, protection = SigningProtection.SIMULATOR_MEMORY)).forEach { signer ->
            val closedRepo = FakeCloudRepo()
            val closed = CloudAndProjectsViewModel(closedRepo, signer = signer, nowSec = { now })
            closed.scanQr(mesh)
            assertEquals(QrApprovalPhase.REVIEW, closed.uiState.value.qr.phase)
            assertEquals("Studio", closed.uiState.value.qr.mesh?.deviceName)
            closed.updateCode("123456")
            closed.approveQr()
            assertEquals("Face ID or device biometrics must be enabled to approve.", closed.uiState.value.qr.error)
            assertTrue(closedRepo.approvals.isEmpty())
        }

        val repo = FakeCloudRepo()
        val signer = FakeSigner(true)
        val vm = CloudAndProjectsViewModel(repo, signer = signer, nowSec = { now })
        vm.scanQr("not a qr payload")
        assertEquals(QrApprovalPhase.IDLE, vm.uiState.value.qr.phase)
        vm.scanQr(mesh)
        vm.updateCode("123")
        vm.approveQr()
        assertEquals("Enter all 6 verification digits shown on the new computer.", vm.uiState.value.qr.error)
        assertEquals(0, signer.signed)
        vm.updateCode("123 456")
        now += 91
        vm.approveQr()
        assertEquals("This QR code expired. Show a fresh QR code and scan again.", vm.uiState.value.qr.error)
        assertEquals(0, signer.signed)
        now -= 91
        vm.approveQr()
        assertEquals(QrApprovalPhase.SUCCESS, vm.uiState.value.qr.phase)
        assertEquals(listOf("sig|123 456"), repo.approvals)

        repo.computers = listOf(QrHostOption("env-mbp", "mbp", "node-mbp"), QrHostOption("env-mini", "mini", "node-mini"))
        val web = "goat2-approve:web/v1?s=$r16&n=$c22&p=$p43&o=https%3A%2F%2Fapp.trygoat.ai&e=${now + 60}"
        vm.closeQr()
        vm.scanQr(web)
        assertEquals("https://app.trygoat.ai", vm.uiState.value.qr.web?.origin)
        assertEquals(2, vm.uiState.value.qr.web?.computers?.size)
        vm.selectHost("env-mini")
        assertEquals("env-mini", vm.uiState.value.qr.selectedHostId)
        vm.updateCode("7")
        vm.approveQr()
        assertEquals("Enter the 2-digit number shown on the browser.", vm.uiState.value.qr.error)
        vm.updateCode("4 2")
        vm.approveQr()
        assertEquals(QrApprovalPhase.SUCCESS, vm.uiState.value.qr.phase)

        vm.closeQr()
        vm.scanQr("goat2-approve:mesh/v1?c=short")
        assertEquals(QrApprovalPhase.FAILED, vm.uiState.value.qr.phase)
        assertNotNull(vm.uiState.value.qr.error)
        vm.closeQr()
        vm.scanQr("goat2://approve?x=1")
        assertEquals(QrApprovalPhase.FAILED, vm.uiState.value.qr.phase)
        assertEquals("External deep-link approval URLs are not allowed; scan the in-app QR code", vm.uiState.value.qr.error)
    }

    // ---------------------------------------------------------------------------------------------
    // 4. Static guard over the three new feature directories (DESIGN.md floors, owner brief)
    // ---------------------------------------------------------------------------------------------
    // use-composer-command-menu.ts:627-658 + composerContext.ts:123-151 (PR rows only from '#', context reference kind review-comment)
    @Test
    fun hashTriggerListsPullRequestRowsAndInsertsContextReference() {
        val repo = object : AgentAwarenessRepository {
            override suspend fun mentionCandidates(query: MentionQuery) = emptyList<TriggerCandidate>()
            override suspend fun skillCandidates(query: String) = emptyList<TriggerCandidate>()
            override suspend fun interruptThread(threadId: String) = Result.success(Unit)
            override suspend fun forceStop(runId: String) = Result.success(Unit)
            override suspend fun pullRequestCandidates(query: String) = listOf(
                PullRequestCandidate(id = "pr42", number = 42, title = "Fix capsule", description = "goat2_fix", url = "https://github.com/goat-si/goat/pull/42", headBranch = "goat2_fix", baseBranch = "goat2"),
            )
        }
        val vm = AgentAwarenessViewModel(repository = repo, parentThreadId = "p", nowMs = { 0L })
        vm.onDraftChanged("fix #4", 6)
        assertEquals(ComposerTriggerKind.PULL_REQUEST, vm.uiState.value.trigger?.kind)
        val row = vm.uiState.value.sections.flatMap { it.rows }.single()
        vm.selectRow(row)
        val draft = vm.uiState.value.draft
        assertTrue(draft, draft.startsWith("fix [#42](goat-context://v1/review-comment/"))
        assertTrue(draft, draft.endsWith(") "))
        assertNull(vm.uiState.value.trigger)
    }

    // MobileAccountSignInCard.tsx:298-303 handleCancelSignIn; QrApprovalSheet.tsx:379-409 bind-key step
    @Test
    fun cancelSignInEndsBrowserFlowAndBindKeyStepFollowsServerRequirement() {
        var now = 1_000_000L
        val repo = FakeCloudRepo()
        val signer = FakeSigner(true)
        val vm = CloudAndProjectsViewModel(repo, signer = signer, nowSec = { now })
        vm.signIn()
        assertEquals(CloudAccountStatus.SIGNED_IN, vm.uiState.value.account.status)
        vm.cancelSignIn()
        assertEquals(CloudAccountStatus.SIGNED_OUT, vm.uiState.value.account.status)
        assertNull(vm.uiState.value.account.browserFlow)
        assertNull(vm.uiState.value.account.error)

        repo.approveError = ApprovalSigningException("approval_sign_key_required", "required")
        vm.scanQr("goat2-approve:mesh/v1?c=$c22&p=$p43&m=mesh-1&a=node.a&r=$r16&e=${now + 90}")
        vm.updateCode("123456")
        vm.approveQr()
        assertEquals(QrApprovalPhase.REVIEW, vm.uiState.value.qr.phase)
        assertTrue(vm.uiState.value.qr.needsSignKeyBind)
        assertEquals("Confirm this phone's biometric approval key on your computer first.", vm.uiState.value.qr.error)
        val signedBeforeBind = signer.signed
        repo.bindResult = Result.success(ApprovalKeyBindResult(alreadyBoundSameKey = false))
        vm.requestApprovalKeyBinding()
        assertEquals(1, repo.bindCalls)
        assertEquals(signedBeforeBind + 1, signer.signed)
        assertTrue(vm.uiState.value.qr.bindPendingOnDesktop)
        assertFalse(vm.uiState.value.qr.bindingKey)
    }


    @Test
    fun newFeatureSourcesKeepTypeTouchColorCapsuleAndViewModelFloors() {
        val base = listOf(
            File("src/main/java/si/goat/mobile/features"),
            File("app/src/main/java/si/goat/mobile/features"),
            File("apps/mobile-android/app/src/main/java/si/goat/mobile/features"),
        ).firstOrNull { it.isDirectory } ?: error("features dir not found from ${File(".").absolutePath}")
        val expected = mapOf(
            "agentawareness" to listOf("AgentAwarenessModels", "AgentAwarenessViewModel", "SubagentFloatingCapsule", "ComposerTriggerMenu"),
            "reviewdecisions" to listOf("ReviewAndDecisionsModels", "ReviewAndDecisionsViewModel", "PRInlineReviewScreen", "DecisionHistoryScreen", "PromptLinksResolver"),
            "cloudprojects" to listOf("CloudAndProjectsModels", "CloudAndProjectsViewModel", "CloudWorkspacesScreen", "ProjectsManagerScreen", "QRApprovalAndShareSheet"),
        )
        val forbidden = listOf(
            Regex("""(?<![\d.])(?:[0-9]|1[01])(?:\.\d+)?\.sp\b""") to "text below the 12sp floor",
            Regex("""labelSmall""") to "labelSmall is 11sp",
            Regex("""Color\(0x""") to "raw color literal (use GoatTheme.colors)",
            Regex("""181818""") to "legacy #181818",
            Regex("""AutoAwesome|Sparkle""", RegexOption.IGNORE_CASE) to "AI-slop glyph",
            Regex("""(?i)emerald|amber|violet""") to "raw accent hue",
            Regex("""\bVerticalDivider\b|\bHorizontalDivider\b|\bDivider\(""") to "hairline divider",
            Regex("""java\.util\.Base64|android\.util\.Base64""") to "Base64 class unavailable (minSdk 24) or stubbed in JVM tests",
        )
        val hits = mutableListOf<String>()
        expected.forEach { (dir, names) ->
            names.forEach { name ->
                val file = File(base, "$dir/$name.kt")
                if (!file.isFile) {
                    hits += "missing $dir/$name.kt"
                    return@forEach
                }
                val text = file.readText()
                text.lines().forEachIndexed { i, line ->
                    forbidden.forEach { (re, why) -> if (re.containsMatchIn(line)) hits += "$dir/$name.kt:${i + 1} $why: ${line.trim()}" }
                }
                if (name.endsWith("ViewModel")) {
                    if (!Regex(""":\s*ViewModel\(\)""").containsMatchIn(text)) hits += "$dir/$name.kt must subclass androidx.lifecycle.ViewModel"
                    if (!text.contains("import androidx.lifecycle.ViewModel")) hits += "$dir/$name.kt must import androidx.lifecycle.ViewModel"
                    if (!text.contains("viewModelScope")) hits += "$dir/$name.kt must launch on viewModelScope"
                }
                if (name.endsWith("Screen") || name.endsWith("Sheet") || name.endsWith("Capsule") || name.endsWith("Menu")) {
                    if (!text.contains("48.dp") && !text.contains("MinTouchTarget")) hits += "$dir/$name.kt has no 48dp touch target"
                    if (!text.contains("contentDescription") && !text.contains("semantics")) hits += "$dir/$name.kt has no TalkBack labels"
                }
                if (name == "SubagentFloatingCapsule" && Regex("""RoundedCornerShape\(""").findAll(text).count() > 1) {
                    hits += "SubagentFloatingCapsule.kt must use exactly one capsule shape (no inner rounded pills)"
                }
            }
            // Native Port Charter section 6: Kotlin files target 150-350 lines, hard cap 600.
            File(base, dir).listFiles()?.filter { it.extension == "kt" }?.forEach { kt ->
                val count = kt.readLines().size
                if (count > 600) hits += "$dir/${kt.name} has $count lines (charter hard cap 600)"
            }
            val nonKotlin = File(base, dir).listFiles()?.filterNot { it.extension == "kt" }?.map { it.name }.orEmpty()
            if (nonKotlin.isNotEmpty()) hits += "unexpected non-Kotlin files in $dir: $nonKotlin"
        }
        if (hits.isNotEmpty()) fail("Wave 12G floors violated:\n" + hits.joinToString("\n"))
    }
}

/**
 * Headless Light/Dark renders of every Wave 12G screen for PR evidence (Native Port Charter section 5).
 * The screens are not mounted in the shell yet (trunk keeper wires them), so this renders them with the
 * preview repositories through Robolectric native graphics. Skipped unless W12G_RENDER_DIR is set.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class Wave12GHeadlessRenderTest {

    private val demoPatch = listOf(
        "@@ -12,6 +12,7 @@ fun SubagentFloatingCapsule()",
        "     val colors = GoatTheme.colors",
        "-    val shape = RoundedCornerShape(14.dp)",
        "-    Divider()",
        "+    val shape = RoundedCornerShape(50)",
        "+    // one capsule, flat segments",
        "+    Surface(shape = shape) {",
        "     Row {",
        "         CounterSegment(pill)",
        "         StopSegment(stop)",
    ).joinToString("\n")

    private fun idle() {
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(2))
    }

    private fun screens(): List<Pair<String, () -> (@Composable () -> Unit)>> {
        val nowSec = System.currentTimeMillis() / 1000
        val c22 = "A".repeat(22)
        val p43 = "10EoZztkvF3xo8nKwSIaTXZ9Uqhkf8_olLh7-Q7SA6c"
        val r16 = "C".repeat(16)
        return listOf(
            "agent-capsule" to {
                val working = SubagentRoster.derive(
                    listOf(TurnRun(id = "r1", ordinal = 1, startedAtMs = 1, active = true)),
                    listOf(
                        SubagentEntry("a", "lint", "r1", SubagentStatus.RUNNING, 2, 2),
                        SubagentEntry("b", "tests", "r1", SubagentStatus.COMPLETED, 3, 3),
                    ),
                )
                val tasks = listOf(
                    BackgroundTask(id = "t1", label = "Audit RN parity", kind = "subagent", childThreadId = "c1"),
                    BackgroundTask(id = "t2", label = "Run unit tests", kind = "subagent", childThreadId = "c2"),
                )
                val stuck = RunStopState(runId = "r1", unresponsive = true, forceStopSupported = true, canForceStop = true)
                val content: @Composable () -> Unit = {
                    Column(Modifier.fillMaxSize().statusBarsPadding().padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                        SubagentFloatingCapsule(SubagentRoster.pillSegment(working), CapsuleStopPolicy.statusLabel(null, emptyList(), 0, 12_000), null, {}, {})
                        SubagentFloatingCapsule(null, CapsuleStopPolicy.statusLabel(null, tasks), CapsuleStopPolicy.resolve(null, tasks, false, true), {}, {})
                        SubagentFloatingCapsule(null, CapsuleStopPolicy.statusLabel(stuck, emptyList()), CapsuleStopPolicy.resolve(stuck, emptyList(), false, true), {}, {})
                        ComposerTriggerMenu(listOf(ComposerTriggerMenuLogic.bareAtCategories()), null, {})
                    }
                }
                content
            },
            "composer-slash-menu" to {
                val ctx = SlashCommandContext(atMessageStart = true, offersBoard = true, offersPlanMode = true, offersFork = true, offersClear = true, offersSideChat = true)
                val content: @Composable () -> Unit = {
                    Column(Modifier.fillMaxSize().statusBarsPadding().padding(16.dp)) {
                        ComposerTriggerMenu(ComposerTriggerMenuLogic.slashCommands("", ctx), null, {})
                    }
                }
                content
            },
            "pr-inline-review" to {
                val vm = ReviewAndDecisionsViewModel(PreviewReviewDecisionsRepository())
                vm.loadReview("git:branch-range", "Changes", listOf(ReviewDiffParser.parseFilePatch("f1", "SubagentFloatingCapsule.kt", demoPatch)))
                vm.longPressLine("SubagentFloatingCapsule.kt", 1)
                vm.tapLine("SubagentFloatingCapsule.kt", 4)
                val content: @Composable () -> Unit = { PRInlineReviewScreen(vm, Modifier.statusBarsPadding()) }
                content
            },
            "pr-comment-sheet" to {
                val vm = ReviewAndDecisionsViewModel(PreviewReviewDecisionsRepository())
                vm.loadReview("git:branch-range", "Changes", listOf(ReviewDiffParser.parseFilePatch("f1", "SubagentFloatingCapsule.kt", demoPatch)))
                vm.tapLine("SubagentFloatingCapsule.kt", 3)
                vm.updateComment("Keep one capsule shape here.")
                val content: @Composable () -> Unit = { PRInlineReviewScreen(vm, Modifier.statusBarsPadding()) }
                content
            },
            "decision-history" to {
                val studio = PreviewReviewDecisionsRepository.samplePage().items.single()
                val mini = studio.copy(environmentId = "env-mini", host = "mini", title = "Ship it?", context = "Release cut")
                val vm = ReviewAndDecisionsViewModel(
                    PreviewReviewDecisionsRepository(DecisionHistoryPage(listOf(studio, mini))),
                    listOf(DecisionEnvironment("env-studio", "Studio"), DecisionEnvironment("env-mini", "Mac mini")),
                )
                val content: @Composable () -> Unit = {
                    DecisionHistoryScreen(vm, onBack = {}, onPairMachine = {}, modifier = Modifier.statusBarsPadding())
                }
                content
            },
            "cloud-account-run" to {
                val vm = CloudAndProjectsViewModel(PreviewCloudProjectsRepository())
                vm.loadCloudRun("thr-preview")
                val content: @Composable () -> Unit = { CloudWorkspacesScreen(vm, onOpenUrl = {}, modifier = Modifier.statusBarsPadding(), threadId = "thr-preview") }
                content
            },
            "projects-manager" to {
                val vm = CloudAndProjectsViewModel(PreviewCloudProjectsRepository())
                val content: @Composable () -> Unit = { ProjectsManagerScreen(vm, Modifier.statusBarsPadding()) }
                content
            },
            "projects-remove-confirm" to {
                val vm = CloudAndProjectsViewModel(PreviewCloudProjectsRepository())
                vm.loadProjects()
                idle()
                vm.uiState.value.projects.firstOrNull()?.let { vm.requestRemoval(it.id) }
                idle()
                val content: @Composable () -> Unit = { ProjectsManagerScreen(vm, Modifier.statusBarsPadding()) }
                content
            },
            "qr-approval-mesh" to {
                val vm = CloudAndProjectsViewModel(PreviewCloudProjectsRepository(), signer = UnavailableApprovalSigner)
                vm.scanQr("goat2-approve:mesh/v1?c=$c22&p=$p43&m=mesh-1&a=studio&r=$r16&e=${nowSec + 90}")
                idle()
                vm.updateCode("482913")
                val content: @Composable () -> Unit = {
                    val s by vm.uiState.collectAsState()
                    QrApprovalSheet(s.qr, vm::updateCode, vm::approveQr, vm::closeQr, vm::requestApprovalKeyBinding, vm::selectHost)
                }
                content
            },
            "qr-approval-web" to {
                val vm = CloudAndProjectsViewModel(PreviewCloudProjectsRepository(), signer = UnavailableApprovalSigner)
                vm.scanQr("goat2-approve:web/v1?s=$r16&n=$c22&p=$p43&o=https%3A%2F%2Fapp.trygoat.ai&e=${nowSec + 60}")
                idle()
                val content: @Composable () -> Unit = {
                    val s by vm.uiState.collectAsState()
                    QrApprovalSheet(s.qr, vm::updateCode, vm::approveQr, vm::closeQr, vm::requestApprovalKeyBinding, vm::selectHost)
                }
                content
            },
            "incoming-share" to {
                val vm = CloudAndProjectsViewModel(PreviewCloudProjectsRepository())
                vm.loadShares()
                idle()
                val content: @Composable () -> Unit = {
                    val s by vm.uiState.collectAsState()
                    IncomingShareSheet(s.shares, onAddToDraft = {}, onDismiss = vm::dismissShare, onClose = {})
                }
                content
            },
        )
    }

    @Test
    fun rendersEveryWave12GScreenInLightAndDark() {
        val outDir = System.getenv("W12G_RENDER_DIR")?.takeIf { it.isNotBlank() }?.let(::File)
        Assume.assumeTrue("set W12G_RENDER_DIR to write headless renders", outDir != null)
        outDir!!.mkdirs()
        Dispatchers.resetMain()
        screens().forEach { (name, factory) ->
            listOf(false to "light", true to "dark").forEach { (dark, suffix) ->
                val controller = Robolectric.buildActivity(MainActivity::class.java).setup()
                val activity = controller.get()
                val content = factory()
                activity.setContent {
                    GoatNativeTheme(darkTheme = dark) {
                        Surface(modifier = Modifier.fillMaxSize(), color = GoatTheme.colors.screen) { content() }
                    }
                }
                idle()
                val bitmap = captureAllWindows(activity)
                File(outDir, "w12g-$name-$suffix.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
                controller.pause().stop().destroy()
                idle()
            }
        }
    }

    private fun captureAllWindows(activity: Activity): Bitmap {
        val decor = activity.window.decorView
        val width = decor.width
        val height = decor.height
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        rootViews().filter { it.isAttachedToWindow && it.width > 0 && it.height > 0 }.forEach { view ->
            val params = view.layoutParams as? WindowManager.LayoutParams
            if (view !== decor && params != null && (params.flags and WindowManager.LayoutParams.FLAG_DIM_BEHIND) != 0) {
                canvas.drawColor(android.graphics.Color.argb((params.dimAmount * 255).toInt(), 0, 0, 0))
            }
            val dx = if (view.width < width) (width - view.width) / 2f else 0f
            val dy = if (view.height < height) (height - view.height) / 2f else 0f
            canvas.save()
            canvas.translate(dx, dy)
            view.draw(canvas)
            canvas.restore()
        }
        return bitmap
    }

    @Suppress("UNCHECKED_CAST")
    private fun rootViews(): List<View> {
        val global = Class.forName("android.view.WindowManagerGlobal")
        val instance = global.getMethod("getInstance").invoke(null)
        val views = global.getDeclaredField("mViews").apply { isAccessible = true }.get(instance) as List<View>
        return views.toList()
    }
}
