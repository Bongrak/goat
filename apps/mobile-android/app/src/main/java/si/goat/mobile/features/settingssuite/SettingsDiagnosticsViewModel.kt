package si.goat.mobile.features.settingssuite

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import si.goat.mobile.features.settings.M4CResult
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** Startup crash log availability (RN SettingsDiagnosticsRouteScreen.tsx:40). */
enum class SettingsStartupCrashLogStatus {
    KEPT,
    DISABLED,
    UNREADABLE,
}

/** One redacted startup or fatal crash record (RN crash-log-model.ts:8-13). */
data class SettingsCrashRecord(
    val timestampMillis: Long,
    val timestampLabel: String,
    val description: String,
    val frames: List<String> = emptyList(),
    val detail: String = description,
)

/**
 * Diagnostics payload loaded via [SettingsSuiteService.loadDiagnostics]
 * (RN SettingsDiagnosticsRouteScreen.tsx:62-79, ThreadStreamsSection.tsx:26-33).
 */
data class SettingsDiagnosticsSnapshot(
    val records: List<SettingsCrashRecord> = emptyList(),
    val startupLog: SettingsStartupCrashLogStatus = SettingsStartupCrashLogStatus.KEPT,
    val recordedLog: Boolean = true,
    val streamLines: List<String> = emptyList(),
    val crashReportText: String,
    val streamReportText: String,
)

/** Copy constants matching RN SettingsDiagnosticsRouteScreen.tsx:117-196 and ThreadStreamsSection.tsx:40-44. */
object SettingsDiagnosticsCopy {
    const val TITLE = "Diagnostics"
    const val CRASHES_SECTION = "Crashes"
    const val THREAD_STREAMS_SECTION = "Thread streams"
    const val ACTIONS_SECTION = "Actions"
    const val READING_CRASH_LOG = "Reading crash log\u2026"
    const val CRASH_LOG_UNAVAILABLE_TITLE = "Crash log unavailable"
    const val CRASH_LOG_UNAVAILABLE_DETAIL = "The app's crash log could not be read."
    const val NO_CRASHES_TITLE = "No crashes recorded"
    const val THREAD_STREAMS_EMPTY = "Open a thread to see how its live updates arrive."
    const val COPY_CRASH_REPORT = "Copy crash report"
    const val COPY_STREAM_REPORT = "Copy stream report"
    const val COPIED = "Copied"
    const val FOOTER =
        "Paste the report into a GitHub issue. It contains the app version, the JavaScript error message, and the component stack. Error messages can quote values from the app, so read it over before sharing. The stream report holds only ids, counts, reply lengths and times, never message text, and stays on this device until you paste it."

    /** RN SettingsDiagnosticsRouteScreen.tsx:181-196. */
    fun emptyCrashLogDetail(status: SettingsStartupCrashLogStatus): String = when (status) {
        SettingsStartupCrashLogStatus.DISABLED ->
            "No JavaScript error has closed the app in the last 7 days. Errors during launch are kept only in store and TestFlight builds."
        SettingsStartupCrashLogStatus.UNREADABLE ->
            "No JavaScript error has closed the app in the last 7 days. The launch crash log could not be read."
        SettingsStartupCrashLogStatus.KEPT ->
            "No JavaScript error has closed the app in the last 7 days."
    }

    /** RN crash-log-model.ts:72-84. */
    fun formatCrashReport(
        records: List<SettingsCrashRecord>,
        version: String,
        build: String,
    ): String {
        val header = "GOAT $version ($build)"
        if (records.isEmpty()) return "$header\nNo startup crashes recorded."
        return buildString {
            append(header)
            records.forEach { record ->
                append("\n\n--- ")
                append(formatIsoUtc(record.timestampMillis))
                append(" ---\n")
                append(record.detail)
            }
        }
    }

    /** RN SettingsDiagnosticsRouteScreen.tsx:112. */
    fun formatStreamReport(
        streamLines: List<String>,
        version: String,
        build: String,
        copiedAtIso: String,
    ): String {
        val body = if (streamLines.isEmpty()) "No active thread streams." else streamLines.joinToString("\n\n")
        return "GOAT $version ($build), copied $copiedAtIso\n\n$body"
    }

