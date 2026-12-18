package si.goat.mobile.ui.features.thread

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.outlined.Code
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.rounded.AllInclusive
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ModalBottomSheetProperties
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import si.goat.mobile.core.AttachmentKind
import si.goat.mobile.core.ComposerModelOption
import si.goat.mobile.core.ComposerSelection
import si.goat.mobile.ui.components.GoatSearchField
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

/** The two stages of the Option A one-sheet picker (DESIGN.md §5.1, PHIL-07). */
internal enum class ModelPickerStage {
    /** Stage 1: model hero row, effort rail and one options row. */
    EFFORT,

    /** Stage 2: search and the model list, inside the same sheet. */
    MODELS,
}

/** One provider group of the Stage 2 model list. */
internal data class ModelPickerGroup(
    val provider: String,
    val models: List<ComposerModelOption>,
)

/** How a Stage 2 model row marks its choice: the selected fill only, never a checkmark (PHIL-01). */
internal data class ModelRowMarking(
    val selectedFill: Boolean,
    val trailingCheckmark: Boolean,
    val border: Boolean,
)

/**
 * Pure state of the one-sheet picker.
 *
 * The sheet edits [draft] and commits it once when it closes ([committedSelection]), because
 * committing a selection closes the sheet. Back on Stage 2 folds to Stage 1 ([back]).
 */
