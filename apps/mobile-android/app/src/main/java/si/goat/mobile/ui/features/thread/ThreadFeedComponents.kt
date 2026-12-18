package si.goat.mobile.ui.features.thread

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import si.goat.mobile.core.ComposerAttachment
import si.goat.mobile.core.InlineApprovalPayload
import si.goat.mobile.core.ThreadFeedItem
import si.goat.mobile.core.ThreadMessageKind
import si.goat.mobile.ui.theme.GoatColorTokens
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

private const val THREAD_REF_ICON_INLINE_ID = "goat_thread_ref_icon"
private val USER_BUBBLE_RADIUS = 14.dp
private val FEED_CARD_RADIUS = 12.dp
private const val USER_BUBBLE_MAX_WIDTH_FRACTION = 0.85f

// Hoisted compiled inline Markdown regexes (P0-3: never recompiled during recomposition).
private val BARE_URL_OR_THREAD_REGEX = Regex("""(?:https?://|goat-thread://v1/|t3-thread://v1/)\S+""")
private val THREAD_LINK_HREF_REGEX = Regex("""^(?:goat-thread|t3-thread)://v1/([A-Za-z0-9._:@-]+)$""")
private val SAFE_EXTERNAL_URL_REGEX = Regex("""^(?:https?://\S+|mailto:\S+)$""", RegexOption.IGNORE_CASE)
private val ALWAYS_STRIP_TRAILING_URL_PUNCT = setOf('.', ',', ';', ':', '!', '?')

internal sealed interface InlineMarkdownToken {
    data class Text(val text: String) : InlineMarkdownToken
    data class Code(val code: String) : InlineMarkdownToken
    data class Bold(val text: String) : InlineMarkdownToken
    data class Italic(val text: String) : InlineMarkdownToken
    data class Strikethrough(val text: String) : InlineMarkdownToken
    data class Link(val label: String, val url: String) : InlineMarkdownToken
    data class ThreadRef(val label: String, val href: String, val threadId: String) : InlineMarkdownToken
}

internal data class ThreadFeedRowPlan(
    val isUserBubble: Boolean,
    val showBody: Boolean,
    val showAttachments: Boolean,
    val showToolCall: Boolean,
    val showDiff: Boolean,
    val showApproval: Boolean,
    val showAsk: Boolean,
) {
    val hasStructuredPayloads: Boolean
        get() = showToolCall || showDiff || showApproval || showAsk
}

internal fun resolveThreadFeedRowPlan(
    item: ThreadFeedItem,
    hasStreamingDelta: Boolean,
): ThreadFeedRowPlan = ThreadFeedRowPlan(
    isUserBubble = item.kind == ThreadMessageKind.USER,
    showBody = item.body.isNotBlank() || hasStreamingDelta,
    showAttachments = item.attachments.isNotEmpty(),
    showToolCall = item.toolCall != null,
    showDiff = item.diff != null,
    showApproval = item.approval != null,
    showAsk = item.ask != null,
)

