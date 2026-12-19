package si.goat.mobile.ui.adaptive

import org.junit.Assert.assertEquals
import org.junit.Test
import si.goat.mobile.navigation.GoatThreadRef

/** RN threadChipCopyTarget (packages/client-runtime/src/threadReference.ts:23-45); expected values come from RN's code. */
class ThreadReferenceCopyTest {
    private fun chip(threadId: String, title: String) = threadChipReference(GoatThreadRef("env-1", threadId), title)

    @Test
    fun copiesTheThreadAsAComposerContextChip() {
        assertEquals("[M3-B Android 4-screen interactive MVP](goat-context://v1/thread/thread_thread-m3b)", chip("thread-m3b", "M3-B Android 4-screen interactive MVP"))
    }

    @Test
    fun labelsDropBracketsAndLineBreaksAndFallBackToTheKind() {
        assertEquals("[Fix the build](goat-context://v1/thread/thread_abc-def-1-5986d2b1e3642390)", chip("abc def/1", "  [Fix] the\nbuild  "))
        assertEquals("[thread](goat-context://v1/thread/thread_x)", chip("x", ""))
    }

    @Test
    fun idsOutsideTheContextAlphabetGetASlugAndAnFnvHash() {
        assertEquals("[Remote work](goat-context://v1/thread/thread_-cd2c53f3d84521e0)", chip("é스레드", "Remote work"))
    }
}
