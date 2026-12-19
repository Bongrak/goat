package si.goat.mobile.features.settingssuite

import si.goat.mobile.features.settings.M4CResult
import si.goat.mobile.features.settings.M4CServiceError

interface SettingsSuiteService {
    suspend fun loadSnapshot(): M4CResult<SettingsSuiteSnapshot>
    suspend fun apply(mutation: SettingsMutation): M4CResult<SettingsSuiteSnapshot>
    suspend fun deleteAccount(email: String, phrase: String): M4CResult<SettingsSuiteSnapshot>
    suspend fun loadDiagnostics(): M4CResult<SettingsDiagnosticsSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadDiagnostics"))
    suspend fun loadLicenses(): M4CResult<List<SettingsLicenseEntry>> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadLicenses"))

    /** RN ActiveWebSessionsSection.tsx:173 (`revokeActiveWebSession(target, { sessionId })`). */
    suspend fun revokeWebSession(sessionId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("revokeWebSession"))
    /** RN ActiveWebSessionsSection.tsx:195 (`revokeActiveWebSession(target, { all: true })`). */
    suspend fun revokeAllWebSessions(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("revokeAllWebSessions"))
    /** RN MobileSetupChecklistSection.tsx:223 (`updateMobilePreferencesAtom({ onboardingChecklistDismissed })`). */
    suspend fun setChecklistDismissed(dismissed: Boolean): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("setChecklistDismissed"))
    /** RN MobileSetupChecklistSection.tsx:227 (`updateMobilePreferencesAtom({ onboardingCheckpointJson: null })`). */
    suspend fun resetChecklistProgress(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("resetChecklistProgress"))
    /** RN SettingsEnvironmentsRouteScreen.tsx:239 (`onReconnectEnvironment(environmentId)`). */
    suspend fun reconnectMachine(machineId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("reconnectMachine"))

    /** Refresh decision inbox items (RN SettingsDecisionInboxRouteScreen.tsx:131-140, serverEnvironment.decisionItems). */
    suspend fun refreshDecisions(includeClosed: Boolean): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("refreshDecisions"))
    /** Reset agent theme and layout on host (RN ThemeAppearanceSection.tsx:387, hostAppearanceAction resetToDefault). */
    suspend fun resetHostAppearance(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("resetHostAppearance"))
    /** Request OS notification permission (RN GoatBotLocalNotificationsSettings.tsx:36, requestAgentNotificationPermission). */
    suspend fun requestNotificationPermission(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("requestNotificationPermission"))
    /** Send local test notification (RN GoatBotLocalNotificationsSettings.tsx:59, sendTestNotification). */
    suspend fun sendTestNotification(): M4CResult<Unit> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("sendTestNotification"))
    /** Load environment voice models & speech config (RN VoiceEnvironmentSettings.tsx:224-225). */
    suspend fun loadVoiceModels(environmentId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadVoiceModels"))
    /** Download an environment voice model (RN VoiceEnvironmentSettings.tsx:268, downloadEnvironmentSpeechModelEffect). */
    suspend fun downloadVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("downloadVoiceModel"))
    /** Select an installed environment voice model (RN VoiceEnvironmentSettings.tsx:272, configureEnvironmentSpeechEffect). */
    suspend fun selectVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("selectVoiceModel"))
    /** Remove an installed environment voice model (RN VoiceEnvironmentSettings.tsx:270, removeEnvironmentSpeechModelEffect). */
    suspend fun removeVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("removeVoiceModel"))
    /** Link existing local voice model files on an environment (RN VoiceEnvironmentSettings.tsx:266, linkEnvironmentSpeechModelsEffect). */
    suspend fun linkVoiceModels(environmentId: String, path: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("linkVoiceModels"))
    /** Remove a memory item with backup content for undo (RN Goat2Memory.ts:20-24, readFile + removeFile). */
    suspend fun removeMemoryWithUndo(environmentId: String, memoryId: String): M4CResult<Pair<SettingsSuiteSnapshot, MemoryRemovedBackup>> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("removeMemoryWithUndo"))
    /** Restore a removed memory file unless a conflicting file now exists (RN Goat2Memory.ts:26-33, writeFile). */
    suspend fun undoRemoveMemory(environmentId: String, path: String, content: String): M4CResult<Pair<SettingsSuiteSnapshot, MemoryUndoResult>> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("undoRemoveMemory"))

    suspend fun loadEnvironmentDetail(environmentId: String): M4CResult<EnvironmentDetailData?> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadEnvironmentDetail"))

    suspend fun setEnvironmentAsHub(environmentId: String): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("setEnvironmentAsHub"))

    suspend fun reconnectEnvironment(environmentId: String): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("reconnectEnvironment"))

    suspend fun setEnvironmentEnabled(environmentId: String, enabled: Boolean): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("setEnvironmentEnabled"))

    suspend fun removeEnvironment(environmentId: String): M4CResult<Unit> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("removeEnvironment"))

    suspend fun updateWorktreeCleanup(environmentId: String, patch: WorktreeCleanupPatch): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("updateWorktreeCleanup"))

    suspend fun respondWorktreeCleanupPreview(
        environmentId: String,
        previewId: String,
        response: String,
    ): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("respondWorktreeCleanupPreview"))

    suspend fun checkEnvironmentUpdate(environmentId: String): M4CResult<String?> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("checkEnvironmentUpdate"))

    suspend fun updateEnvironmentServer(environmentId: String, targetVersion: String): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("updateEnvironmentServer"))

    suspend fun refreshEnvironmentProviders(environmentId: String): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("refreshEnvironmentProviders"))

    suspend fun updateEnvironmentProvider(
        environmentId: String,
        driver: String,
        instanceId: String,
    ): M4CResult<EnvironmentDetailData> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("updateEnvironmentProvider"))

    suspend fun loadScheduledTaskEditorData(): M4CResult<ScheduledTaskEditorCatalog> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadScheduledTaskEditorData"))

    suspend fun loadScheduledTaskBranches(
        environmentId: String,
        projectId: String,
        query: String,
    ): M4CResult<List<ScheduledTaskBranchOption>> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadScheduledTaskBranches"))

    suspend fun upsertScheduledTask(
        environmentId: String,
        input: ScheduledTaskUpsertRequest,
    ): M4CResult<ScheduledTaskRecord> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("upsertScheduledTask"))

    suspend fun runScheduledTaskNow(environmentId: String, taskId: String): M4CResult<Unit> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("runScheduledTaskNow"))

    suspend fun deleteScheduledTask(environmentId: String, taskId: String): M4CResult<Unit> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("deleteScheduledTask"))

    suspend fun rotateScheduledTaskWebhookToken(
        environmentId: String,
        taskId: String,
    ): M4CResult<ScheduledTaskRecord> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("rotateScheduledTaskWebhookToken"))
}

