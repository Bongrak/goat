package si.goat.mobile.contactsheet

import android.content.ClipboardManager
import android.view.KeyEvent
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import si.goat.mobile.core.PreviewGoatCoreClient

/**
 * Pass-4 N5-109: Ctrl+[ goes through the same Back as the system (the open rail menu first, then the thread with its
 * stacked copies), and Ctrl+Shift+C copies the open thread as a composer-context chip with feedback
 * (RN HardwareKeyboardCommandProvider.tsx:159, 175-199, 205-215; client-runtime threadReference.ts).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [33])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class AdaptiveBackChordRobolectricTest {
    private val support = AdaptiveTestSupport()

    @After
    fun closeWindows() = support.closeWindows()

    @Test
    fun ctrlBracketGoesThroughBackAndCtrlShiftCCopiesTheThread() {
        val h = AdaptiveWorkspaceHarness(PreviewGoatCoreClient(), DpSize(1280.dp, 800.dp))
        val activity = support.launch(h)
        h.openThread()
        support.ui.settle()
        support.ui.click("Navigation")
        support.ui.assertShows("Close")
        support.chord(activity, KeyEvent.KEYCODE_LEFT_BRACKET)
        assertFalse(support.ui.describeClickables().contains("Close"))
        assertEquals(1, h.navigator.stack.size)

        // A copy of the same thread stacked on it leaves with it.
        h.navigator.push(checkNotNull(h.navigator.topRoute))
        support.ui.settle()
        assertEquals(2, h.navigator.stack.size)
        support.chord(activity, KeyEvent.KEYCODE_LEFT_BRACKET)
        assertTrue(h.navigator.stack.isEmpty())

        h.openThread()
        support.ui.settle()
        support.chord(activity, KeyEvent.KEYCODE_C, shift = true)
        val clipboard = activity.getSystemService(ClipboardManager::class.java)
        assertEquals(
            "[M3-B Android 4-screen interactive MVP](goat-context://v1/thread/thread_thread-m3b)",
            clipboard.primaryClip?.getItemAt(0)?.text?.toString(),
        )
        support.ui.assertShows("Thread copied")
    }
}