@Composable
internal fun ThreadFeedRow(
    item: ThreadFeedItem,
    streamingState: State<String>?,
    isToolExpanded: Boolean,
    draftAskAnswer: String,
    onToggleToolExpanded: () -> Unit,
    onRespondApproval: (String, Boolean) -> Unit,
    onAskDraftChange: (String, String) -> Unit,
    onSubmitAskAnswer: (String, String?) -> Unit,
    onCopyCode: (String) -> Unit,
    inFlightActionIds: Set<String> = emptySet(),
    actionErrors: Map<String, String> = emptyMap(),
    onOpenThreadLink: ((String) -> Unit)? = null,
    biometricPolicy: (InlineApprovalPayload) -> Boolean = ::approvalRequiresBiometric,
) {
    val plan = resolveThreadFeedRowPlan(item = item, hasStreamingDelta = streamingState != null)

    if (!plan.hasStructuredPayloads) {
        if (plan.isUserBubble) {
            UserMessageBubble(
                item = item,
                streamingState = streamingState,
                onCopyCode = onCopyCode,
                onOpenThreadLink = onOpenThreadLink,
            )
        } else {
            OpenCanvasMessage(
                item = item,
                streamingState = streamingState,
                onCopyCode = onCopyCode,
                onOpenThreadLink = onOpenThreadLink,
            )
        }
        return
    }

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (plan.showBody || plan.showAttachments) {
            if (plan.isUserBubble) {
                UserMessageBubble(
                    item = item,
                    streamingState = streamingState,
                    onCopyCode = onCopyCode,
                    onOpenThreadLink = onOpenThreadLink,
                )
            } else {
                OpenCanvasMessage(
                    item = item,
                    streamingState = streamingState,
                    onCopyCode = onCopyCode,
                    onOpenThreadLink = onOpenThreadLink,
                )
            }
        }

        item.toolCall?.let { tool ->
            ToolCallCard(
                tool = tool,
                expanded = isToolExpanded,
                onToggleExpanded = onToggleToolExpanded,
            )
        }
        item.diff?.let { diff ->
            DiffPreviewCard(diff = diff)
        }
        item.approval?.let { approval ->
            val approvalId = approval.approvalId
            InlineApprovalCard(
                item = item,
                approval = approval,
                onRespond = { approve -> onRespondApproval(approvalId, approve) },
                isSubmitting = approvalId in inFlightActionIds,
                errorMessage = actionErrors[approvalId],
                requiresBiometric = biometricPolicy(approval),
            )
        }
        item.ask?.let { ask ->
            val askId = ask.askId
            InlineAskCard(
                item = item,
                ask = ask,
                draftAnswer = draftAskAnswer,
                onDraftChange = { value -> onAskDraftChange(askId, value) },
                onSubmit = { explicit -> onSubmitAskAnswer(askId, explicit) },
                isSubmitting = askId in inFlightActionIds,
                errorMessage = actionErrors[askId],
            )
        }
    }
}

/**
 * Assistant and system prose renders directly on the open transparent L1-Flat canvas with zero
 * outer bordered card wrapper (DESIGN.md §2 Surface Decision Tree, §3.4 NO 1).
 */
@Composable
private fun OpenCanvasMessage(
    item: ThreadFeedItem,
    streamingState: State<String>?,
    onCopyCode: (String) -> Unit,
    onOpenThreadLink: ((String) -> Unit)?,
) {
    val colors = GoatTheme.colors
    val isSystem = item.kind == ThreadMessageKind.SYSTEM
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = item.authorLabel,
                style = MaterialTheme.typography.labelMedium,
                color = colors.foregroundMuted,
            )
            Text(
                text = item.timestampLabel,
                style = GoatTokens.TabularNumericStyle,
                color = colors.foregroundTertiary,
            )
        }

        if (item.attachments.isNotEmpty()) {
            ThreadAttachmentStrip(attachments = item.attachments)
        }

        if (streamingState != null) {
            StreamingBodyLeaf(
                baseBody = item.body,
                streamingState = streamingState,
                onCopyCode = onCopyCode,
                onOpenThreadLink = onOpenThreadLink,
                inCardContainer = false,
            )
        } else if (item.body.isNotBlank()) {
            MarkdownMessageBody(
                markdown = item.body,
                onCopyCode = onCopyCode,
                onOpenThreadLink = onOpenThreadLink,
                inCardContainer = false,
                mutedProse = isSystem,
            )
        }
    }
}

/**
 * User utterances render as a trailing-aligned L2-Bubble (14dp radius, max ~85% width, neutral
 * matte surface with uniform 1dp hairline rim per DESIGN.md §2 & §3.4 YES 3).
 */