class UnconfiguredSettingsSuiteService : SettingsSuiteService {
    override suspend fun loadSnapshot(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadSnapshot"))

    override suspend fun apply(mutation: SettingsMutation): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("apply"))

    override suspend fun deleteAccount(email: String, phrase: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("deleteAccount"))

    override suspend fun loadDiagnostics(): M4CResult<SettingsDiagnosticsSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadDiagnostics"))

    override suspend fun loadLicenses(): M4CResult<List<SettingsLicenseEntry>> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadLicenses"))

    override suspend fun revokeWebSession(sessionId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("revokeWebSession"))

    override suspend fun revokeAllWebSessions(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("revokeAllWebSessions"))

    override suspend fun setChecklistDismissed(dismissed: Boolean): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("setChecklistDismissed"))

    override suspend fun resetChecklistProgress(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("resetChecklistProgress"))

    override suspend fun reconnectMachine(machineId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("reconnectMachine"))

    override suspend fun refreshDecisions(includeClosed: Boolean): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("refreshDecisions"))

    override suspend fun resetHostAppearance(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("resetHostAppearance"))

    override suspend fun requestNotificationPermission(): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("requestNotificationPermission"))

    override suspend fun sendTestNotification(): M4CResult<Unit> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("sendTestNotification"))

    override suspend fun loadVoiceModels(environmentId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("loadVoiceModels"))

    override suspend fun downloadVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("downloadVoiceModel"))

    override suspend fun selectVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("selectVoiceModel"))

    override suspend fun removeVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("removeVoiceModel"))

    override suspend fun linkVoiceModels(environmentId: String, path: String): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("linkVoiceModels"))

    override suspend fun removeMemoryWithUndo(environmentId: String, memoryId: String): M4CResult<Pair<SettingsSuiteSnapshot, MemoryRemovedBackup>> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("removeMemoryWithUndo"))

    override suspend fun undoRemoveMemory(environmentId: String, path: String, content: String): M4CResult<Pair<SettingsSuiteSnapshot, MemoryUndoResult>> =
        M4CResult.Failure(M4CServiceError.CoreBindingNotAttached("undoRemoveMemory"))
}

