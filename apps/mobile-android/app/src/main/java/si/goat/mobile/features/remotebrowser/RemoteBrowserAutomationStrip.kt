package si.goat.mobile.features.remotebrowser

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

/** Feed projection supplied by the host, including computer-use history as well as current runs. */
data class AutomationActivity(
    val status: String,
    val computerUse: Boolean,
    val target: String? = null,
    val sourceThreadId: String? = null,
    val threadId: String? = null,
)
data class AutomationFeedEntry(val activities: List<AutomationActivity>)
data class ActiveThreadAutomation(val active: Boolean, val target: String?, val threadId: String?)
data class RemoteMachineTarget(val nodeId: String, val name: String)

fun findActiveThreadAutomation(feed: List<AutomationFeedEntry>): ActiveThreadAutomation {
    for (entry in feed.asReversed()) for (activity in entry.activities.asReversed()) {
        if (activity.computerUse && (activity.status == "running" || activity.status == "waiting")) {
            return ActiveThreadAutomation(true, activity.target, activity.sourceThreadId ?: activity.threadId)
        }
    }
    return ActiveThreadAutomation(false, null, null)
}

fun automationTitle(target: String?) = if (target.isNullOrEmpty()) "Computer use active" else "Controlling $target"
fun automationStopLabel(stopping: Boolean) = if (stopping) "Stopping…" else "Emergency stop"
const val AUTOMATION_STOPPED = "Computer use stopped"
const val AUTOMATION_RESUME = "Resume on desktop"
private const val STOP_REASON = "Emergency stop requested from mobile"
private const val STOP_FAILURE = "Could not stop computer use."

fun automationRemoteMachine(machine: RemoteMachineTarget?, threadId: String?): RemoteMachineTarget? {
    if (machine != null) return machine
    val rest = threadId?.removePrefix("goat2-remote:") ?: return null
    if (!threadId.startsWith("goat2-remote:")) return null
    val separator = rest.indexOf(':')
    if (separator <= 0 || separator == rest.lastIndex) return null
    val encoded = rest.substring(0, separator)
    val node = try {
        val bytes = ByteArrayOutputStream()
        var i = 0
        while (i < encoded.length) {
            if (encoded[i] == '%') {
                if (i + 2 >= encoded.length) return null
                bytes.write(encoded.substring(i + 1, i + 3).toInt(16))
                i += 3
            } else {
                val codePoint = encoded.codePointAt(i)
                bytes.write(String(Character.toChars(codePoint)).toByteArray(Charsets.UTF_8))
                i += Character.charCount(codePoint)
            }
        }
        Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes.toByteArray())).toString()
    } catch (_: IllegalArgumentException) { return null
    } catch (_: java.nio.charset.CharacterCodingException) { return null }
    return node.takeIf { it.isNotEmpty() }?.let { RemoteMachineTarget(it, it) }
}

/** Implementations send goat2.stopComputerUse with reason and, for remote targets, machine and threadId. */
fun interface ComputerUseStopClient {
    suspend fun stop(environmentId: String, machine: RemoteMachineTarget?, threadId: String?, reason: String)
}
enum class AutomationStopStatus { IDLE, STOPPING, STOPPED, ERROR }
data class AutomationScope(val environmentId: String, val threadId: String?, val nodeId: String?)
data class AutomationStopState(
    val status: AutomationStopStatus = AutomationStopStatus.IDLE,
    val error: String? = null,
    val scope: AutomationScope? = null,
    val stoppedScope: AutomationScope? = null,
)

class AutomationStripViewModel(private val client: ComputerUseStopClient) : ViewModel() {
    private val mutableState = MutableStateFlow(AutomationStopState())
    val state = mutableState.asStateFlow()
    private var inFlight = false

    suspend fun stop(environmentId: String, machine: RemoteMachineTarget?, threadId: String?) {
        if (inFlight) return
        inFlight = true
        val scope = AutomationScope(environmentId, threadId, machine?.nodeId)
        mutableState.value = AutomationStopState(AutomationStopStatus.STOPPING, scope = scope, stoppedScope = mutableState.value.stoppedScope)
        try {
            client.stop(environmentId, machine, if (machine != null) threadId else null, STOP_REASON)
            mutableState.value = AutomationStopState(AutomationStopStatus.STOPPED, scope = scope, stoppedScope = scope)
        } catch (cancelled: CancellationException) {
            mutableState.value = AutomationStopState(stoppedScope = mutableState.value.stoppedScope)
            throw cancelled
        } catch (error: Exception) {
            mutableState.value = AutomationStopState(AutomationStopStatus.ERROR, error.message?.trim()?.takeIf { it.isNotEmpty() } ?: STOP_FAILURE, scope, mutableState.value.stoppedScope)
        } finally {
            inFlight = false
        }
    }

    fun requestStop(environmentId: String, machine: RemoteMachineTarget?, threadId: String?) {
        viewModelScope.launch { stop(environmentId, machine, threadId) }
    }
}

@Composable
fun RemoteBrowserAutomationStrip(
    environmentId: String,
    feed: List<AutomationFeedEntry>,
    supportsStop: Boolean,
    viewModel: AutomationStripViewModel,
    threadId: String? = null,
    machine: RemoteMachineTarget? = null,
    hostEmergencyStopped: Boolean? = null,
    modifier: Modifier = Modifier,
) {
    val active = findActiveThreadAutomation(feed)
    val effectiveThreadId = threadId ?: active.threadId
    val remote = automationRemoteMachine(machine, effectiveThreadId)
    val scope = AutomationScope(environmentId, effectiveThreadId, remote?.nodeId)
    val state by viewModel.state.collectAsState()
    val stoppedLocally = state.stoppedScope == scope
    val stopped = if (remote == null && hostEmergencyStopped != null) hostEmergencyStopped else stoppedLocally
    if (!stopped && (!active.active || !supportsStop)) return
    val colors = GoatTheme.colors
    Surface(modifier = modifier.fillMaxWidth(), color = colors.card) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                if (stopped) {
                    Text(AUTOMATION_STOPPED, style = MaterialTheme.typography.bodySmall, color = colors.foreground, modifier = Modifier.weight(1f))
                    Text(AUTOMATION_RESUME, style = MaterialTheme.typography.bodySmall, color = colors.foregroundMuted)
                } else {
                    Text(automationTitle(active.target), style = MaterialTheme.typography.bodySmall, color = colors.foreground, modifier = Modifier.weight(1f))
                    val stopping = state.status == AutomationStopStatus.STOPPING
                    Button(
                        onClick = { viewModel.requestStop(environmentId, remote, effectiveThreadId) },
                        enabled = !stopping,
                        modifier = Modifier.heightIn(min = GoatTokens.MinTouchTarget).semantics { contentDescription = "Emergency stop" },
                        colors = ButtonDefaults.buttonColors(containerColor = colors.danger, contentColor = MaterialTheme.colorScheme.onError),
                    ) { Text(automationStopLabel(stopping), style = MaterialTheme.typography.labelMedium) }
                }
            }
            if (!stopped && state.scope == scope && state.status == AutomationStopStatus.ERROR) {
                Text(state.error.orEmpty(), style = MaterialTheme.typography.bodySmall, color = colors.danger)
            }
        }
    }
}
