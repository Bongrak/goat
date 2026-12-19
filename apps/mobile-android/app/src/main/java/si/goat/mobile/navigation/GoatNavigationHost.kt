package si.goat.mobile.navigation

import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.SaveableStateHolder
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.ViewModelStoreOwner
import androidx.lifecycle.viewmodel.compose.LocalViewModelStoreOwner
import kotlin.coroutines.cancellation.CancellationException
import si.goat.mobile.ui.theme.GoatTheme

private const val HOME_KEY = "goat-home"

/**
 * Draws RN's Android root stack: Home (the workspace, always composed underneath, as RN keeps it mounted),
 * the topmost card or full-screen modal over it, and the sheets above that. Each entry keeps its
 * rememberSaveable state and its own view models while it is on the stack. System Back and the predictive
 * back gesture pop one entry; a cancelled gesture leaves the stack as it was.
 */
@Composable
fun GoatNavigationHost(
    navigator: GoatNavigator,
    modifier: Modifier = Modifier,
    home: @Composable () -> Unit,
) {
    val stack = navigator.stack
    val holder = rememberSaveableStateHolder()
    val liveKeys = stack.mapTo(HashSet()) { it.key }
    val composedKeys = remember { HashSet<Long>() }
    LaunchedEffect(liveKeys) {
        (composedKeys - liveKeys).forEach { holder.removeState(it) }
        composedKeys.retainAll(liveKeys)
        composedKeys.addAll(liveKeys)
    }

    val opaqueIndex = stack.indexOfLast { it.route.presentation !is GoatRoutePresentation.FormSheet }
    val top = stack.getOrNull(opaqueIndex)
    val below = stack.take(opaqueIndex.coerceAtLeast(0)).lastOrNull { it.route.presentation !is GoatRoutePresentation.FormSheet }
    val sheets = stack.drop(opaqueIndex + 1)
    var backProgress by remember { mutableFloatStateOf(0f) }
    var poppedByGesture by remember { mutableStateOf(false) }
    LaunchedEffect(top?.key) { poppedByGesture = false }

    CompositionLocalProvider(LocalGoatNavigator provides navigator) {
        Box(modifier.fillMaxSize()) {
            Box(Modifier.fillMaxSize().then(if (top != null) Modifier.clearAndSetSemantics {} else Modifier)) {
                holder.SaveableStateProvider(HOME_KEY) { home() }
            }
            // While the back gesture runs, the screen it returns to shows under the moving card.
            if (top != null && backProgress > 0f && below != null) {
                EntryContent(below, navigator, holder, fill = true)
            }
            AnimatedContent(
                targetState = top,
                contentKey = { it?.key },
                transitionSpec = { stackTransition(skip = poppedByGesture) },
                label = "goat-stack",
            ) { entry ->
                if (entry != null) {
                    Box(
                        Modifier.fillMaxSize().graphicsLayer {
                            if (entry.key == top?.key && backProgress > 0f) {
                                // Material predictive back for an in-app page: the page shrinks and moves aside.
                                val scale = 1f - 0.1f * backProgress
                                scaleX = scale
                                scaleY = scale
                                translationX = size.width * 0.05f * backProgress
                            }
                        },
                    ) {
                        EntryContent(entry, navigator, holder, fill = true)
                    }
                }
            }
            sheets.forEach { entry ->
                key(entry.key) {
                    GoatDetentSheet(
                        presentation = entry.route.presentation as GoatRoutePresentation.FormSheet,
                        title = entry.route.title,
                        onDismissed = { navigator.dismissEntry(entry.key) },
                    ) {
                        EntryContent(entry, navigator, holder, fill = false)
                    }
                }
            }
        }
        // Declared after Home so it outranks the workspace's own Back rules while a page is open.
        PredictiveBackHandler(enabled = top != null && sheets.isEmpty()) { events ->
            try {
                events.collect { backProgress = it.progress }
                poppedByGesture = true
                navigator.goBack()
                backProgress = 0f
            } catch (cancelled: CancellationException) {
                backProgress = 0f
                throw cancelled
            }
        }
    }
}

@Composable
private fun EntryContent(entry: GoatStackEntry, navigator: GoatNavigator, holder: SaveableStateHolder, fill: Boolean) {
    val owner = remember(entry.key) {
        object : ViewModelStoreOwner {
            override val viewModelStore: ViewModelStore = navigator.state.viewModelStore(entry.key)
        }
    }
    CompositionLocalProvider(LocalViewModelStoreOwner provides owner) {
        holder.SaveableStateProvider(entry.key) {
            if (fill) {
                Box(Modifier.fillMaxSize().background(GoatTheme.colors.screen)) { navigator.registry.Content(entry.route) }
            } else {
                navigator.registry.Content(entry.route)
            }
        }
    }
}

/**
 * RN's Android stack transitions (stackTransitionOptions.ts): cards slide, Settings has no animation,
 * full-screen modals fade up from the bottom. A pop finished by the back gesture does not animate again.
 */
private fun AnimatedContentTransitionScope<GoatStackEntry?>.stackTransition(skip: Boolean): ContentTransform {
    val pushing = (targetState?.key ?: 0L) > (initialState?.key ?: 0L)
    val moving = (if (pushing) targetState else initialState)?.route?.presentation
    val none = EnterTransition.None togetherWith ExitTransition.None
    val transform = when {
        skip -> none
        moving is GoatRoutePresentation.Card && !moving.animated -> none
        moving is GoatRoutePresentation.FullScreenModal -> if (pushing) {
            (slideInVertically { it / 10 } + fadeIn()) togetherWith ExitTransition.KeepUntilTransitionsFinished
        } else {
            EnterTransition.None togetherWith (slideOutVertically { it / 10 } + fadeOut())
        }
        pushing -> slideInHorizontally { it } togetherWith slideOutHorizontally { -it / 4 }
        else -> slideInHorizontally { -it / 4 } togetherWith slideOutHorizontally { it }
    }
    transform.targetContentZIndex = if (pushing) 1f else -1f
    return transform
}