class PreviewSettingsSuiteService(
    initial: SettingsSuiteSnapshot = SettingsSuiteFixtures.snapshot(),
    private val deletionPollsUntilDeleted: Int? = null,
    private val diagnosticsSnapshot: SettingsDiagnosticsSnapshot = SettingsSuiteFixtures.diagnostics(),
    private val licensesSnapshot: List<SettingsLicenseEntry> = SettingsSuiteFixtures.licenses(),
) : SettingsSuiteService {
    private var current = initial
    private var remainingPolls: Int? = null
    private val envDetailPreview = SettingsEnvironmentDetailPreviewStore({ current }, { current = it })
    private val scheduledTaskPreview = SettingsScheduledTaskPreviewStore({ current }, { current = it })

    override suspend fun loadSnapshot(): M4CResult<SettingsSuiteSnapshot> {
        val remaining = remainingPolls
        if (remaining != null) {
            if (remaining <= 1) {
                current = current.copy(account = current.account.copy(signedIn = false, meshBound = false, deleted = true, deletionInFlight = false))
                remainingPolls = null
            } else remainingPolls = remaining - 1
        }
        return M4CResult.Success(current)
    }

    override suspend fun apply(mutation: SettingsMutation): M4CResult<SettingsSuiteSnapshot> {
        val result = PREVIEW_AREA_MUTATIONS.firstNotNullOfOrNull { handle -> handle(current, mutation) } ?: when (mutation) {
            is SettingsMutation.Toggle -> applyToggle(current, mutation.id, mutation.value)
            is SettingsMutation.Choose -> applyChoose(current, mutation.id, mutation.index)
            is SettingsMutation.Act -> applyAct(current, mutation.id)
            is SettingsMutation.Step -> applyStep(current, mutation.id, mutation.value)
            is SettingsMutation.RunConfirmed -> applyConfirmed(current, mutation.confirmation)
            is SettingsMutation.SubmitText -> unknown(mutation.id)
            else -> unknown(mutation.toString())
        }
        if (result is M4CResult.Success) current = result.value
        return result
    }

    override suspend fun deleteAccount(email: String, phrase: String): M4CResult<SettingsSuiteSnapshot> {
        val account = current.account
        val expected = account.email.trim()
        val emailOk = account.deletionPending || expected.isEmpty() || email.trim().equals(expected, ignoreCase = true)
        if (phrase != SettingsAccountDeletion.REQUIRED_PHRASE || !emailOk) {
            return M4CResult.Failure(
                M4CServiceError.ValidationFailed("Could not finish deleting your account. Please try again."),
            )
        }
        if (deletionPollsUntilDeleted != null) {
            remainingPolls = deletionPollsUntilDeleted
            current = current.copy(account = account.copy(deletionInFlight = true))
            return M4CResult.Success(current)
        }
        val next = current.copy(
            account = account.copy(signedIn = false, meshBound = false, deleted = true, deletionPending = false),
        )
        current = next
        return M4CResult.Success(next)
    }

    override suspend fun loadDiagnostics(): M4CResult<SettingsDiagnosticsSnapshot> =
        M4CResult.Success(diagnosticsSnapshot)

    override suspend fun loadLicenses(): M4CResult<List<SettingsLicenseEntry>> =
        M4CResult.Success(licensesSnapshot)

    override suspend fun revokeWebSession(sessionId: String): M4CResult<SettingsSuiteSnapshot> {
        if (current.webSessions.none { it.sessionId == sessionId }) {
            return M4CResult.Failure(M4CServiceError.NotFound("Web session"))
        }
        val next = current.copy(webSessions = current.webSessions.filter { it.sessionId != sessionId })
        current = next
        return M4CResult.Success(next)
    }

    override suspend fun revokeAllWebSessions(): M4CResult<SettingsSuiteSnapshot> {
        val next = current.copy(webSessions = emptyList())
        current = next
        return M4CResult.Success(next)
    }

    override suspend fun setChecklistDismissed(dismissed: Boolean): M4CResult<SettingsSuiteSnapshot> {
        val next = current.copy(checklist = current.checklist.copy(dismissed = dismissed))
        current = next
        return M4CResult.Success(next)
    }

    override suspend fun resetChecklistProgress(): M4CResult<SettingsSuiteSnapshot> {
        val next = current.copy(
            checklist = current.checklist.copy(
                recoveryAction = SettingsChecklistRecoveryAction.NONE,
                skippedStepIds = emptySet(),
            ),
        )
        current = next
        return M4CResult.Success(next)
    }

    override suspend fun reconnectMachine(machineId: String): M4CResult<SettingsSuiteSnapshot> {
        if (current.machines.none { it.id == machineId }) {
            return M4CResult.Failure(M4CServiceError.NotFound("Machine"))
        }
        val next = current.copy(
            machines = current.machines.map {
                if (it.id == machineId) it.copy(online = true, connectionState = "connected") else it
            },
        )
        current = next
        return M4CResult.Success(next)
    }

    override suspend fun refreshDecisions(includeClosed: Boolean): M4CResult<SettingsSuiteSnapshot> =
        M4CResult.Success(current)

    override suspend fun resetHostAppearance(): M4CResult<SettingsSuiteSnapshot> {
        current = current.copy(appearance = current.appearance.copy(hostThemeCustomized = false))
        return M4CResult.Success(current)
    }

    override suspend fun requestNotificationPermission(): M4CResult<SettingsSuiteSnapshot> {
        current = current.copy(
            notifications = current.notifications.copy(
                permission = SettingsNotificationPermission.ENABLED,
                botAlertsOnDevice = true,
            ),
        )
        return M4CResult.Success(current)
    }

    override suspend fun sendTestNotification(): M4CResult<Unit> = M4CResult.Success(Unit)

    override suspend fun loadVoiceModels(environmentId: String): M4CResult<SettingsSuiteSnapshot> {
        val env = current.environments.firstOrNull { it.id == environmentId }
            ?: return M4CResult.Failure(M4CServiceError.NotFound("Environment"))
        if (!env.connected) {
            return M4CResult.Failure(M4CServiceError.Offline(SettingsMicrophoneModel.NOT_CONNECTED_ERROR))
        }
        return M4CResult.Success(current)
    }

    override suspend fun downloadVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> {
        val voice = current.voiceModelsByEnvironment[environmentId]
            ?: return M4CResult.Failure(M4CServiceError.NotFound("Voice environment"))
        if (voice.models.none { it.id == modelId }) {
            return M4CResult.Failure(M4CServiceError.NotFound("Voice model"))
        }
        val updated = voice.copy(
            models = voice.models.map { if (it.id == modelId) it.copy(installed = true) else it },
            error = null,
        )
        current = current.copy(voiceModelsByEnvironment = current.voiceModelsByEnvironment + (environmentId to updated))
        return M4CResult.Success(current)
    }

    override suspend fun selectVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> {
        val voice = current.voiceModelsByEnvironment[environmentId]
            ?: return M4CResult.Failure(M4CServiceError.NotFound("Voice environment"))
        val target = voice.models.firstOrNull { it.id == modelId }
            ?: return M4CResult.Failure(M4CServiceError.NotFound("Voice model"))
        if (!target.installed) {
            return M4CResult.Failure(M4CServiceError.ValidationFailed("Install model before selecting it."))
        }
        val updated = voice.copy(
            models = voice.models.map { it.copy(selected = it.id == modelId) },
            error = null,
        )
        current = current.copy(voiceModelsByEnvironment = current.voiceModelsByEnvironment + (environmentId to updated))
        return M4CResult.Success(current)
    }

    override suspend fun removeVoiceModel(environmentId: String, modelId: String): M4CResult<SettingsSuiteSnapshot> {
        val voice = current.voiceModelsByEnvironment[environmentId]
            ?: return M4CResult.Failure(M4CServiceError.NotFound("Voice environment"))
        if (voice.models.none { it.id == modelId }) {
            return M4CResult.Failure(M4CServiceError.NotFound("Voice model"))
        }
        val updated = voice.copy(
            models = voice.models.map {
                if (it.id == modelId) it.copy(installed = false, selected = false, linkedFrom = null) else it
            },
            error = null,
        )
        current = current.copy(voiceModelsByEnvironment = current.voiceModelsByEnvironment + (environmentId to updated))
        return M4CResult.Success(current)
    }

    override suspend fun linkVoiceModels(environmentId: String, path: String): M4CResult<SettingsSuiteSnapshot> {
        val trimmed = path.trim()
        if (trimmed.isEmpty()) {
            return M4CResult.Failure(M4CServiceError.ValidationFailed("Provide a model file or folder path."))
        }
        val voice = current.voiceModelsByEnvironment[environmentId]
            ?: return M4CResult.Failure(M4CServiceError.NotFound("Voice environment"))
        val linked = SettingsVoiceModel(
            id = "linked-" + trimmed.hashCode().toUInt().toString(16),
            name = trimmed.substringAfterLast('/').ifBlank { trimmed },
            description = "Linked model",
            sizeBytes = 0L,
            installed = true,
            selected = false,
            linkedFrom = trimmed,
        )
        val updated = voice.copy(models = voice.models + linked, error = null)
        current = current.copy(voiceModelsByEnvironment = current.voiceModelsByEnvironment + (environmentId to updated))
        return M4CResult.Success(current)
    }

    override suspend fun removeMemoryWithUndo(environmentId: String, memoryId: String): M4CResult<Pair<SettingsSuiteSnapshot, MemoryRemovedBackup>> =
        PreviewMemoryUndoHelpers.removeWithUndo(current, environmentId, memoryId).also {
            if (it is M4CResult.Success) current = it.value.first
        }

    override suspend fun undoRemoveMemory(environmentId: String, path: String, content: String): M4CResult<Pair<SettingsSuiteSnapshot, MemoryUndoResult>> =
        PreviewMemoryUndoHelpers.undoRemove(current, environmentId, path, content).also {
            if (it is M4CResult.Success) current = it.value.first
        }
    override suspend fun loadEnvironmentDetail(environmentId: String): M4CResult<EnvironmentDetailData?> =
        envDetailPreview.load(environmentId)

    override suspend fun setEnvironmentAsHub(environmentId: String): M4CResult<EnvironmentDetailData> =
        envDetailPreview.setAsHub(environmentId)

    override suspend fun reconnectEnvironment(environmentId: String): M4CResult<EnvironmentDetailData> =
        envDetailPreview.reconnect(environmentId)

    override suspend fun setEnvironmentEnabled(environmentId: String, enabled: Boolean): M4CResult<EnvironmentDetailData> =
        envDetailPreview.setEnabled(environmentId, enabled)

    override suspend fun removeEnvironment(environmentId: String): M4CResult<Unit> =
        envDetailPreview.remove(environmentId)

    override suspend fun updateWorktreeCleanup(environmentId: String, patch: WorktreeCleanupPatch): M4CResult<EnvironmentDetailData> =
        envDetailPreview.updateWorktreeCleanup(environmentId, patch)

    override suspend fun respondWorktreeCleanupPreview(
        environmentId: String,
        previewId: String,
        response: String,
    ): M4CResult<EnvironmentDetailData> = envDetailPreview.respondWorktreeCleanupPreview(environmentId, previewId, response)

    override suspend fun checkEnvironmentUpdate(environmentId: String): M4CResult<String?> =
        envDetailPreview.checkUpdate(environmentId)

    override suspend fun updateEnvironmentServer(environmentId: String, targetVersion: String): M4CResult<EnvironmentDetailData> =
        envDetailPreview.updateServer(environmentId, targetVersion)

    override suspend fun refreshEnvironmentProviders(environmentId: String): M4CResult<EnvironmentDetailData> =
        envDetailPreview.refreshProviders(environmentId)

    override suspend fun updateEnvironmentProvider(
        environmentId: String,
        driver: String,
        instanceId: String,
    ): M4CResult<EnvironmentDetailData> = envDetailPreview.updateProvider(environmentId, driver, instanceId)

    override suspend fun loadScheduledTaskEditorData(): M4CResult<ScheduledTaskEditorCatalog> =
        scheduledTaskPreview.loadCatalog()

    override suspend fun loadScheduledTaskBranches(
        environmentId: String,
        projectId: String,
        query: String,
    ): M4CResult<List<ScheduledTaskBranchOption>> =
        scheduledTaskPreview.loadBranches(environmentId, projectId, query)

    override suspend fun upsertScheduledTask(
        environmentId: String,
        input: ScheduledTaskUpsertRequest,
    ): M4CResult<ScheduledTaskRecord> = scheduledTaskPreview.upsert(environmentId, input)

    override suspend fun runScheduledTaskNow(environmentId: String, taskId: String): M4CResult<Unit> =
        scheduledTaskPreview.runNow(environmentId, taskId)

    override suspend fun deleteScheduledTask(environmentId: String, taskId: String): M4CResult<Unit> =
        scheduledTaskPreview.delete(environmentId, taskId)

    override suspend fun rotateScheduledTaskWebhookToken(
        environmentId: String,
        taskId: String,
    ): M4CResult<ScheduledTaskRecord> = scheduledTaskPreview.rotateWebhookToken(environmentId, taskId)
}