@Composable
private fun UserMessageBubble(
    item: ThreadFeedItem,
    streamingState: State<String>?,
    onCopyCode: (String) -> Unit,
    onOpenThreadLink: ((String) -> Unit)?,
) {
    val colors = GoatTheme.colors
    BoxWithConstraints(
        modifier = Modifier.fillMaxWidth(),
        contentAlignment = Alignment.CenterEnd,
    ) {
        val maxBubbleWidth = maxWidth * USER_BUBBLE_MAX_WIDTH_FRACTION
        Surface(
            shape = RoundedCornerShape(USER_BUBBLE_RADIUS),
            color = colors.groupedCard,
            border = BorderStroke(GoatTokens.BorderWidth, colors.border),
            modifier = Modifier.widthIn(max = maxBubbleWidth),
        ) {
            Column(
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = item.authorLabel,
                        style = MaterialTheme.typography.labelMedium,
                        color = colors.foregroundMuted,
                    )
                    Text(
                        text = item.timestampLabel,
                        style = GoatTokens.TabularNumericStyle,
                        color = colors.foregroundTertiary,
                    )
                }

                if (item.attachments.isNotEmpty()) {
                    ThreadAttachmentStrip(attachments = item.attachments)
                }

                if (streamingState != null) {
                    StreamingBodyLeaf(
                        baseBody = item.body,
                        streamingState = streamingState,
                        onCopyCode = onCopyCode,
                        onOpenThreadLink = onOpenThreadLink,
                        inCardContainer = true,
                    )
                } else if (item.body.isNotBlank()) {
                    MarkdownMessageBody(
                        markdown = item.body,
                        onCopyCode = onCopyCode,
                        onOpenThreadLink = onOpenThreadLink,
                        inCardContainer = true,
                    )
                }
            }
        }
    }
}

@Composable
private fun ThreadAttachmentStrip(attachments: List<ComposerAttachment>) {
    val colors = GoatTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        attachments.forEach { attachment ->
            Box(
                modifier = Modifier
                    .background(
                        color = colors.card,
                        shape = RoundedCornerShape(8.dp),
                    )
                    .padding(horizontal = 10.dp, vertical = 5.dp)
                    .semantics {
                        contentDescription = "${attachment.kind.label} attachment: ${attachment.name}"
                    },
            ) {
                Text(
                    text = "${attachment.kind.label}: ${attachment.name}",
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * Explicit loading / error + Retry status card for thread feed loading boundaries (`UX-STATE-01`).
 */
@Composable
internal fun ThreadFeedStatusCard(
    loadState: ThreadFeedLoadState,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = GoatTheme.colors
    when (loadState) {
        ThreadFeedLoadState.Ready -> Unit
        ThreadFeedLoadState.Loading -> Surface(
            shape = RoundedCornerShape(FEED_CARD_RADIUS),
            color = colors.card,
            border = BorderStroke(GoatTokens.BorderWidth, colors.border),
            modifier = modifier
                .fillMaxWidth()
                .semantics {
                    liveRegion = LiveRegionMode.Polite
                    contentDescription = "Loading thread messages"
                },
        ) {
            Row(
                modifier = Modifier.padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                CircularProgressIndicator(
                    color = colors.foreground,
                    strokeWidth = 2.dp,
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    text = "Loading thread…",
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.foregroundMuted,
                )
            }
        }
        is ThreadFeedLoadState.Error -> Surface(
            shape = RoundedCornerShape(FEED_CARD_RADIUS),
            color = colors.card,
            border = BorderStroke(GoatTokens.BorderWidth, colors.border),
            modifier = modifier.fillMaxWidth(),
        ) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    text = "Unable to load thread",
                    style = MaterialTheme.typography.titleMedium,
                    color = colors.foreground,
                )
                Text(
                    text = loadState.message,
                    style = MaterialTheme.typography.bodySmall,
                    color = colors.danger,
                )
                Button(
                    onClick = onRetry,
                    shape = RoundedCornerShape(10.dp),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = colors.primary,
                        contentColor = colors.onPrimary,
                    ),
                    modifier = Modifier
                        .heightIn(min = GoatTokens.MinTouchTarget)
                        .semantics { contentDescription = "Retry loading thread" },
                ) {
                    Text(text = "Retry", style = MaterialTheme.typography.labelLarge)
                }
            }
        }
    }
}

/**
 * Leaf composable isolating high-frequency streaming token reads so parent feed rows do not
 * recompose on every incoming delta. Intentionally omits `animateItem()`.
 */
