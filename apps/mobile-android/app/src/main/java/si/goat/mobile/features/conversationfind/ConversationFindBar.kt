package si.goat.mobile.features.conversationfind

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

@Composable
fun ConversationFindBar(
    entries: List<ConversationFindEntry>,
    hasOlderHistory: Boolean,
    onRevealMatch: (ConversationFindMatch) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    startEntryId: String? = null,
    initialQuery: String = "",
    onQueryChange: (String) -> Unit = {},
) {
    val colors = GoatTheme.colors
    // RN keeps the query per conversation (conversationFindStore.ts:40-57): the host passes the
    // stored query back in when find reopens on the same conversation.
    var state by remember(startEntryId) {
        mutableStateOf(
            ConversationFindState(
                query = initialQuery.take(FIND_QUERY_MAX_LENGTH),
                startEntryId = startEntryId,
            ),
        )
    }
    val entriesNow = rememberUpdatedState(entries)
    val revealNow = rememberUpdatedState(onRevealMatch)

    LaunchedEffect(state.query) {
        delay(FIND_SETTLE_MS)
        val query = state.query
        val found = findConversationMatches(entriesNow.value, query)
        val settled = state.settle(found)
        state = settled
        if (query.trim().isNotEmpty()) {
            found.getOrNull(settled.index)?.let { revealNow.value(it) }
        }
    }

    val matches = remember(entries, state.settledQuery) {
        findConversationMatches(entries, state.settledQuery)
    }
    val displayIndex = if (matches.isEmpty()) 0 else state.index.coerceIn(0, matches.lastIndex)
    val counter = findCounterText(state.settledQuery, displayIndex, matches.size)
    val counterLabel = findAccessibilityLabel(state.settledQuery, displayIndex, matches.size)
    val active = matches.getOrNull(displayIndex)
    val excerpt = if (state.isSettled && active != null && state.query.trim().isNotEmpty()) {
        findExcerpt(active)
    } else {
        null
    }
    val showNoResults = state.isSettled && state.query.trim().isNotEmpty() && matches.isEmpty()
    val showSearching = !state.isSettled && state.query.trim().isNotEmpty() && hasOlderHistory
    val canStep = state.isSettled && matches.isNotEmpty()

    fun step(delta: Int) {
        val next = state.step(delta, matches.size)
        if (next == state) return
        state = next
        matches.getOrNull(next.index)?.let(onRevealMatch)
    }

    BackHandler(onBack = onClose)

    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(GoatTokens.CardRadius),
        color = colors.card,
        border = BorderStroke(GoatTokens.BorderWidth, colors.border),
    ) {
        Column(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    imageVector = Icons.Rounded.Search,
                    contentDescription = null,
                    tint = colors.foregroundMuted,
                    modifier = Modifier.padding(start = 4.dp).size(18.dp),
                )
                OutlinedTextField(
                    value = state.query,
                    onValueChange = {
                        state = state.withQuery(it)
                        onQueryChange(state.query)
                    },
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = GoatTokens.MinTouchTarget)
                        .semantics { contentDescription = "Find in thread" },
                    placeholder = {
                        Text(
                            text = "Find in thread",
                            color = colors.foregroundTertiary,
                            style = MaterialTheme.typography.bodyMedium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    },
                    singleLine = true,
                    textStyle = MaterialTheme.typography.bodyLarge.copy(color = colors.foreground),
                    keyboardOptions = KeyboardOptions(
                        capitalization = KeyboardCapitalization.None,
                        autoCorrectEnabled = false,
                        imeAction = ImeAction.Search,
                    ),
                    keyboardActions = KeyboardActions(onSearch = { step(-1) }),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor = colors.focus,
                        unfocusedBorderColor = colors.border,
                        focusedContainerColor = colors.card,
                        unfocusedContainerColor = colors.card,
                        focusedTextColor = colors.foreground,
                        unfocusedTextColor = colors.foreground,
                        cursorColor = colors.foreground,
                    ),
                )
                Text(
                    text = counter,
                    style = MaterialTheme.typography.labelMedium.copy(
                        fontFeatureSettings = GoatTokens.TabularFontFeature,
                    ),
                    color = colors.foregroundMuted,
                    modifier = Modifier.semantics {
                        liveRegion = LiveRegionMode.Polite
                        if (counterLabel != null) contentDescription = counterLabel
                    },
                )
                FindIconButton(
                    icon = Icons.Rounded.KeyboardArrowUp,
                    label = "Previous match",
                    enabled = canStep,
                    onClick = { step(-1) },
                )
                FindIconButton(
                    icon = Icons.Rounded.KeyboardArrowDown,
                    label = "Next match",
                    enabled = canStep,
                    onClick = { step(1) },
                )
                FindIconButton(
                    icon = Icons.Rounded.Close,
                    label = "Close find",
                    enabled = true,
                    onClick = onClose,
                )
            }
            if (excerpt != null) {
                Text(
                    text = buildAnnotatedString {
                        withStyle(SpanStyle(color = colors.foregroundMuted)) { append(excerpt.before) }
                        withStyle(SpanStyle(color = colors.foreground, fontWeight = FontWeight.SemiBold)) {
                            append(excerpt.match)
                        }
                        withStyle(SpanStyle(color = colors.foregroundMuted)) { append(excerpt.after) }
                    },
                    style = MaterialTheme.typography.bodySmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = 8.dp, end = 8.dp, bottom = 6.dp),
                )
            } else if (showNoResults || showSearching) {
                Text(
                    text = if (showNoResults) findNoResultsText(hasOlderHistory) else "Searching loaded messages",
                    style = MaterialTheme.typography.bodySmall,
                    color = colors.foregroundMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = 8.dp, end = 8.dp, bottom = 6.dp),
                )
            }
        }
    }
}

@Composable
private fun FindIconButton(
    icon: ImageVector,
    label: String,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val colors = GoatTheme.colors
    IconButton(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.size(GoatTokens.MinTouchTarget),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = label,
            tint = if (enabled) colors.foreground else colors.foregroundTertiary,
        )
    }
}