    private fun formatIsoUtc(timestampMillis: Long): String {
        val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
        format.timeZone = TimeZone.getTimeZone("UTC")
        return format.format(Date(timestampMillis))
    }
}

sealed interface SettingsDiagnosticsCrashState {
    data object Loading : SettingsDiagnosticsCrashState
    data object Unavailable : SettingsDiagnosticsCrashState
    data class Empty(val detail: String) : SettingsDiagnosticsCrashState
    data class Records(val records: List<SettingsCrashRecord>) : SettingsDiagnosticsCrashState
}

data class SettingsDiagnosticsUiState(
    val crashState: SettingsDiagnosticsCrashState = SettingsDiagnosticsCrashState.Loading,
    val streamLines: List<String> = emptyList(),
    val crashReportText: String? = null,
    val streamReportText: String? = null,
    val crashCopied: Boolean = false,
    val streamCopied: Boolean = false,
) {
    val canCopyCrashReport: Boolean
        get() = crashState !is SettingsDiagnosticsCrashState.Loading && crashReportText != null

    val canCopyStreamReport: Boolean
        get() = crashState !is SettingsDiagnosticsCrashState.Loading && streamReportText != null

    val copyCrashLabel: String
        get() = if (crashCopied) SettingsDiagnosticsCopy.COPIED else SettingsDiagnosticsCopy.COPY_CRASH_REPORT

    val copyStreamLabel: String
        get() = if (streamCopied) SettingsDiagnosticsCopy.COPIED else SettingsDiagnosticsCopy.COPY_STREAM_REPORT
}

/**
 * State holder for [SettingsDiagnosticsScreen] (RN SettingsDiagnosticsRouteScreen.tsx:95-179).
 */
class SettingsDiagnosticsViewModel(
    private val service: SettingsSuiteService = UnconfiguredSettingsSuiteService(),
) : ViewModel() {
    private val state = MutableStateFlow(SettingsDiagnosticsUiState())
    val uiState: StateFlow<SettingsDiagnosticsUiState> = state.asStateFlow()
    private var loadGeneration = 0

    fun load() {
        val generation = ++loadGeneration
        state.update {
            it.copy(
                crashState = SettingsDiagnosticsCrashState.Loading,
                crashReportText = null,
                streamReportText = null,
                crashCopied = false,
                streamCopied = false,
            )
        }
        viewModelScope.launch {
            when (val result = service.loadDiagnostics()) {
                is M4CResult.Success -> {
                    if (generation != loadGeneration) return@launch
                    val snapshot = result.value
                    val crashState = when {
                        snapshot.records.isEmpty() && !snapshot.recordedLog ->
                            SettingsDiagnosticsCrashState.Unavailable
                        snapshot.records.isEmpty() ->
                            SettingsDiagnosticsCrashState.Empty(
                                SettingsDiagnosticsCopy.emptyCrashLogDetail(snapshot.startupLog),
                            )
                        else -> SettingsDiagnosticsCrashState.Records(snapshot.records)
                    }
                    state.update {
                        it.copy(
                            crashState = crashState,
                            streamLines = snapshot.streamLines,
                            crashReportText = snapshot.crashReportText,
                            streamReportText = snapshot.streamReportText,
                        )
                    }
                }
                is M4CResult.Failure -> {
                    if (generation != loadGeneration) return@launch
                    state.update {
                        it.copy(
                            crashState = SettingsDiagnosticsCrashState.Unavailable,
                            streamLines = emptyList(),
                            crashReportText = null,
                            streamReportText = null,
                        )
                    }
                }
            }
        }
    }

    /** Copies the crash report through [copyText] and flips the row label to "Copied" on success. */
    fun copyCrashReport(copyText: (String) -> Boolean): Boolean {
        val current = state.value
        val report = current.crashReportText ?: return false
        if (!current.canCopyCrashReport) return false
        val copied = copyText(report)
        if (copied) state.update { it.copy(crashCopied = true) }
        return copied
    }

    /** Copies the thread stream report through [copyText] and flips the row label to "Copied" on success. */
    fun copyStreamReport(copyText: (String) -> Boolean): Boolean {
        val current = state.value
        val report = current.streamReportText ?: return false
        if (!current.canCopyStreamReport) return false
        val copied = copyText(report)
        if (copied) state.update { it.copy(streamCopied = true) }
        return copied
    }
}