@Composable
private fun StreamingBodyLeaf(
    baseBody: String,
    streamingState: State<String>,
    onCopyCode: (String) -> Unit,
    onOpenThreadLink: ((String) -> Unit)?,
    inCardContainer: Boolean,
) {
    val delta = streamingState.value
    val combined = if (delta.isEmpty()) baseBody else baseBody + delta
    Box(
        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
    ) {
        MarkdownMessageBody(
            markdown = combined,
            onCopyCode = onCopyCode,
            onOpenThreadLink = onOpenThreadLink,
            inCardContainer = inCardContainer,
        )
    }
}

@Composable
private fun MarkdownMessageBody(
    markdown: String,
    onCopyCode: (String) -> Unit,
    onOpenThreadLink: ((String) -> Unit)? = null,
    inCardContainer: Boolean = false,
    mutedProse: Boolean = false,
) {
    val colors = GoatTheme.colors
    val clipboard = LocalClipboardManager.current
    val blocks = remember(markdown) { parseMarkdownBlocks(markdown) }
    val inlineContent = remember(colors) { threadRefInlineContent(colors) }
    val proseColor = if (mutedProse) colors.foregroundMuted else colors.foreground

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        blocks.forEach { block ->
            when (block) {
                is MarkdownBlock.Heading -> {
                    val headingStyle = when (block.level) {
                        1 -> MaterialTheme.typography.headlineSmall
                        2 -> MaterialTheme.typography.titleLarge
                        else -> MaterialTheme.typography.titleMedium
                    }
                    Text(
                        text = styleInlineMarkdown(block.text, onOpenThreadLink),
                        inlineContent = inlineContent,
                        style = headingStyle,
                        color = proseColor,
                    )
                }
                is MarkdownBlock.Bullet -> Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        text = "•",
                        style = MaterialTheme.typography.bodyLarge,
                        color = colors.foregroundMuted,
                    )
                    Text(
                        text = styleInlineMarkdown(block.text, onOpenThreadLink),
                        inlineContent = inlineContent,
                        style = MaterialTheme.typography.bodyLarge,
                        color = proseColor,
                        modifier = Modifier.weight(1f),
                    )
                }
                is MarkdownBlock.Paragraph -> Text(
                    text = styleInlineMarkdown(block.text, onOpenThreadLink),
                    inlineContent = inlineContent,
                    style = MaterialTheme.typography.bodyLarge,
                    color = proseColor,
                )
                is MarkdownBlock.CodeBlock -> CodeBlockCard(
                    language = block.language,
                    code = block.code,
                    inCardContainer = inCardContainer,
                    onCopy = {
                        clipboard.setText(AnnotatedString(block.code))
                        onCopyCode(block.code)
                    },
                )
            }
        }
    }
}

@Composable
private fun CodeBlockCard(
    language: String?,
    code: String,
    inCardContainer: Boolean,
    onCopy: () -> Unit,
) {
    val colors = GoatTheme.colors
    val label = language ?: "code"
    val innerContent: @Composable () -> Unit = {
        Column(modifier = Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 12.dp, end = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = label,
                    style = MaterialTheme.typography.labelMedium,
                    color = colors.foregroundMuted,
                )
                IconButton(
                    onClick = onCopy,
                    modifier = Modifier.size(GoatTokens.MinTouchTarget),
                ) {
                    Icon(
                        imageVector = Icons.Outlined.ContentCopy,
                        contentDescription = "Copy $label snippet",
                        tint = colors.foregroundMuted,
                        modifier = Modifier.size(16.dp),
                    )
                }
            }
            HorizontalDivider(thickness = GoatTokens.BorderWidth, color = colors.divider)
            Text(
                text = code,
                style = GoatTokens.MonoStyle,
                color = colors.foreground,
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(12.dp),
            )
        }
    }

    if (inCardContainer) {
        // Inside a bordered user bubble, use a borderless tonal well so we never stack box-in-box.
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(colors.card, RoundedCornerShape(10.dp)),
        ) {
            innerContent()
        }
    } else {
        Surface(
            shape = RoundedCornerShape(FEED_CARD_RADIUS),
            color = colors.card,
            border = BorderStroke(GoatTokens.BorderWidth, colors.border),
            modifier = Modifier.fillMaxWidth(),
        ) {
            innerContent()
        }
    }
}