internal data class ModelPickerState(
    val original: ComposerSelection,
    val draft: ComposerSelection,
    val stage: ModelPickerStage = ModelPickerStage.EFFORT,
    val query: String = "",
) {
    fun openModelList(): ModelPickerState = copy(stage = ModelPickerStage.MODELS, query = "")

    /** Picking a model returns to Stage 1 and keeps the effort and mode when the model has them. */
    fun chooseModel(option: ComposerModelOption): ModelPickerState {
        val steps = effortSteps(option)
        return copy(
            draft = draft.copy(
                modelId = option.id,
                modelLabel = option.label,
                effort = option.efforts.firstOrNull { it == draft.effort }
                    ?: steps.firstOrNull { it.equals("High", ignoreCase = true) }
                    ?: steps.firstOrNull()
                    ?: draft.effort,
                mode = option.modes.firstOrNull { it == draft.mode }
                    ?: option.modes.firstOrNull()
                    ?: draft.mode,
            ),
            stage = ModelPickerStage.EFFORT,
            query = "",
        )
    }

    fun chooseEffort(effort: String): ModelPickerState = copy(draft = draft.copy(effort = effort))

    fun chooseMode(mode: String): ModelPickerState = copy(draft = draft.copy(mode = mode))

    fun updateQuery(value: String): ModelPickerState = copy(query = value)

    /** Android Back: Stage 2 folds to Stage 1 (non-null); Stage 1 returns null and the sheet closes. */
    fun back(): ModelPickerState? = when (stage) {
        ModelPickerStage.MODELS -> copy(stage = ModelPickerStage.EFFORT, query = "")
        ModelPickerStage.EFFORT -> null
    }

    /** The selection to commit when the sheet closes, or null when nothing changed. */
    fun committedSelection(): ComposerSelection? = draft.takeIf { it != original }

    companion object {
        fun open(selection: ComposerSelection): ModelPickerState =
            ModelPickerState(original = selection, draft = selection)

        /** Effort rail steps. Persistent is a mode of its own (infinity), never a rail step. */
        fun effortSteps(model: ComposerModelOption?): List<String> =
            model?.efforts.orEmpty().filterNot { ComposerModeSemantics.isPersistent(it) }

        /** Stage 2 groups by provider in catalog order, filtered by model or provider name. */
        fun groups(models: List<ComposerModelOption>, query: String): List<ModelPickerGroup> {
            val needle = query.trim()
            return models
                .filter { option ->
                    needle.isEmpty() ||
                        option.label.contains(needle, ignoreCase = true) ||
                        option.provider.contains(needle, ignoreCase = true) ||
                        option.id.contains(needle, ignoreCase = true)
                }
                .groupBy { it.provider }
                .map { (provider, options) -> ModelPickerGroup(provider, options) }
        }

        fun rowMarking(option: ComposerModelOption, draft: ComposerSelection): ModelRowMarking =
            ModelRowMarking(
                selectedFill = option.id == draft.modelId,
                trailingCheckmark = false,
                border = false,
            )

        /** Stage 1 options row summary: null at the default (PHIL-02), else the chosen mode. */
        fun optionsSummary(draft: ComposerSelection, model: ComposerModelOption?): String? {
            val mode = draft.mode.trim()
            val speed = ComposerModeSemantics.speedBolts(mode) > 0
            val persistent = ComposerModeSemantics.isPersistent(mode)
            return if (!speed && !persistent && ComposerModeSemantics.isSilentMode(mode, model)) null else mode
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ComposerModelPickerSheet(
    models: List<ComposerModelOption>,
    selection: ComposerSelection,
    onSelect: (ComposerSelection) -> Unit,
    onDismiss: () -> Unit,
) {
    val colors = GoatTheme.colors
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    var picker by remember { mutableStateOf(ModelPickerState.open(selection)) }
    var finished by remember { mutableStateOf(false) }

    fun finish() {
        if (finished) return
        finished = true
        val committed = picker.committedSelection()
        if (committed != null) onSelect(committed) else onDismiss()
    }

    ModalBottomSheet(
        onDismissRequest = ::finish,
        sheetState = sheetState,
        containerColor = colors.card,
        shape = RoundedCornerShape(topStart = GoatTokens.SheetRadius, topEnd = GoatTokens.SheetRadius),
        // Back is handled below: Stage 2 folds to Stage 1 before the sheet closes. The built-in
        // platform back callback would close the whole sheet first on API 33+.
        properties = ModalBottomSheetProperties(shouldDismissOnBackPress = false),
    ) {
        BackHandler(enabled = true) {
            val folded = picker.back()
            if (folded != null) {
                picker = folded
            } else {
                scope.launch { sheetState.hide() }.invokeOnCompletion { finish() }
            }
        }

        val activeModel = models.firstOrNull { it.id == picker.draft.modelId } ?: models.firstOrNull()
        AnimatedContent(
            targetState = picker.stage,
            transitionSpec = { fadeIn(tween(durationMillis = 140)) togetherWith fadeOut(tween(durationMillis = 90)) },
            label = "model-picker-stage",
        ) { stage ->
            when (stage) {
                ModelPickerStage.EFFORT -> PickerEffortStage(
                    model = activeModel,
                    draft = picker.draft,
                    onOpenModels = { picker = picker.openModelList() },
                    onEffort = { picker = picker.chooseEffort(it) },
                    onMode = { picker = picker.chooseMode(it) },
                )

                ModelPickerStage.MODELS -> PickerModelStage(
                    models = models,
                    draft = picker.draft,
                    query = picker.query,
                    onQueryChange = { picker = picker.updateQuery(it) },
                    onBack = { picker = picker.back() ?: picker },
                    onChoose = { picker = picker.chooseModel(it) },
                )
            }
        }
    }
}

@Composable
private fun PickerEffortStage(
    model: ComposerModelOption?,
    draft: ComposerSelection,
    onOpenModels: () -> Unit,
    onEffort: (String) -> Unit,
    onMode: (String) -> Unit,
) {
    val colors = GoatTheme.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        // 1. Model hero row: provider mark, model name, chevron. Opens Stage 2 in the same sheet.
        Surface(
            onClick = onOpenModels,
            shape = RoundedCornerShape(12.dp),
            color = Color.Transparent,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 56.dp)
                .semantics { contentDescription = "Model " + draft.modelLabel + ". Change model" },
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 4.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                ComposerProviderMark(
                    provider = model?.provider.orEmpty(),
                    modelId = draft.modelId,
                    size = 22.dp,
                )
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = draft.modelLabel,
                        style = MaterialTheme.typography.titleMedium,
                        color = colors.foreground,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (!model?.provider.isNullOrBlank()) {
                        Text(
                            text = model?.provider.orEmpty(),
                            style = MaterialTheme.typography.bodySmall,
                            color = colors.foregroundMuted,
                            maxLines = 1,
                        )
                    }
                }
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                    contentDescription = null,
                    tint = colors.foregroundMuted,
                    modifier = Modifier.size(20.dp),
                )
            }
        }

        Spacer(modifier = Modifier.height(8.dp))

        // 2. Effort: one full-bodied rail, the sheet's primary control (PHIL-03, PHIL-05).
        val steps = ModelPickerState.effortSteps(model)
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "Effort",
                style = MaterialTheme.typography.labelLarge,
                color = colors.foregroundMuted,
                modifier = Modifier
                    .weight(1f)
                    .semantics { heading() },
            )
            if (steps.isNotEmpty() && draft.effort in steps) {
                Text(
                    text = draft.effort,
                    style = MaterialTheme.typography.labelLarge,
                    color = colors.foreground,
                )
            }
        }
        Spacer(modifier = Modifier.height(4.dp))
        EffortRail(steps = steps, selected = draft.effort, onSelect = onEffort)

        Spacer(modifier = Modifier.height(12.dp))

        // 3. Options: one flat row with a dropdown. Silent at the default mode (PHIL-02).
        OptionsRow(model = model, draft = draft, onMode = onMode)
    }
}

/**
 * Discrete full-bodied effort rail: a recessed track with a monochrome ink fill that reaches the
 * rim at the top step. Steps without efforts keep the same height and show why (PHIL-04).
 */