private fun unknown(id: String): M4CResult<SettingsSuiteSnapshot> =
    M4CResult.Failure(M4CServiceError.ValidationFailed("Unknown settings control $id."))

private fun outOfRange(id: String): M4CResult<SettingsSuiteSnapshot> =
    M4CResult.Failure(M4CServiceError.ValidationFailed("Choice $id is outside the available options."))

private fun applyToggle(snapshot: SettingsSuiteSnapshot, id: String, value: Boolean): M4CResult<SettingsSuiteSnapshot> {
    val thread = snapshot.threadBehavior
    val appearance = snapshot.appearance
    val notifications = snapshot.notifications
    val goatBot = snapshot.goatBot
    val server = snapshot.server
    val next = when (id) {
        SettingsControlIds.THREAD_USE_LAST_PROJECT -> snapshot.copy(threadBehavior = thread.copy(useLastProject = value))
        SettingsControlIds.THREAD_SHOW_GOAT_BOT -> snapshot.copy(threadBehavior = thread.copy(showGoatBotThreads = value))
        SettingsControlIds.THREAD_RESUME_LIMITS -> snapshot.copy(threadBehavior = thread.copy(resumeAfterUsageLimits = value))
        SettingsControlIds.THREAD_SNOOZE -> snapshot.copy(threadBehavior = thread.copy(snoozeUntilLimitsReset = value))
        SettingsControlIds.THREAD_AUTO_SETTLE_MERGED -> snapshot.copy(threadBehavior = thread.copy(autoSettleMerged = value))
        SettingsControlIds.THREAD_AUTO_SETTLE_INACTIVE -> snapshot.copy(threadBehavior = thread.copy(autoSettleInactive = value))
        SettingsControlIds.THREAD_WORKING_SECTION -> snapshot.copy(threadBehavior = thread.copy(workingSection = value))
        SettingsControlIds.APPEARANCE_MATERIAL_YOU -> snapshot.copy(appearance = appearance.copy(useMaterialYou = value))
        SettingsControlIds.APPEARANCE_SYNC_COMPUTER -> snapshot.copy(appearance = appearance.copy(syncComputerTheme = value))
        SettingsControlIds.APPEARANCE_RENDER_MATH -> snapshot.copy(appearance = appearance.copy(renderMath = value))
        SettingsControlIds.APPEARANCE_TERMINAL_CUSTOM -> snapshot.copy(appearance = appearance.copy(terminalCustomFont = value))
        SettingsControlIds.APPEARANCE_CODE_CUSTOM -> snapshot.copy(appearance = appearance.copy(codeCustomFont = value))
        SettingsControlIds.APPEARANCE_WORD_BREAK -> snapshot.copy(appearance = appearance.copy(codeWordBreak = value))
        SettingsControlIds.NOTIFICATIONS_BOT_ALERTS -> snapshot.copy(notifications = notifications.copy(botAlertsOnDevice = value))
        SettingsControlIds.NOTIFICATIONS_QUIET -> snapshot.copy(notifications = notifications.copy(quietHoursEnabled = value))
        SettingsControlIds.NOTIFICATIONS_NEEDS_YOU -> snapshot.copy(notifications = notifications.copy(needsYouBypassesQuietHours = value))
        SettingsControlIds.NOTIFICATIONS_ONLY_AWAY -> snapshot.copy(notifications = notifications.copy(onlyWhenAway = value))
        SettingsControlIds.GOAT_BOT_SHOW_THREADS -> snapshot.copy(goatBot = goatBot.copy(showGoatBotThreads = value))
        SettingsControlIds.GOAT_BOT_SEPARATE_MEMORY -> snapshot.copy(goatBot = goatBot.copy(keepMemorySeparate = value))
        SettingsControlIds.GOAT_BOT_AUTO_WORKER -> snapshot.copy(goatBot = goatBot.copy(autoWorker = value))
        SettingsControlIds.GOAT_BOT_ASK -> snapshot.copy(goatBot = goatBot.copy(askBeforeSwitching = value))
        SettingsControlIds.SERVER_PULL -> snapshot.copy(server = server.copy(automaticallyPull = value))
        SettingsControlIds.SERVER_CREDITS -> snapshot.copy(server = server.copy(removeAgentCredits = value))
        SettingsControlIds.SERVER_AWAKE -> snapshot.copy(server = server.copy(keepAwake = value))
        SettingsControlIds.SERVER_UPDATES -> snapshot.copy(server = server.copy(automaticServerUpdates = value))
        SettingsControlIds.SERVER_USAGE -> snapshot.copy(server = server.copy(shareUsageData = value))
        else -> return unknown(id)
    }
    return M4CResult.Success(next)
}

