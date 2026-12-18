package si.goat.mobile.ui.features.thread

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import si.goat.mobile.core.ComposerModelOption
import si.goat.mobile.core.ComposerSelection
import java.io.File

/**
 * Wave 7B: Option A one-sheet, two-stage model and effort picker (DESIGN.md §5.1, PHIL-01/02/04/07),
 * mirroring the React Native picker (#6356).
 */
class OptionAModelPickerTest {

    private val sonnet = ComposerModelOption(
        id = "claude-sonnet-4",
        label = "Claude Sonnet 4",
        provider = "Anthropic",
        efforts = listOf("Standard", "High", "Max"),
        modes = listOf("Code", "Plan", "Ask"),
    )
    private val astra = ComposerModelOption(
        id = "gpt-6.3-astra",
        label = "GPT-6.3 Astra",
        provider = "OpenAI",
        efforts = listOf("Medium", "High", "Extra High", "Persistent"),
        modes = listOf("Standard", "Fast", "Ultrafast", "Persistent"),
    )
    private val neon = ComposerModelOption(
        id = "gemini-4-neon",
        label = "Gemini 4 Neon",
        provider = "Google",
        efforts = listOf("Low", "Medium"),
        modes = listOf("Code", "Research"),
    )
    private val models = listOf(sonnet, astra, neon)
    private val initial = ComposerSelection(
        modelId = "claude-sonnet-4",
        modelLabel = "Claude Sonnet 4",
        effort = "High",
        mode = "Code",
    )

    @Test
    fun opensOnStageOneAndSwitchesToTheModelListInTheSameSheet() {
        val state = ModelPickerState.open(initial)
        assertEquals(ModelPickerStage.EFFORT, state.stage)
        val list = state.openModelList()
        assertEquals(ModelPickerStage.MODELS, list.stage)
        assertEquals("opening the list keeps the draft", initial, list.draft)
    }

    @Test
    fun backOnStageTwoFoldsToStageOneAndBackOnStageOneCloses() {
        val list = ModelPickerState.open(initial).openModelList().updateQuery("gem")
        val folded = list.back()
        assertNotNull("Back inside Stage 2 must fold, not dismiss", folded)
        assertEquals(ModelPickerStage.EFFORT, folded!!.stage)
        assertEquals("", folded.query)
        assertNull("Back on Stage 1 closes the sheet", folded.back())
    }

    @Test
    fun choosingAModelReturnsToStageOneAndCarriesSupportedEffortAndMode() {
        val chosen = ModelPickerState.open(initial).openModelList().chooseModel(astra)
        assertEquals(ModelPickerStage.EFFORT, chosen.stage)
        assertEquals("gpt-6.3-astra", chosen.draft.modelId)
        assertEquals("GPT-6.3 Astra", chosen.draft.modelLabel)
        assertEquals("High is supported by Astra and carries over", "High", chosen.draft.effort)
        assertEquals("Code is not an Astra mode, so its default applies", "Standard", chosen.draft.mode)

        val toNeon = chosen.chooseModel(neon)
        assertEquals("High is missing on Neon, so the first rail step applies", "Low", toNeon.draft.effort)
        assertEquals("Code", toNeon.draft.mode)
    }

    @Test
    fun commitsOnlyAChangedDraftWhenTheSheetCloses() {
        val state = ModelPickerState.open(initial)
        assertNull("an untouched sheet commits nothing", state.committedSelection())
        val changed = state.chooseEffort("Max")
        assertEquals(initial.copy(effort = "Max"), changed.committedSelection())
        assertNull("changing back to the original commits nothing", changed.chooseEffort("High").committedSelection())
        val modeChanged = state.chooseMode("Plan")
        assertEquals("Plan", modeChanged.committedSelection()?.mode)
    }

    @Test
    fun stageTwoGroupsByProviderAndFiltersBySearch() {
        val all = ModelPickerState.groups(models, "")
        assertEquals(listOf("Anthropic", "OpenAI", "Google"), all.map { it.provider })
        val filtered = ModelPickerState.groups(models, "  astra ")
        assertEquals(listOf("OpenAI"), filtered.map { it.provider })
        assertEquals(listOf("gpt-6.3-astra"), filtered.single().models.map { it.id })
        assertEquals(listOf("Google"), ModelPickerState.groups(models, "google").map { it.provider })
        assertTrue(ModelPickerState.groups(models, "no such model").isEmpty())
    }

    @Test
    fun selectedModelRowUsesTheFillOnlyWithoutCheckmarkOrBorder() {
        val selected = ModelPickerState.rowMarking(sonnet, initial)
        assertTrue(selected.selectedFill)
        assertFalse("PHIL-01: a filled row carries no checkmark", selected.trailingCheckmark)
        assertFalse("PHIL-01: a filled row carries no border", selected.border)
        val other = ModelPickerState.rowMarking(astra, initial)
        assertFalse(other.selectedFill)
        assertFalse(other.trailingCheckmark)
    }

    @Test
    fun effortRailExcludesPersistentWhichIsItsOwnInfinityOption() {
        assertEquals(listOf("Medium", "High", "Extra High"), ModelPickerState.effortSteps(astra))
        assertEquals(listOf("Standard", "High", "Max"), ModelPickerState.effortSteps(sonnet))
        assertTrue(ModelPickerState.effortSteps(null).isEmpty())
    }