@Composable
private fun EffortRail(
    steps: List<String>,
    selected: String,
    onSelect: (String) -> Unit,
) {
    val colors = GoatTheme.colors
    val railShape = RoundedCornerShape(24.dp)
    val selectedIndex = steps.indexOf(selected)
    val fillFraction by animateFloatAsState(
        targetValue = if (steps.isEmpty() || selectedIndex < 0) 0f else (selectedIndex + 1f) / steps.size,
        animationSpec = tween(durationMillis = 120),
        label = "effort-fill",
    )
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(GoatTokens.MinTouchTarget)
            .background(colors.groupedCard, railShape),
    ) {
        if (steps.isEmpty()) {
            Text(
                text = "This model has one effort level",
                style = MaterialTheme.typography.labelMedium,
                color = colors.foregroundTertiary,
                modifier = Modifier.align(Alignment.Center),
            )
            return@Box
        }
        if (fillFraction > 0f) {
            Box(
                modifier = Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(fillFraction)
                    .background(colors.primary, railShape),
            )
        }
        Row(
            modifier = Modifier
                .fillMaxSize()
                .selectableGroup(),
        ) {
            steps.forEachIndexed { index, step ->
                val filled = selectedIndex >= 0 && index <= selectedIndex
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .selectable(
                            selected = index == selectedIndex,
                            role = Role.RadioButton,
                            onClick = { onSelect(step) },
                        ),
                ) {
                    Text(
                        text = step,
                        style = MaterialTheme.typography.labelMedium,
                        color = if (filled) colors.onPrimary else colors.foregroundMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(horizontal = 4.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun OptionsRow(
    model: ComposerModelOption?,
    draft: ComposerSelection,
    onMode: (String) -> Unit,
) {
    val colors = GoatTheme.colors
    val modes = model?.modes.orEmpty()
    val enabled = modes.size > 1
    val summary = ModelPickerState.optionsSummary(draft, model)
    var expanded by remember { mutableStateOf(false) }
    Box {
        Surface(
            onClick = { expanded = true },
            enabled = enabled,
            shape = RoundedCornerShape(12.dp),
            color = Color.Transparent,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = GoatTokens.MinTouchTarget)
                .semantics {
                    contentDescription = "Options" + (summary?.let { ", $it" } ?: "")
                },
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = "Options",
                    style = MaterialTheme.typography.bodyMedium,
                    color = if (enabled) colors.foreground else colors.foregroundTertiary,
                    modifier = Modifier.weight(1f),
                )
                if (summary != null) {
                    repeat(ComposerModeSemantics.speedBolts(summary)) {
                        Icon(
                            imageVector = Icons.Rounded.Bolt,
                            contentDescription = null,
                            tint = colors.foreground,
                            modifier = Modifier.size(14.dp),
                        )
                    }
                    if (ComposerModeSemantics.isPersistent(summary)) {
                        Icon(
                            imageVector = Icons.Rounded.AllInclusive,
                            contentDescription = null,
                            tint = colors.foreground,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                    Text(
                        text = summary,
                        style = MaterialTheme.typography.labelLarge,
                        color = colors.foregroundMuted,
                        maxLines = 1,
                    )
                }
                Icon(
                    imageVector = Icons.Rounded.ExpandMore,
                    contentDescription = null,
                    tint = if (enabled) colors.foregroundMuted else colors.foregroundTertiary,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            shape = RoundedCornerShape(12.dp),
            containerColor = if (colors.isDark) colors.groupedCard else colors.card,
            border = BorderStroke(GoatTokens.BorderWidth, colors.border),
        ) {
            modes.forEach { mode ->
                val chosen = mode == draft.mode
                // Flat menu rows mark the choice with a right checkmark only (DESIGN.md §5.1).
                DropdownMenuItem(
                    text = {
                        Text(
                            text = mode,
                            style = MaterialTheme.typography.bodyMedium,
                            color = colors.foreground,
                        )
                    },
                    trailingIcon = if (chosen) {
                        {
                            Icon(
                                imageVector = Icons.Rounded.Check,
                                contentDescription = "Selected",
                                tint = colors.foreground,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    } else {
                        null
                    },
                    onClick = {
                        expanded = false
                        onMode(mode)
                    },
                    modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget),
                )
            }
        }
    }
}

@Composable
private fun PickerModelStage(
    models: List<ComposerModelOption>,
    draft: ComposerSelection,
    query: String,
    onQueryChange: (String) -> Unit,
    onBack: () -> Unit,
    onChoose: (ComposerModelOption) -> Unit,
) {
    val colors = GoatTheme.colors
    val groups = ModelPickerState.groups(models, query)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(
                onClick = onBack,
                modifier = Modifier.size(GoatTokens.MinTouchTarget),
            ) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "Back to effort",
                    tint = colors.foreground,
                    modifier = Modifier.size(20.dp),
                )
            }
            Text(
                text = "Models",
                style = MaterialTheme.typography.titleMedium,
                color = colors.foreground,
                modifier = Modifier.semantics { heading() },
            )
        }
        GoatSearchField(
            query = query,
            placeholder = "Search models",
            onQueryChange = onQueryChange,
        )
        // Fixed list height so filtering never resizes the sheet (PHIL-04).
        LazyColumn(
            modifier = Modifier
                .fillMaxWidth()
                .height(360.dp)
                .selectableGroup(),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            if (groups.isEmpty()) {
                item(key = "empty") {
                    Text(
                        text = "No models match \"" + query.trim() + "\"",
                        style = MaterialTheme.typography.bodyMedium,
                        color = colors.foregroundMuted,
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 16.dp),
                    )
                }
            }
            groups.forEach { group ->
                item(key = "provider:" + group.provider) {
                    Text(
                        text = group.provider,
                        style = MaterialTheme.typography.labelMedium,
                        color = colors.foregroundMuted,
                        modifier = Modifier
                            .padding(start = 12.dp, top = 10.dp, bottom = 4.dp)
                            .semantics { heading() },
                    )
                }
                items(group.models, key = { "model:" + it.id }) { option ->
                    ModelListRow(
                        option = option,
                        marking = ModelPickerState.rowMarking(option, draft),
                        onClick = { onChoose(option) },
                    )
                }
            }
        }
    }
}

@Composable
private fun ModelListRow(
    option: ComposerModelOption,
    marking: ModelRowMarking,
    onClick: () -> Unit,
) {
    val colors = GoatTheme.colors
    // Selected fill only: no border and no trailing checkmark on a filled row (PHIL-01).
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = GoatTokens.MinTouchTarget)
            .background(
                color = if (marking.selectedFill) colors.navSelectedIndicator else Color.Transparent,
                shape = RoundedCornerShape(12.dp),
            )
            .selectable(
                selected = marking.selectedFill,
                role = Role.RadioButton,
                onClick = onClick,
            )
            .padding(horizontal = 12.dp),
    ) {
        ComposerProviderMark(provider = option.provider, modelId = option.id, size = 18.dp)
        Column(modifier = Modifier.weight(1f).padding(vertical = 8.dp)) {
            Text(
                text = option.label,
                style = MaterialTheme.typography.bodyLarge,
                color = colors.foreground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (option.efforts.isNotEmpty()) {
                Text(
                    text = ModelPickerState.effortSteps(option).joinToString(" · "),
                    style = MaterialTheme.typography.bodySmall,
                    color = if (marking.selectedFill) colors.foregroundMuted else colors.foregroundTertiary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ComposerAttachPickerSheet(
    isPreviewDemoActive: Boolean,
    onAddAttachment: (String, AttachmentKind, String) -> Unit,
    onDismiss: () -> Unit,
) {
    val colors = GoatTheme.colors
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = colors.card,
        shape = RoundedCornerShape(topStart = GoatTokens.SheetRadius, topEnd = GoatTokens.SheetRadius),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(
                text = "Attach context",
                style = MaterialTheme.typography.titleLarge,
                color = colors.foreground,
            )
            if (!isPreviewDemoActive) {
                Text(
                    text = "Native document and photo attachments bind with the live M3-INT core runtime.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.foregroundMuted,
                )
            } else {
                AttachOptionRow(
                    icon = Icons.Outlined.Description,
                    title = "Workspace file (Preview)",
                    subtitle = "Attach sample source file context",
                    onClick = { onAddAttachment("WorkspaceShell.kt", AttachmentKind.FILE, "12 KB") },
                )
                AttachOptionRow(
                    icon = Icons.Outlined.Image,
                    title = "Screenshot / capture (Preview)",
                    subtitle = "Attach sample UI state capture",
                    onClick = { onAddAttachment("compose-layout.png", AttachmentKind.IMAGE, "184 KB") },
                )
                AttachOptionRow(
                    icon = Icons.Outlined.Code,
                    title = "Diff snippet (Preview)",
                    subtitle = "Attach sample staged diff summary",
                    onClick = { onAddAttachment("staged.diff", AttachmentKind.DIFF, "4 KB") },
                )
            }
        }
    }
}

@Composable
private fun AttachOptionRow(
    icon: ImageVector,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    val colors = GoatTheme.colors
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(GoatTokens.CardRadius),
        color = colors.groupedCard,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = GoatTokens.MinTouchTarget),
    ) {
        Row(
            modifier = Modifier.padding(14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(imageVector = icon, contentDescription = null, tint = colors.foreground, modifier = Modifier.size(20.dp))
            Column {
                Text(text = title, style = MaterialTheme.typography.titleMedium, color = colors.foreground)
                Text(text = subtitle, style = MaterialTheme.typography.bodySmall, color = colors.foregroundMuted)
            }
        }
    }
}