private fun applyChoose(snapshot: SettingsSuiteSnapshot, id: String, index: Int): M4CResult<SettingsSuiteSnapshot> {
    fun <T> pick(items: List<T>): T? = items.getOrNull(index)
    val next = when (id) {
        SettingsControlIds.APPEARANCE_SCHEME -> {
            val scheme = pick(SettingsColorScheme.entries) ?: return outOfRange(id)
            snapshot.copy(appearance = snapshot.appearance.copy(colorScheme = scheme))
        }
        SettingsControlIds.APPEARANCE_PALETTE -> {
            val palette = pick(SettingsThemePalette.entries) ?: return outOfRange(id)
            snapshot.copy(appearance = snapshot.appearance.copy(palette = palette))
        }
        SettingsControlIds.LANGUAGE_LOCALE -> {
            val locale = pick(SettingsLocale.entries) ?: return outOfRange(id)
            snapshot.copy(locale = locale)
        }
        SettingsControlIds.GROUPING_MODE -> {
            val mode = pick(SettingsProjectGrouping.entries) ?: return outOfRange(id)
            snapshot.copy(grouping = mode)
        }
        SettingsControlIds.FOLLOW_UP_BEHAVIOR -> {
            val behavior = pick(SettingsFollowUpBehavior.entries) ?: return outOfRange(id)
            snapshot.copy(followUp = behavior)
        }
        SettingsControlIds.THREAD_TOOL_CALLS -> {
            val visibility = pick(SettingsToolCallVisibility.entries) ?: return outOfRange(id)
            snapshot.copy(threadBehavior = snapshot.threadBehavior.copy(toolCalls = visibility))
        }
        SettingsControlIds.NOTIFICATIONS_FINISHED -> {
            val mode = pick(SettingsFinishedTurnAlerts.entries) ?: return outOfRange(id)
            snapshot.copy(notifications = snapshot.notifications.copy(finishedTurns = mode))
        }
        SettingsControlIds.NOTIFICATIONS_GRACE -> {
            val grace = pick(SettingsDesktopGrace.entries) ?: return outOfRange(id)
            snapshot.copy(notifications = snapshot.notifications.copy(desktopGrace = grace))
        }
        SettingsControlIds.SERVER_WORKSPACE -> {
            val workspace = pick(SettingsDefaultWorkspace.entries) ?: return outOfRange(id)
            snapshot.copy(server = snapshot.server.copy(defaultWorkspace = workspace))
        }
        SettingsControlIds.SERVER_PERMISSIONS -> {
            val permissions = pick(SettingsDefaultPermissions.entries) ?: return outOfRange(id)
            snapshot.copy(server = snapshot.server.copy(defaultPermissions = permissions))
        }
        SettingsControlIds.SERVER_STREAMING -> {
            val streaming = pick(SettingsResponseStreaming.entries) ?: return outOfRange(id)
            snapshot.copy(server = snapshot.server.copy(responseStreaming = streaming))
        }
        else -> return unknown(id)
    }
    return M4CResult.Success(next)
}

