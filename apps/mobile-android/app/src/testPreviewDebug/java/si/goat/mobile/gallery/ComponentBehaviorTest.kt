package si.goat.mobile.gallery

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Inbox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.unit.dp
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import si.goat.mobile.ui.components.GoatCapsuleDock
import si.goat.mobile.ui.components.GoatChip
import si.goat.mobile.ui.components.GoatComposerAttachButton
import si.goat.mobile.ui.components.GoatComposerCapsule
import si.goat.mobile.ui.components.GoatComposerFieldText
import si.goat.mobile.ui.components.GoatComposerSendButton
import si.goat.mobile.ui.components.GoatEmptyState
import si.goat.mobile.ui.components.GoatErrorState
import si.goat.mobile.ui.components.GoatSegmentedControl
import si.goat.mobile.ui.components.GoatSwitch
import si.goat.mobile.ui.components.GoatSwitchRow
import si.goat.mobile.ui.components.GoatTextField

/**
 * Layout under constraint and the newer shared pieces: equal-slot controls keep 48dp at narrow
 * widths, the composer keeps room for the editor and its rail under tight width and height, and the
 * inputs, switches and state views expose the right TalkBack semantics. One test method for the
 * same Robolectric reason as [ComponentSemanticsTest].
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ComponentBehaviorTest {

    private val host = ComponentHost()

    @After
    fun tearDown() = host.close()

    private fun show(content: @Composable () -> Unit) = host.show(darkTheme = true, content = content)

    private fun SemanticsNode.labels(): List<String> =
        config.getOrNull(SemanticsProperties.ContentDescription).orEmpty() +
            config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }
    private fun SemanticsNode.widthDp(): Float = boundsInRoot.width / host.density
    // Laid-out width: a slot scrolled partly out of view still has its full touch target.
    private fun SemanticsNode.layoutWidthDp(): Float = size.width / host.density
    private fun SemanticsNode.heightDp(): Float = boundsInRoot.height / host.density
    private fun SemanticsNode.bottomDp(): Float = boundsInRoot.bottom / host.density
    private fun SemanticsNode.click() {
        assertTrue("click not handled", config[SemanticsActions.OnClick].action!!.invoke())
        host.settle(200)
    }

    private fun node(label: String): SemanticsNode =
        host.nodes().firstOrNull { n -> n.labels().any { it == label } }
            ?: throw AssertionError("no node '$label' in ${host.nodes().map { it.labels() }}")

    @Test
    fun constrainedLayoutsAndNewerPiecesBehave() {
        segmentedControlAndDockKeepTouchTargetsWhenNarrow()
        compactComposerKeepsRoomForTheEditor()
        expandedComposerKeepsItsRailInsideABoundedHeight()
        dockAnnouncesTheAttentionDot()
        textFieldsExposeErrorAndPassword()
        switchesAreSwitchesAndToggle()
        stateViewsHaveHeadingsAndActions()
    }

    private fun segmentedControlAndDockKeepTouchTargetsWhenNarrow() {
        show {
            Box(Modifier.width(200.dp)) {
                GoatSegmentedControl(listOf("Files", "Memory", "Notes", "Media", "Usage"), selectedIndex = 0, onSelect = {})
            }
        }
        val segments = host.nodes().filter { it.config.getOrNull(SemanticsProperties.Role) == Role.Tab }
        assertEquals(5, segments.size)
        segments.forEach { assertTrue("segment ${it.labels()} is ${it.layoutWidthDp()}dp", it.layoutWidthDp() >= 47.5f) }
        show { Box(Modifier.width(150.dp)) { GoatCapsuleDock(items = dockItems(), selectedKey = "bots", onSelect = {}) } }
        val tabs = host.nodes().filter { it.config.getOrNull(SemanticsProperties.Role) == Role.Tab }
        assertEquals(4, tabs.size)
        tabs.forEach { assertTrue("dock tab ${it.labels()} is ${it.layoutWidthDp()}dp", it.layoutWidthDp() >= 47.5f) }
    }

    private fun compactComposerKeepsRoomForTheEditor() {
        show {
            Box(Modifier.width(240.dp)) {
                GoatComposerCapsule(
                    leading = { GoatComposerAttachButton(onClick = {}) },
                    field = { GoatComposerFieldText(value = "", onValueChange = {}, placeholder = "Message") },
                    trailing = {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            GoatChip(label = "Claude Opus 5.5 · Extra high reasoning · Full access", onClick = {})
                            GoatComposerSendButton(canSend = false, isRunning = false, onSend = {}, onStop = {})
                        }
                    },
                )
            }
        }
        val field = node("Message")
        assertTrue("editor is ${field.widthDp()}dp wide", field.widthDp() >= 79.5f)
    }

    private fun expandedComposerKeepsItsRailInsideABoundedHeight() {
        val longDraft = (1..12).joinToString("\n") { "Line $it of a long draft" }
        show {
            Box(Modifier.width(320.dp).height(160.dp)) {
                GoatComposerCapsule(
                    expanded = true,
                    leading = { GoatComposerAttachButton(onClick = {}) },
                    field = { GoatComposerFieldText(value = longDraft, onValueChange = {}, placeholder = "Message") },
                    trailing = { GoatComposerSendButton(canSend = true, isRunning = false, onSend = {}, onStop = {}) },
                )
            }
        }
        val send = node("Send message")
        val attach = node("Add attachment")
        assertTrue("send bottom ${send.bottomDp()}dp is inside 160dp", send.bottomDp() <= 160.5f)
        assertTrue("attach bottom ${attach.bottomDp()}dp is inside 160dp", attach.bottomDp() <= 160.5f)
        assertTrue(send.heightDp() >= 47.5f)
    }

    private fun dockAnnouncesTheAttentionDot() {
        show { GoatCapsuleDock(items = dockItems(), selectedKey = "bots", onSelect = {}) }
        assertEquals("Needs attention", node("Inbox, 3 waiting").config.getOrNull(SemanticsProperties.StateDescription))
        assertEquals(null, node("Bots").config.getOrNull(SemanticsProperties.StateDescription))
    }

    private fun textFieldsExposeErrorAndPassword() {
        var text by mutableStateOf("")
        show {
            GoatTextField(value = text, onValueChange = { text = it }, placeholder = "Branch name", errorMessage = "Branch exists")
            GoatTextField(value = "secret", onValueChange = {}, placeholder = "Passphrase", secure = true)
        }
        val branch = node("Branch name")
        assertEquals("Branch exists", branch.config.getOrNull(SemanticsProperties.Error))
        assertTrue(branch.heightDp() >= 47.5f)
        branch.config[SemanticsActions.SetText].action!!.invoke(androidx.compose.ui.text.AnnotatedString("dev"))
        host.settle(200)
        assertEquals("dev", text)
        assertNotNull(node("Passphrase").config.getOrNull(SemanticsProperties.Password))
    }

    private fun switchesAreSwitchesAndToggle() {
        var amend by mutableStateOf(false)
        var notify by mutableStateOf(true)
        show {
            GoatSwitch(checked = amend, onCheckedChange = { amend = it }, contentDescription = "Amend")
            GoatSwitchRow(title = "Finished runs", checked = notify, onCheckedChange = { notify = it })
        }
        val switch = node("Amend")
        assertEquals(Role.Switch, switch.config.getOrNull(SemanticsProperties.Role))
        assertEquals(ToggleableState.Off, switch.config.getOrNull(SemanticsProperties.ToggleableState))
        assertTrue(switch.widthDp() >= 47.5f && switch.heightDp() >= 47.5f)
        switch.click()
        assertEquals(true, amend)
        assertEquals(ToggleableState.On, node("Amend").config.getOrNull(SemanticsProperties.ToggleableState))
        val row = node("Finished runs")
        assertEquals(Role.Switch, row.config.getOrNull(SemanticsProperties.Role))
        assertEquals(ToggleableState.On, row.config.getOrNull(SemanticsProperties.ToggleableState))
        row.click()
        assertEquals(false, notify)
        // The row is one switch: its inner track adds no second toggle node.
        assertEquals(2, host.nodes().count { it.config.getOrNull(SemanticsProperties.Role) == Role.Switch })
    }

    private fun stateViewsHaveHeadingsAndActions() {
        var retried = 0
        var acted = 0
        show {
            GoatErrorState(title = "Could not load", message = "Try again.", onRetry = { retried++ })
            GoatEmptyState(
                icon = Icons.Rounded.Inbox,
                title = "Nothing needs you",
                subtitle = "All clear.",
                actionLabel = "Open threads",
                onAction = { acted++ },
            )
        }
        assertNotNull(node("Could not load").config.getOrNull(SemanticsProperties.Heading))
        assertNotNull(node("Nothing needs you").config.getOrNull(SemanticsProperties.Heading))
        node("Retry").click()
        node("Open threads").click()
        assertEquals(1, retried)
        assertEquals(1, acted)
    }
}