    @Test
    fun optionsSummaryIsSilentAtTheDefault() {
        assertNull(ModelPickerState.optionsSummary(initial, sonnet))
        val astraDefault = initial.copy(modelId = astra.id, modelLabel = astra.label, mode = "Standard")
        assertNull(ModelPickerState.optionsSummary(astraDefault, astra))
        assertEquals("Fast", ModelPickerState.optionsSummary(astraDefault.copy(mode = "Fast"), astra))
        assertEquals("Persistent", ModelPickerState.optionsSummary(astraDefault.copy(mode = "Persistent"), astra))
        assertEquals("Plan", ModelPickerState.optionsSummary(initial.copy(mode = "Plan"), sonnet))
    }

    @Test
    fun composerChipIsSilentAtDefaultsAndShowsBoltOrInfinityOnlyWhenChosen() {
        val default = composerChipIndicators(initial, sonnet)
        assertEquals(0, default.speedBolts)
        assertFalse(default.persistent)
        assertEquals("High", default.effortLabel)
        assertNull("PHIL-02: the default mode shows nothing", default.modeLabel)

        val astraSelection = initial.copy(modelId = astra.id, modelLabel = astra.label, mode = "Standard")
        val standard = composerChipIndicators(astraSelection, astra)
        assertEquals("Standard speed shows no bolt", 0, standard.speedBolts)
        assertNull(standard.modeLabel)

        val fast = composerChipIndicators(astraSelection.copy(mode = "Fast"), astra)
        assertEquals(1, fast.speedBolts)
        assertNull("the bolt alone says Fast", fast.modeLabel)
        assertEquals(2, composerChipIndicators(astraSelection.copy(mode = "Ultrafast"), astra).speedBolts)

        val persistent = composerChipIndicators(astraSelection.copy(mode = "Persistent"), astra)
        assertTrue(persistent.persistent)
        assertNull("infinity replaces the effort label", persistent.effortLabel)
        assertEquals(0, persistent.speedBolts)

        val plan = composerChipIndicators(initial.copy(mode = "Plan"), sonnet)
        assertEquals("Plan", plan.modeLabel)
        assertEquals(0, plan.speedBolts)

        val label = composerChipAccessibilityLabel(astraSelection.copy(mode = "Fast"), fast)
        assertTrue(label.startsWith("Model GPT-6.3 Astra, Fast, Effort High"))
    }

    @Test
    fun providerMarksResolveToRealMarksOrANeutralGlyph() {
        assertEquals(ComposerProviderGlyph.ANTHROPIC, composerProviderGlyph("Anthropic"))
        assertEquals(ComposerProviderGlyph.OPENAI, composerProviderGlyph("OpenAI"))
        assertEquals(ComposerProviderGlyph.OPENAI, composerProviderGlyph("", "gpt-6.3-astra"))
        assertEquals(ComposerProviderGlyph.NEUTRAL, composerProviderGlyph("Google", "gemini-4-neon"))
        assertTrue(ComposerProviderMarks.Claude.root.size > 0)
        assertTrue(ComposerProviderMarks.OpenAi.root.size > 0)
    }

    @Test
    fun sheetSourceKeepsOneSheetGrammarAndBackFolding() {
        val sheets = source("ThreadComposerSheets.kt")
        assertFalse("legacy horizontal pill rows are gone", sheets.contains("GoatFilterPill"))
        assertTrue("Back is owned by the sheet so Stage 2 can fold", sheets.contains("shouldDismissOnBackPress = false"))
        assertTrue(sheets.contains("BackHandler("))
        assertEquals("exactly one ModalBottomSheet hosts both picker stages", 1, Regex("""ModalBottomSheet\(\s*onDismissRequest = ::finish""").findAll(sheets).count())

        val rowBody = functionBody(sheets, "private fun ModelListRow(")
        assertFalse("model rows carry no checkmark (PHIL-01)", Regex("""Icons\.\w+\.\w*Check""").containsMatchIn(rowBody))
        assertFalse("model rows carry no border (PHIL-01)", rowBody.contains("BorderStroke") || rowBody.contains(".border("))

        val components = source("ThreadComposerComponents.kt")
        val chipBody = functionBody(components, "internal fun ComposerModelChip(")
        assertFalse("composer chip is borderless (INV-03)", chipBody.contains("BorderStroke"))
        assertTrue("composer chip keeps the 48dp target", chipBody.contains("GoatTokens.MinTouchTarget"))
        assertFalse("the bar no longer uses the outlined button chip", components.contains("OutlinedButton("))
    }

    private fun source(name: String): String {
        val relative = "src/main/java/si/goat/mobile/ui/features/thread/" + name
        val file = listOf(File(relative), File("app/" + relative), File("apps/mobile-android/app/" + relative))
            .firstOrNull { it.isFile } ?: error("missing " + relative)
        return file.readText()
    }

    private fun functionBody(text: String, signature: String): String {
        val start = text.indexOf(signature)
        assertTrue("missing " + signature, start >= 0)
        val next = Regex("""\n(@Composable|internal |private |@OptIn)""").find(text, start + signature.length)
        return text.substring(start, next?.range?.first ?: text.length)
    }
}