private fun applyStep(snapshot: SettingsSuiteSnapshot, id: String, value: Int): M4CResult<SettingsSuiteSnapshot> {
    fun inRange(range: IntRange) = if (value in range) null else outOfRange(id)
    inRange(
        when (id) {
            SettingsControlIds.APPEARANCE_TEXT_SIZE -> 11..22
            SettingsControlIds.APPEARANCE_TERMINAL_SIZE -> 8..24
            SettingsControlIds.APPEARANCE_CODE_SIZE -> 8..18
            SettingsControlIds.THREAD_INACTIVE_DAYS -> 1..90
            else -> return unknown(id)
        },
    )?.let { return it }
    val next = when (id) {
        SettingsControlIds.APPEARANCE_TEXT_SIZE -> snapshot.copy(appearance = snapshot.appearance.copy(textSizePt = value))
        SettingsControlIds.APPEARANCE_TERMINAL_SIZE -> snapshot.copy(appearance = snapshot.appearance.copy(terminalFontPt = value.toDouble()))
        SettingsControlIds.APPEARANCE_CODE_SIZE -> snapshot.copy(appearance = snapshot.appearance.copy(codeFontPt = value))
        SettingsControlIds.THREAD_INACTIVE_DAYS -> snapshot.copy(threadBehavior = snapshot.threadBehavior.copy(inactiveDays = value))
        else -> return unknown(id)
    }
    return M4CResult.Success(next)
}

