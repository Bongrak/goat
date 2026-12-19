package si.goat.mobile.ui.adaptive

import si.goat.mobile.navigation.GoatThreadRef

/*
 * What Ctrl+Shift+C and the palette's "Copy PR link or thread" copy for an open thread: RN threadChipCopyTarget
 * (packages/client-runtime/src/threadReference.ts:23-45) with formatComposerContextReference and its helpers
 * (packages/shared/src/composerContextReferences.ts). The native thread summary carries no pull request URL, so
 * the PR-link branch of resolveThreadReferenceCopyTarget never applies.
 */

private const val CONTEXT_HREF_PREFIX = "goat-context://v1/"
private const val LABEL_MAX_CHARS = 200
private val CONTEXT_ID = Regex("^[a-z0-9_-]{1,128}$", RegexOption.IGNORE_CASE)
private val LABEL_BREAKS = Regex("[\\[\\]\\\\\r\n]")
// JavaScript's \s: ASCII and Unicode spaces, line and paragraph separators, and the byte order mark.
private val JS_SPACES = Regex("[\\s\\u00A0\\u1680\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000\\uFEFF]+")

/** The thread's composer-context chip, e.g. "[Fix the build](goat-context://v1/thread/thread_abc)". */
fun threadChipReference(ref: GoatThreadRef, title: String): String {
    val label = composerContextLabel(title, kind = "thread")
    val contextId = composerContextId("thread_" + ref.threadId)
    return "[" + label + "](" + CONTEXT_HREF_PREFIX + "thread/" + contextId + ")"
}

/** RN sanitizeComposerContextLabel: no brackets, backslashes or line breaks, one space between words, 200 UTF-16 units. */
internal fun composerContextLabel(label: String, kind: String): String {
    val normalized = label.replace(LABEL_BREAKS, " ").replace(JS_SPACES, " ").trim()
    var end = minOf(LABEL_MAX_CHARS, normalized.length)
    if (end == LABEL_MAX_CHARS && end < normalized.length &&
        normalized[end - 1].isHighSurrogate() && normalized[end].isLowSurrogate()
    ) {
        end -= 1
    }
    val cleaned = normalized.substring(0, end)
    return cleaned.ifEmpty { kind }
}

/** RN toComposerContextId: an id outside [a-z0-9_-]{1,128} becomes a 48-character slug and its FNV-1a hash. */
internal fun composerContextId(producerId: String): String {
    if (CONTEXT_ID.matches(producerId)) return producerId
    val slug = producerId.replace(Regex("[^a-z0-9_-]+", RegexOption.IGNORE_CASE), "-").trim('-').take(48)
    return slug.ifEmpty { "ctx" } + "-" + fnv1a64(producerId)
}

/** RN fnv1a64: two 32-bit FNV-1a passes over the UTF-16 units, forwards and backwards, as 16 hex digits. */
internal fun fnv1a64(value: String): String {
    var forward = 0x811c9dc5.toInt()
    var reverse = 0x9dc5811c.toInt()
    for (index in value.indices) {
        forward = (forward xor value[index].code) * 0x01000193
        reverse = (reverse xor value[value.length - 1 - index].code) * 0x01000193
    }
    return Integer.toHexString(forward).padStart(8, '0') + Integer.toHexString(reverse).padStart(8, '0')
}