@Composable
private fun styleInlineMarkdown(
    raw: String,
    onOpenThreadLink: ((String) -> Unit)? = null,
): AnnotatedString {
    val colors = GoatTheme.colors
    return remember(raw, colors, onOpenThreadLink) {
        buildInlineMarkdownAnnotatedString(
            raw = raw,
            colors = colors,
            onOpenThreadLink = onOpenThreadLink,
        )
    }
}

private fun threadRefInlineContent(colors: GoatColorTokens): Map<String, InlineTextContent> = mapOf(
    THREAD_REF_ICON_INLINE_ID to InlineTextContent(
        placeholder = Placeholder(
            width = 14.sp,
            height = 14.sp,
            placeholderVerticalAlign = PlaceholderVerticalAlign.TextCenter,
        ),
    ) {
        Icon(
            imageVector = Icons.Outlined.ChatBubbleOutline,
            contentDescription = "Thread reference",
            tint = colors.foregroundMuted,
            modifier = Modifier.size(13.dp),
        )
    },
)

/**
 * Strips trailing unbalanced punctuation (`.,;:!?)]`) from a bare URL while preserving balanced
 * parentheses and brackets inside URL paths such as Wikipedia links.
 */
internal fun trimTrailingUnbalancedUrlPunctuation(rawUrl: String): Pair<String, String> {
    var end = rawUrl.length
    while (end > 0) {
        val last = rawUrl[end - 1]
        when {
            last in ALWAYS_STRIP_TRAILING_URL_PUNCT -> end--
            last == ')' -> {
                val sub = rawUrl.substring(0, end)
                val opens = sub.count { it == '(' }
                val closes = sub.count { it == ')' }
                if (closes > opens) end-- else break
            }
            last == ']' -> {
                val sub = rawUrl.substring(0, end)
                val opens = sub.count { it == '[' }
                val closes = sub.count { it == ']' }
                if (closes > opens) end-- else break
            }
            else -> break
        }
    }
    return rawUrl.substring(0, end) to rawUrl.substring(end)
}

internal fun parseThreadRefId(href: String): String? =
    THREAD_LINK_HREF_REGEX.matchEntire(href)?.groupValues?.getOrNull(1)

/**
 * Pure single-pass inline Markdown tokenizer supporting inline code, Markdown links (with balanced
 * destination parens), bare HTTP/HTTPS URLs (with unbalanced trailing punctuation stripped),
 * `goat-thread://` / `t3-thread://` references, `**bold**`, `*italic*`, and `~~strikethrough~~`
 * (single-tilde disabled per DESIGN.md §9).
 */
