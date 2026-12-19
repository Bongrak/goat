package si.goat.mobile.ui.components

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.platform.LocalDensity
import si.goat.mobile.ui.theme.GoatLayout

/**
 * Lays [content] full height and floats [dock] over its bottom edge, so lists scroll beneath the
 * dock; [content] receives the bottom padding the dock covers. The dock is removed while the
 * keyboard is up, and [showDock] hides it on screens that have none.
 *
 * Mirrors the iOS phone shell (`WorkspaceShellView.swift:153-179`): the dock sits in a bottom
 * safe-area inset with 14pt side and 6pt vertical padding, without a backing, and is not shown while
 * the keyboard is visible (RN `WorkspaceMuseDock.tsx:143`). Replaces a `Scaffold` bottom bar and
 * FAB. Android: the dock pads itself past the navigation bar, and with no dock the content gets the
 * navigation bar inset as its bottom padding (edge to edge).
 */
@Composable
fun GoatFloatingDockLayout(
    dock: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    showDock: Boolean = true,
    content: @Composable (contentPadding: PaddingValues) -> Unit,
) {
    // The keyboard's real height decides: isImeVisible reads true until the window first
    // receives insets, which would hide the dock on a fresh window.
    val keyboardUp = WindowInsets.ime.getBottom(LocalDensity.current) > 0
    val dockVisible = showDock && !keyboardUp
    val navigationBars = WindowInsets.navigationBars
    SubcomposeLayout(modifier = modifier) { constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val dockPlaceables = if (dockVisible) {
            subcompose(DockSlot) {
                Box(
                    modifier = Modifier
                        .windowInsetsPadding(navigationBars.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
                        .padding(horizontal = GoatLayout.DockHorizontalInset, vertical = GoatLayout.DockVerticalInset),
                ) { dock() }
            }.map { it.measure(loose) }
        } else {
            emptyList()
        }
        val dockHeight = dockPlaceables.maxOfOrNull { it.height } ?: 0
        val bottomPadding = if (dockVisible) dockHeight else navigationBars.getBottom(this)
        val contentPadding = PaddingValues(bottom = bottomPadding.toDp())
        val contentPlaceables = subcompose(ContentSlot) { content(contentPadding) }.map { it.measure(constraints) }
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        layout(width, height) {
            contentPlaceables.forEach { it.place(0, 0) }
            dockPlaceables.forEach { it.place((width - it.width) / 2, height - it.height) }
        }
    }
}

private object DockSlot
private object ContentSlot