private fun applyAct(snapshot: SettingsSuiteSnapshot, id: String): M4CResult<SettingsSuiteSnapshot> {
    if (id == SettingsControlIds.ACCOUNT_REFRESH) return M4CResult.Success(snapshot)
    val approvalId = when {
        id.startsWith("connector.approve.") -> id.removePrefix("connector.approve.")
        id.startsWith("connector.deny.") -> id.removePrefix("connector.deny.")
        else -> null
    }
    if (approvalId != null) {
        if (snapshot.connectorApprovals.none { it.id == approvalId }) {
            return M4CResult.Failure(M4CServiceError.NotFound("Connector approval"))
        }
        return M4CResult.Success(snapshot.copy(connectorApprovals = snapshot.connectorApprovals.filter { it.id != approvalId }))
    }
    return unknown(id)
}

private fun applyConfirmed(snapshot: SettingsSuiteSnapshot, confirmation: SettingsConfirmation): M4CResult<SettingsSuiteSnapshot> {
    val next = when (confirmation) {
        is SettingsConfirmation.SignOut -> snapshot.copy(account = snapshot.account.copy(signedIn = false))
        is SettingsConfirmation.UnbindMesh -> snapshot.copy(account = snapshot.account.copy(signedIn = false, meshBound = false))
        is SettingsConfirmation.RevokeDevice -> {
            if (snapshot.devices.none { it.id == confirmation.deviceId }) {
                return M4CResult.Failure(M4CServiceError.NotFound("Paired device"))
            }
            snapshot.copy(devices = snapshot.devices.map { if (it.id == confirmation.deviceId) it.copy(revoked = true) else it })
        }
        is SettingsConfirmation.ClearEnvironmentCache -> {
            if (snapshot.caches.none { it.id == confirmation.environmentId }) {
                return M4CResult.Failure(M4CServiceError.NotFound("Environment cache"))
            }
            snapshot.copy(caches = snapshot.caches.map { if (it.id == confirmation.environmentId) it.copy(bytes = 0) else it })
        }
        SettingsConfirmation.ClearAllCaches -> snapshot.copy(caches = snapshot.caches.map { it.copy(bytes = 0) })
        is SettingsConfirmation.ForgetMemory -> {
            if (snapshot.memory.none { it.id == confirmation.memoryId }) {
                return M4CResult.Failure(M4CServiceError.NotFound("Memory"))
            }
            snapshot.copy(memory = snapshot.memory.filter { it.id != confirmation.memoryId })
        }
        is SettingsConfirmation.AllowBackupModel -> {
            if (snapshot.goatBot.backupModels.none { it.id == confirmation.model }) {
                return M4CResult.Failure(M4CServiceError.NotFound("Backup model"))
            }
            val models = snapshot.goatBot.backupModels.map { if (it.id == confirmation.model) it.copy(allowed = true) else it }
            snapshot.copy(goatBot = snapshot.goatBot.copy(backupModels = models))
        }
        is SettingsConfirmation.ArchiveBot -> {
            if (snapshot.goatBot.members.none { it.id == confirmation.botId }) {
                return M4CResult.Failure(M4CServiceError.NotFound("Bot"))
            }
            val members = snapshot.goatBot.members.map { if (it.id == confirmation.botId) it.copy(archived = true) else it }
            snapshot.copy(goatBot = snapshot.goatBot.copy(members = members))
        }
        is SettingsConfirmation.RemoveProject -> {
            val matches = snapshot.hubInputs.selectedProjectLabel == confirmation.projectLabel ||
                snapshot.projectGroups.any { it.label == confirmation.projectLabel }
            if (!matches) return M4CResult.Failure(M4CServiceError.NotFound("Project"))
            snapshot.copy(hubInputs = snapshot.hubInputs.copy(selectedProjectLabel = null))
        }
        is SettingsConfirmation.PromoteHub -> {
            if (snapshot.machines.none { it.id == confirmation.machineId }) {
                return M4CResult.Failure(M4CServiceError.NotFound("Machine"))
            }
            snapshot.copy(
                machines = snapshot.machines.map { it.copy(isHub = it.id == confirmation.machineId) },
                hubFailover = SettingsHubFailoverState(),
            )
        }
        is SettingsConfirmation.ResetBotMemory -> snapshot
        is SettingsConfirmation.RemoveCheckout -> snapshot
    }
    return M4CResult.Success(next)
}

object SettingsSuiteFixtures {
    fun account(): SettingsAccountState = SettingsAccountState(
        signedIn = true,
        displayName = "Avery Chen",
        email = "avery@example.com",
        accountId = "acct_avery_chen_001234",
        providerLabel = "Google",
        plan = SettingsAccountPlan.PRO,
        meshBound = true,
        machineName = "Studio Mac",
        deletionPending = false,
        activeRunsCount = 0,
    )