internal fun parseInlineMarkdownTokens(raw: String): List<InlineMarkdownToken> {
    if (raw.isEmpty()) return emptyList()
    val tokens = mutableListOf<InlineMarkdownToken>()
    val textBuffer = StringBuilder()

    fun flushText() {
        if (textBuffer.isNotEmpty()) {
            tokens += InlineMarkdownToken.Text(textBuffer.toString())
            textBuffer.setLength(0)
        }
    }

    var i = 0
    val len = raw.length
    while (i < len) {
        val ch = raw[i]

        // 1. Inline code: `code`
        if (ch == '`') {
            val close = raw.indexOf('`', startIndex = i + 1)
            if (close > i + 1 && !raw.substring(i + 1, close).contains('\n')) {
                flushText()
                tokens += InlineMarkdownToken.Code(raw.substring(i + 1, close))
                i = close + 1
                continue
            }
        }

        // 2. Markdown link: [label](url) or [label](<url>)
        if (ch == '[') {
            val parsedLink = tryParseMarkdownLink(raw, i)
            if (parsedLink != null) {
                flushText()
                val (label, dest, nextIndex) = parsedLink
                val threadId = parseThreadRefId(dest)
                when {
                    threadId != null -> tokens += InlineMarkdownToken.ThreadRef(
                        label = label,
                        href = dest,
                        threadId = threadId,
                    )
                    SAFE_EXTERNAL_URL_REGEX.matches(dest) -> tokens += InlineMarkdownToken.Link(
                        label = label,
                        url = dest,
                    )
                    else -> textBuffer.append(label)
                }
                i = nextIndex
                continue
            }
        }

        // 3. Bold: **text**
        if (ch == '*' && i + 1 < len && raw[i + 1] == '*') {
            val close = findClosingDelimiter(raw, startContent = i + 2, delimiter = "**")
            if (close != -1) {
                flushText()
                tokens += InlineMarkdownToken.Bold(raw.substring(i + 2, close))
                i = close + 2
                continue
            }
        }

        // 4. Double-tilde strikethrough: ~~text~~ (single tilde intentionally stays literal)
        if (ch == '~' && i + 1 < len && raw[i + 1] == '~') {
            val close = findClosingDelimiter(raw, startContent = i + 2, delimiter = "~~")
            if (close != -1) {
                flushText()
                tokens += InlineMarkdownToken.Strikethrough(raw.substring(i + 2, close))
                i = close + 2
                continue
            }
        }

        // 5. Italic: *text* (non-whitespace flanking, not starting with **)
        if (ch == '*' && (i + 1 >= len || raw[i + 1] != '*')) {
            val close = findClosingSingleStar(raw, startContent = i + 1)
            if (close != -1) {
                flushText()
                tokens += InlineMarkdownToken.Italic(raw.substring(i + 1, close))
                i = close + 1
                continue
            }
        }

        // 6. Bare URL or bare goat-thread:// / t3-thread:// reference
        val precededByWord = i > 0 && raw[i - 1].isLetterOrDigit()
        if (!precededByWord && (ch == 'h' || ch == 'g' || ch == 't')) {
            val match = BARE_URL_OR_THREAD_REGEX.matchAt(raw, i)
            if (match != null) {
                val (cleanUrl, _) = trimTrailingUnbalancedUrlPunctuation(match.value)
                if (cleanUrl.isNotEmpty()) {
                    val threadId = parseThreadRefId(cleanUrl)
                    if (threadId != null) {
                        flushText()
                        tokens += InlineMarkdownToken.ThreadRef(
                            label = threadId,
                            href = cleanUrl,
                            threadId = threadId,
                        )
                        i += cleanUrl.length
                        continue
                    } else if (SAFE_EXTERNAL_URL_REGEX.matches(cleanUrl)) {
                        flushText()
                        tokens += InlineMarkdownToken.Link(
                            label = cleanUrl,
                            url = cleanUrl,
                        )
                        i += cleanUrl.length
                        continue
                    }
                }
            }
        }

        textBuffer.append(ch)
        i++
    }

    flushText()
    return tokens
}

private data class ParsedMarkdownLink(
    val label: String,
    val destination: String,
    val nextIndex: Int,
)

private fun tryParseMarkdownLink(raw: String, openBracket: Int): ParsedMarkdownLink? {
    val len = raw.length
    val closeBracket = raw.indexOf(']', startIndex = openBracket + 1)
    if (closeBracket <= openBracket + 1 || closeBracket + 1 >= len || raw[closeBracket + 1] != '(') {
        return null
    }
    val label = raw.substring(openBracket + 1, closeBracket)
    if (label.contains('\n')) return null

    var pos = closeBracket + 2
    if (pos >= len) return null

    // Angle-bracket destination: [label](<url>)
    if (raw[pos] == '<') {
        val closeAngle = raw.indexOf('>', startIndex = pos + 1)
        if (closeAngle <= pos + 1 || closeAngle + 1 >= len || raw[closeAngle + 1] != ')') return null
        val dest = raw.substring(pos + 1, closeAngle).trim()
        if (dest.isEmpty() || dest.any { it.isWhitespace() }) return null
        return ParsedMarkdownLink(label = label, destination = dest, nextIndex = closeAngle + 2)
    }

    // Standard destination supporting balanced nested parentheses like Wikipedia links.
    val destStart = pos
    var parenDepth = 0
    while (pos < len) {
        val c = raw[pos]
        if (c.isWhitespace()) return null
        when (c) {
            '(' -> parenDepth++
            ')' -> {
                if (parenDepth == 0) {
                    val dest = raw.substring(destStart, pos)
                    if (dest.isEmpty()) return null
                    return ParsedMarkdownLink(label = label, destination = dest, nextIndex = pos + 1)
                }
                parenDepth--
            }
        }
        pos++
    }
    return null
}

