package si.goat.mobile.features.reviewdecisions

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

/** Decision history. SettingsDecisionInboxRouteScreen.tsx:25-232 and InboxTabScreen.tsx:385-387. */
@Composable
fun DecisionHistoryScreen(
    viewModel: ReviewAndDecisionsViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by viewModel.uiState.collectAsState()
    val history = state.history
    val colors = GoatTheme.colors
    Column(modifier = modifier.fillMaxSize().background(colors.screen)) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack, modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp)) {
                Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = "Back", tint = colors.foreground)
            }
            Text(
                DecisionHistoryFormat.SCREEN_TITLE,
                style = MaterialTheme.typography.titleLarge,
                color = colors.foreground,
                modifier = Modifier.padding(start = 4.dp),
            )
        }
        Column(
            modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(DecisionHistoryFormat.INTRO, fontSize = 14.sp, color = colors.foregroundMuted)
            HistoryButton(
                label = DecisionHistoryFormat.toggleLabel(history.includeClosed),
                onClick = { viewModel.setIncludeClosed(!history.includeClosed) },
            )
            // SettingsDecisionInboxRouteScreen.tsx:140
            HistoryButton(label = "Refresh", onClick = viewModel::refreshHistory, enabled = !history.loading)
            if (history.loading && history.items.isEmpty()) {
                Text("Loading decisions\u2026", fontSize = 14.sp, color = colors.foregroundMuted)
            }
            val error = history.error
            if (error != null) {
                Text(error, fontSize = 14.sp, color = colors.danger, modifier = Modifier.semantics { contentDescription = error })
            }
            if (!history.loading && history.items.isEmpty() && error == null) {
                Text(DecisionHistoryFormat.emptyTitle(history.includeClosed), fontSize = 16.sp, color = colors.foreground)
                Text(DecisionHistoryFormat.emptyBody(history.includeClosed), fontSize = 14.sp, color = colors.foregroundMuted)
            }
            history.items.forEach { record -> DecisionRow(record) }
            if (history.truncated) {
                Text("Some decisions are not shown.", fontSize = 14.sp, color = colors.foregroundMuted)
            }
        }
    }
}

@Composable
fun DecisionHistoryClockButton(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val colors = GoatTheme.colors
    IconButton(onClick = onClick, modifier = modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp)) {
        Icon(
            imageVector = Icons.Outlined.Schedule,
            contentDescription = DecisionHistoryFormat.CLOCK_ACCESSIBILITY_LABEL,
            tint = colors.foreground,
        )
    }
}

@Composable
private fun HistoryButton(label: String, onClick: () -> Unit, enabled: Boolean = true) {
    val colors = GoatTheme.colors
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = label },
        shape = RoundedCornerShape(GoatTokens.CardRadius),
        colors = ButtonDefaults.buttonColors(
            containerColor = colors.secondarySurface,
            contentColor = colors.foreground,
            disabledContainerColor = colors.secondarySurface,
            disabledContentColor = colors.foregroundMuted,
        ),
    ) {
        Text(label, fontSize = 14.sp)
    }
}

@Composable
private fun DecisionRow(record: DecisionRecord) {
    val colors = GoatTheme.colors
    Column(
        modifier = Modifier.fillMaxWidth().padding(top = 8.dp).semantics { contentDescription = record.title },
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(record.title, fontSize = 18.sp, color = colors.foreground)
        if (!record.context.isNullOrBlank()) {
            Text(record.context, fontSize = 14.sp, color = colors.foregroundMuted)
        }
        Text(DecisionHistoryFormat.metaLine(record), fontSize = 14.sp, color = colors.foregroundMuted)
        if (record.pendingQuestions.isNotEmpty()) {
            record.pendingQuestions.forEach { question ->
                Text(question.text, fontSize = 15.sp, color = colors.foreground)
                question.options.forEach { option ->
                    val line = if (option.description.isNullOrBlank()) option.label else "${option.label}: ${option.description}"
                    Text(line, fontSize = 14.sp, color = colors.foregroundMuted)
                }
            }
        } else {
            DecisionHistoryFormat.optionLines(record).forEach { line ->
                Text(line, fontSize = 14.sp, color = colors.foregroundMuted)
            }
        }
        DecisionHistoryFormat.answerLine(record)?.let { answer ->
            Text(answer, fontSize = 15.sp, color = colors.foreground)
        }
        DecisionHistoryFormat.expiresLine(record)?.let { expires ->
            Text(expires, fontSize = 14.sp, color = colors.foregroundMuted)
        }
    }
}