    fun snapshot(): SettingsSuiteSnapshot {
        val studio = SettingsEnvironment(
            id = "env-studio",
            label = "Studio Mac",
            kind = SettingsEnvironmentKind.GOAT2,
            displayUrl = "studio.local",
            connected = true,
            penTarget = "pen-studio",
            memoryReachable = true,
            platform = "macos",
        )
        val build = SettingsEnvironment(
            id = "env-build",
            label = "Build Box",
            kind = SettingsEnvironmentKind.GOAT2,
            connected = true,
            penTarget = "pen-build",
        )
        return SettingsSuiteSnapshot(
            environments = listOf(studio, build),
            account = account(),
            devices = listOf(
                SettingsPairedDevice(
                    id = "phone-avery",
                    name = "Avery Phone",
                    platformLabel = "android",
                    isMeshComputer = false,
                    isCurrent = false,
                    connected = true,
                ),
            ),
            machines = listOf(
                SettingsMachine("env-studio", "Studio Mac", isHub = true, online = true, displayUrl = "studio.local"),
                SettingsMachine("env-build", "Build Box", isHub = false, online = true),
            ),
            caches = listOf(
                SettingsEnvironmentCache("env-studio", "Studio Mac", 5_242_880),
                SettingsEnvironmentCache("env-build", "Build Box", 2048),
            ),
            hubInputs = SettingsHubInputs(pairedCount = 2, fleetCount = 2),
            memory = listOf(SettingsMemoryItem("mem-1", "Prefers concise diffs", "machine", environmentId = "env-studio", path = "USER.md")),
            voiceModelsByEnvironment = SettingsMicrophoneModel.previewVoiceStates(),
            webSessions = listOf(
                SettingsWebSession(
                    sessionId = "web-1",
                    origin = "https://app.goat.si",
                    browserLabel = "Chrome on macOS",
                    ipRegion = "San Francisco, US",
                    connected = true,
                    remainingLabel = "42m left",
                ),
            ),
        )
    }

    fun diagnostics(): SettingsDiagnosticsSnapshot {
        val streamLines = listOf("env:env-studio thread:thr-demo status=idle replies=2")
        return SettingsDiagnosticsSnapshot(
            records = emptyList(),
            startupLog = SettingsStartupCrashLogStatus.KEPT,
            recordedLog = true,
            streamLines = streamLines,
            crashReportText = SettingsDiagnosticsCopy.formatCrashReport(emptyList(), "2.0.0", "preview"),
            streamReportText = SettingsDiagnosticsCopy.formatStreamReport(
                streamLines = streamLines,
                version = "2.0.0",
                build = "preview",
                copiedAtIso = "2026-12-19T00:00:00.000Z",
            ),
        )
    }

    fun licenses(): List<SettingsLicenseEntry> {
        fun entry(
            name: String,
            version: String,
            license: String,
            group: String,
            sourceUrl: String,
            noticeText: String,
        ) = SettingsLicenseEntry(
            entryKey = SettingsLicenseCatalog.entryKey("package", name, version),
            name = name,
            version = version,
            license = license,
            group = group,
            bundles = listOf("android"),
            noticeText = noticeText,
            sourceUrl = sourceUrl,
        )
        val apacheNotice = "Licensed under the Apache License, Version 2.0 (the \"License\"); you may not use this file except in compliance with the License. You may obtain a copy of the License at http://www.apache.org/licenses/LICENSE-2.0"
        return listOf(
            entry(
                name = "androidx.core:core-ktx",
                version = "1.15.0",
                license = "Apache-2.0",
                group = "AndroidX",
                sourceUrl = "https://developer.android.com/jetpack/androidx/releases/core",
                noticeText = "Copyright The Android Open Source Project\n\n$apacheNotice",
            ),
            entry(
                name = "androidx.activity:activity-compose",
                version = "1.9.3",
                license = "Apache-2.0",
                group = "AndroidX",
                sourceUrl = "https://developer.android.com/jetpack/androidx/releases/activity",
                noticeText = "Copyright The Android Open Source Project\n\n$apacheNotice",
            ),
            entry(
                name = "androidx.compose:compose-bom",
                version = "2024.12.01",
                license = "Apache-2.0",
                group = "Jetpack Compose",
                sourceUrl = "https://developer.android.com/compose",
                noticeText = "Copyright The Android Open Source Project\n\n$apacheNotice",
            ),
            entry(
                name = "org.jetbrains.kotlin:kotlin-stdlib",
                version = "2.0.21",
                license = "Apache-2.0",
                group = "Kotlin",
                sourceUrl = "https://kotlinlang.org",
                noticeText = "Copyright JetBrains s.r.o. and Kotlin Programming Language contributors.\n\n$apacheNotice",
            ),
            entry(
                name = "org.jetbrains.kotlinx:kotlinx-coroutines-android",
                version = "1.9.0",
                license = "Apache-2.0",
                group = "Kotlin",
                sourceUrl = "https://github.com/Kotlin/kotlinx.coroutines",
                noticeText = "Copyright JetBrains s.r.o. and kotlinx.coroutines contributors.\n\n$apacheNotice",
            ),
            entry(
                name = "net.java.dev.jna:jna",
                version = "5.17.0",
                license = "Apache-2.0 OR LGPL-2.1-or-later",
                group = "Native",
                sourceUrl = "https://github.com/java-native-access/jna",
                noticeText = "Java Native Access (JNA) is dual-licensed under the Apache License, Version 2.0 and the GNU Lesser General Public License, Version 2.1 or later.",
            ),
        )
    }
}

/**
 * Preview handlers that page areas add for the mutations of their own controls, tried before the shared
 * handlers in PreviewSettingsSuiteService.apply. Each returns null for a mutation it does not own. Add one line per area file.
 */
internal val PREVIEW_AREA_MUTATIONS: List<(SettingsSuiteSnapshot, SettingsMutation) -> M4CResult<SettingsSuiteSnapshot>?> = listOf(
    ::handleAccountAreaMutation,
    ::applyAppearancePreviewMutation,
    ::applyNotificationsPreviewMutation,
    ::applyAutomationAndProjectPreviewMutation,
    ::applyProjectAndArchivePreviewMutation,
)