private fun findClosingDelimiter(raw: String, startContent: Int, delimiter: String): Int {
    if (startContent >= raw.length || raw[startContent].isWhitespace()) return -1
    var search = startContent
    while (search < raw.length) {
        val idx = raw.indexOf(delimiter, startIndex = search)
        if (idx == -1) return -1
        if (raw.substring(startContent, idx).contains('\n')) return -1
        if (idx > startContent && !raw[idx - 1].isWhitespace()) {
            return idx
        }
        search = idx + delimiter.length
    }
    return -1
}

private fun findClosingSingleStar(raw: String, startContent: Int): Int {
    if (startContent >= raw.length || raw[startContent].isWhitespace()) return -1
    var i = startContent
    while (i < raw.length) {
        val c = raw[i]
        if (c == '\n') return -1
        if (c == '*') {
            val isDouble = (i + 1 < raw.length && raw[i + 1] == '*') ||
                (i > startContent && raw[i - 1] == '*')
            if (!isDouble && i > startContent && !raw[i - 1].isWhitespace()) {
                return i
            }
        }
        i++
    }
    return -1
}

internal fun buildInlineMarkdownAnnotatedString(
    raw: String,
    colors: GoatColorTokens,
    onOpenThreadLink: ((String) -> Unit)? = null,
): AnnotatedString = buildAnnotatedString {
    val tokens = parseInlineMarkdownTokens(raw)
    val externalLinkStyles = TextLinkStyles(
        style = SpanStyle(
            color = colors.link,
            textDecoration = TextDecoration.Underline,
        ),
    )
    // INLINE-THREAD-REF-01: unified neutral monochrome pill (never chromatic blue/underline).
    val threadRefLinkStyles = TextLinkStyles(
        style = SpanStyle(
            color = colors.foreground,
            background = colors.groupedCard,
            fontWeight = FontWeight.Medium,
            textDecoration = TextDecoration.None,
        ),
    )

    tokens.forEach { token ->
        when (token) {
            is InlineMarkdownToken.Text -> append(token.text)
            is InlineMarkdownToken.Code -> {
                pushStyle(
                    SpanStyle(
                        fontFamily = FontFamily.Monospace,
                        background = colors.groupedCard,
                        color = colors.foreground,
                    ),
                )
                append(token.code)
                pop()
            }
            is InlineMarkdownToken.Bold -> {
                pushStyle(SpanStyle(fontWeight = FontWeight.SemiBold))
                append(token.text)
                pop()
            }
            is InlineMarkdownToken.Italic -> {
                pushStyle(SpanStyle(fontStyle = FontStyle.Italic))
                append(token.text)
                pop()
            }
            is InlineMarkdownToken.Strikethrough -> {
                pushStyle(
                    SpanStyle(
                        textDecoration = TextDecoration.LineThrough,
                        color = colors.foregroundMuted,
                    ),
                )
                append(token.text)
                pop()
            }
            is InlineMarkdownToken.Link -> {
                withLink(
                    LinkAnnotation.Url(
                        url = token.url,
                        styles = externalLinkStyles,
                    ),
                ) {
                    append(token.label)
                }
            }
            is InlineMarkdownToken.ThreadRef -> {
                val listener = onOpenThreadLink?.let { handler ->
                    LinkInteractionListener { handler(token.threadId) }
                }
                withLink(
                    LinkAnnotation.Url(
                        url = token.href,
                        styles = threadRefLinkStyles,
                        linkInteractionListener = listener,
                    ),
                ) {
                    appendInlineContent(THREAD_REF_ICON_INLINE_ID, "\u200B")
                    append(" ${token.label} ")
                }
            }
        }
    }
}
