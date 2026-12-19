package si.goat.mobile.features.cloudprojects

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch


/** Paired computer that must confirm this phone's approval key. QrApprovalSheet.tsx selectedHost. */
fun qrBindHost(state: QrApprovalUiState): QrHostOption? {
    val web = state.web
    if (web != null) {
        return web.computers.firstOrNull { it.environmentId == state.selectedHostId }
            ?: web.computers.singleOrNull()
    }
    val mesh = state.payload as? ApproveQrPayload.MeshJoin ?: return null
    if (state.mesh == null) return null
    return QrHostOption(environmentId = mesh.approverNodeId, label = mesh.approverNodeId, nodeId = mesh.approverNodeId)
}

data class ProjectAlert(
    val title: String,
    val message: String,
)

enum class QrApprovalPhase { IDLE, LOADING, REVIEW, SIGNING, SUCCESS, FAILED }

data class QrApprovalUiState(
    val phase: QrApprovalPhase = QrApprovalPhase.IDLE,
    val payload: ApproveQrPayload? = null,
    val mesh: MeshInspect? = null,
    val web: WebInspect? = null,
    val code: String = "",
    val error: String? = null,
    val nowSec: Long = 0,
    val selectedHostId: String? = null,
    val needsSignKeyBind: Boolean = false,
    val bindingKey: Boolean = false,
    val bindPendingOnDesktop: Boolean = false,
)

data class CloudProjectsUiState(
    val account: CloudAccountSnapshot = CloudAccountSnapshot(),
    val cloudRun: CloudRunCard? = null,
    val projects: List<ProjectGroup> = emptyList(),
    val pendingRemoval: ProjectRemovalPlan? = null,
    val removing: Boolean = false,
    val alert: ProjectAlert? = null,
    val qr: QrApprovalUiState = QrApprovalUiState(),
    val shares: List<IncomingShareDraft> = emptyList(),
)

/**
 * Account, cloud-run status, project removal, QR approval and the incoming share inbox.
 * Removal stops at the first failure and always passes force = true
 * (SettingsProjectOverviewRouteScreen.tsx:259-284).
 * QR approval re-checks expiry immediately before signing and refuses any signer that is not
 * Android Keystore biometric AES (QrApprovalSheet.tsx:411-490, approvalSigning.ts:65-97).
 */
class CloudAndProjectsViewModel(
    private val repository: CloudProjectsRepository,
    private val signer: ApprovalSigner = UnavailableApprovalSigner,
    nowSec: (() -> Long)? = null,
    private val nowMs: () -> Long = { nowSec?.invoke()?.times(1000L) ?: System.currentTimeMillis() },
    generateGrantId: () -> String = ::generateWebGrantId,
) : ViewModel() {
    private val _uiState = MutableStateFlow(CloudProjectsUiState())
    val uiState: StateFlow<CloudProjectsUiState> = _uiState.asStateFlow()
    private fun nowSec() = nowMs() / 1000L
    private fun isCurrent(qr: QrApprovalUiState) = _uiState.value.qr.payload === qr.payload
    private val signing = QrApprovalSigning(repository, signer, nowMs, generateGrantId, ::isCurrent)
    private var signInGeneration = 0L

    fun refreshAccount() {
        viewModelScope.launch {
            repository.refreshAccount().fold(
                onSuccess = { snapshot -> update { copy(account = snapshot) } },
                onFailure = { error -> update { copy(account = account.copy(error = messageOf(error))) } },
            )
        }
    }

    fun signIn() {
        val generation = ++signInGeneration
        viewModelScope.launch {
            update {
                copy(
                    account = account.copy(
                        status = CloudAccountStatus.SIGNING_IN,
                        browserFlow = null,
                        error = null,
                    ),
                )
            }
            val result = repository.signIn()
            if (generation != signInGeneration) return@launch
            result.fold(
                onSuccess = { snapshot -> update { copy(account = snapshot) } },
                onFailure = { error -> update { copy(account = account.copy(error = messageOf(error))) } },
            )
        }
    }

    /** apps/mobile/src/features/connection/MobileAccountSignInCard.tsx:298-303 invalidates the sign-in flow. */
    fun cancelSignIn() {
        ++signInGeneration
        viewModelScope.launch {
            repository.cancelSignIn().fold(
                onSuccess = { snapshot -> update { copy(account = snapshot) } },
                onFailure = { error -> update { copy(account = account.copy(error = messageOf(error))) } },
            )
        }
    }

    /** MobileAccountSignInCard.tsx handleContinueSignIn. Reopens the unfinished browser attempt. */
    fun continueSignIn() {
        viewModelScope.launch {
            repository.continueSignIn().fold(
                onSuccess = { snapshot -> update { copy(account = snapshot) } },
                onFailure = { error -> update { copy(account = account.copy(error = messageOf(error))) } },
            )
        }
    }

    fun signOut() {
        viewModelScope.launch {
            repository.signOut().fold(
                onSuccess = { update { copy(account = CloudAccountSnapshot()) } },
                onFailure = { error -> update { copy(account = account.copy(error = messageOf(error))) } },
            )
        }
    }

    fun requestMachineApproval(nodeId: String) {
        viewModelScope.launch {
            update { copy(account = account.copy(busyMachineId = nodeId, error = null)) }
            repository.requestMachineApproval(nodeId).fold(
                onSuccess = { snapshot -> update { copy(account = snapshot.copy(busyMachineId = null)) } },
                onFailure = { error ->
                    update { copy(account = account.copy(busyMachineId = null, error = messageOf(error))) }
                },
            )
        }
    }

    fun loadCloudRun(threadId: String) {
        viewModelScope.launch {
            repository.latestCloudRun(threadId).onSuccess { card -> update { copy(cloudRun = card) } }
        }
    }

    fun retryCloudRun(threadId: String) {
        viewModelScope.launch {
            if (repository.retryCloudRun(threadId).isSuccess) {
                repository.latestCloudRun(threadId).onSuccess { card -> update { copy(cloudRun = card) } }
            }
        }
    }

    fun loadProjects() {
        viewModelScope.launch {
            repository.projects().onSuccess { groups -> update { copy(projects = groups) } }
        }
    }

    private var removalGeneration = 0L

    /** apps/mobile/src/features/settings/SettingsProjectOverviewRouteScreen.tsx:242-284.
     * Android also suspends to look up threads before presenting the confirmation.
     */
    fun requestRemoval(groupId: String, memberProjectIds: List<String>? = null) {
        if (_uiState.value.removing) return
        val generation = ++removalGeneration
        viewModelScope.launch {
            if (generation != removalGeneration || _uiState.value.removing) return@launch
            val group = _uiState.value.projects.firstOrNull { it.id == groupId } ?: return@launch
            val members = if (memberProjectIds == null) {
                group.members
            } else {
                group.members.filter { it.projectId in memberProjectIds }
            }
            if (members.isEmpty()) return@launch
            if (refuseOperate(members)) return@launch
            update { copy(pendingRemoval = null) }
            val threads = repository.projectThreads(group.id)
            if (generation != removalGeneration || _uiState.value.removing) return@launch
            val loaded = threads.getOrElse { error ->
                update {
                    copy(
                        pendingRemoval = null,
                        alert = ProjectAlert("Failed to remove project", messageOf(error)),
                    )
                }
                return@launch
            }
            val plan = ProjectRemovalPlanner.plan(group, members, loaded.first, loaded.second)
            update { copy(pendingRemoval = plan, alert = null) }
        }
    }

    fun confirmRemoval() {
        viewModelScope.launch {
            val plan = _uiState.value.pendingRemoval ?: return@launch
            if (_uiState.value.removing) return@launch
            update { copy(removing = true) }
            if (refuseOperate(plan.members)) return@launch
            for (member in plan.members) {
                if (refuseOperate(listOf(member))) return@launch
                val deleted = repository.deleteProject(member.projectId, force = true)
                if (deleted.isFailure) {
                    update {
                        copy(
                            removing = false,
                            pendingRemoval = null,
                            alert = ProjectAlert(
                                "Failed to remove " + '"' + member.title + '"',
                                messageOf(deleted.exceptionOrNull() ?: IllegalStateException()),
                            ),
                        )
                    }
                    return@launch
                }
            }
            update { copy(removing = false, pendingRemoval = null) }
            repository.projects().onSuccess { groups -> update { copy(projects = groups) } }
        }
    }

    fun cancelRemoval() {
        if (_uiState.value.removing) return
        removalGeneration++
        update { copy(pendingRemoval = null) }
    }

    fun dismissAlert() {
        viewModelScope.launch { update { copy(alert = null) } }
    }

    fun scanQr(raw: String) {
        viewModelScope.launch {
            val now = nowSec()
            when (val classified = ApproveQrParser.classify(raw, now)) {
                null -> Unit
                is ApproveQrClassification.Invalid -> failQr(classified.reason, now, null)
                is ApproveQrClassification.Expired -> failQr(classified.reason, now, null)
                is ApproveQrClassification.Valid -> when (val payload = classified.payload) {
                    is ApproveQrPayload.MeshJoin -> openMesh(payload, now)
                    is ApproveQrPayload.TempWeb -> openWeb(payload, now)
                }
            }
        }
    }

    fun updateCode(code: String) {
        viewModelScope.launch { updateQr { copy(code = code, error = null) } }
    }

    fun selectHost(id: String) {
        viewModelScope.launch {
            updateQr {
                if (phase != QrApprovalPhase.REVIEW || bindingKey || selectedHostId == id) this
                else copy(selectedHostId = id, needsSignKeyBind = false, bindPendingOnDesktop = false, error = null)
            }
        }
    }

    fun approveQr() {
        viewModelScope.launch {
            val qr = _uiState.value.qr
            val payload = qr.payload ?: return@launch
            if (qr.phase != QrApprovalPhase.REVIEW || qr.bindingKey) return@launch
            when (payload) {
                is ApproveQrPayload.MeshJoin -> approveMesh(qr, payload)
                is ApproveQrPayload.TempWeb -> approveWeb(qr, payload)
            }
        }
    }

    fun closeQr() {
        viewModelScope.launch { update { copy(qr = QrApprovalUiState()) } }
    }

    fun loadShares() {
        viewModelScope.launch {
            repository.pendingShares().onSuccess { incoming ->
                update { copy(shares = IncomingShareModel.sortAndDedupe(incoming)) }
            }
        }
    }

    fun dismissShare(id: String) {
        viewModelScope.launch {
            if (repository.dismissShare(id).isSuccess) {
                update { copy(shares = shares.filterNot { it.id == id }) }
            }
        }
    }

    private suspend fun openMesh(payload: ApproveQrPayload.MeshJoin, now: Long) {
        updateQr {
            QrApprovalUiState(phase = QrApprovalPhase.LOADING, payload = payload, nowSec = now)
        }
        val inspection = repository.inspectMeshJoin(payload)
        if (_uiState.value.qr.payload !== payload) return
        inspection.fold(
            onSuccess = { mesh ->
                if (!mesh.matches(payload)) {
                    failQr(QrVerification.userMessage("pubkey_hash_mismatch", null), now, payload)
                    return
                }
                updateQr {
                    copy(
                        phase = QrApprovalPhase.REVIEW,
                        mesh = mesh,
                        web = null,
                        error = null,
                        nowSec = now,
                        selectedHostId = null,
                    )
                }
            },
            onFailure = { error -> failQr(approvalError(error), now, payload) },
        )
    }

    private suspend fun openWeb(payload: ApproveQrPayload.TempWeb, now: Long) {
        updateQr {
            QrApprovalUiState(phase = QrApprovalPhase.LOADING, payload = payload, nowSec = now)
        }
        val inspection = repository.inspectTempWeb(payload)
        if (_uiState.value.qr.payload !== payload) return
        inspection.fold(
            onSuccess = { web ->
                if (web.origin != payload.origin) {
                    failQr(QrVerification.userMessage("origin_not_allowed", null), now, payload)
                    return
                }
                if (!web.matches(payload)) {
                    failQr(QrVerification.userMessage("pubkey_hash_mismatch", null), now, payload)
                    return
                }
                updateQr {
                    copy(
                        phase = QrApprovalPhase.REVIEW,
                        web = web,
                        mesh = null,
                        error = null,
                        nowSec = now,
                        selectedHostId = web.computers.firstOrNull()?.environmentId,
                    )
                }
            },
            onFailure = { error -> failQr(approvalError(error), now, payload) },
        )
    }

    private suspend fun approveMesh(qr: QrApprovalUiState, payload: ApproveQrPayload.MeshJoin) {
        if (qr.mesh == null) {
            updateQr { copy(error = "QR details have not loaded yet.") }
            return
        }
        val normalized = QrVerification.normalizeMeshCode(qr.code)
        if (normalized == null) {
            updateQr { copy(error = "Enter all 6 verification digits shown on the new computer.") }
            return
        }
        submit(qr) { signing.approveMesh(qr, payload, normalized) }
    }

    private suspend fun approveWeb(qr: QrApprovalUiState, payload: ApproveQrPayload.TempWeb) {
        if (qr.web == null) {
            updateQr { copy(error = "Web login QR details have not loaded yet.") }
            return
        }
        if (!QrVerification.isValidWebMatch(qr.code)) {
            updateQr { copy(error = "Enter the 2-digit number shown on the browser.") }
            return
        }
        val host = qr.web.computers.firstOrNull { it.environmentId == qr.selectedHostId }
        if (host == null) {
            updateQr { copy(error = "Connect a paired GOAT 2 computer first.") }
            return
        }
        submit(qr) { signing.approveWeb(qr, payload, host) }
    }

    private suspend fun submit(qr: QrApprovalUiState, approve: suspend () -> Unit) {
        updateQr { copy(phase = QrApprovalPhase.SIGNING, error = null) }
        handleSigningErrors(qr) {
            approve()
            if (isCurrent(qr)) {
                updateQr { copy(phase = QrApprovalPhase.SUCCESS, error = null, nowSec = nowSec()) }
            }
        }
    }

    private suspend fun handleSigningErrors(qr: QrApprovalUiState, action: suspend () -> Unit) {
        try {
            action()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Exception) {
            if (!isCurrent(qr)) return
            updateQr {
                copy(
                    phase = QrApprovalPhase.REVIEW,
                    bindingKey = false,
                    error = approvalError(error),
                    nowSec = nowSec(),
                    needsSignKeyBind = needsSignKeyBind || signKeyRequired(error),
                )
            }
        }
    }

    fun requestApprovalKeyBinding() {
        viewModelScope.launch {
            val qr = _uiState.value.qr
            if (qr.phase != QrApprovalPhase.REVIEW || !qr.needsSignKeyBind || qr.bindingKey) return@launch
            val host = qrBindHost(qr)
            if (host == null) {
                updateQr { copy(error = "Connect a paired GOAT 2 computer first.") }
                return@launch
            }
            updateQr { copy(bindingKey = true, error = null) }
            handleSigningErrors(qr) {
                val result = signing.bind(qr, host)
                if (isCurrent(qr)) {
                    updateQr {
                        copy(
                            bindingKey = false,
                            needsSignKeyBind = !result.alreadyBoundSameKey,
                            bindPendingOnDesktop = !result.alreadyBoundSameKey,
                            error = null,
                        )
                    }
                }
            }
        }
    }

    private fun refuseOperate(members: List<ProjectCheckout>): Boolean {
        val denied = members.firstOrNull { !it.canOperate } ?: return false
        val environment = denied.environmentLabel?.takeIf { it.isNotBlank() } ?: "this environment"
        update {
            copy(
                pendingRemoval = null,
                removing = false,
                alert = ProjectAlert(
                    "Failed to remove project",
                    "This connection cannot change projects in " + environment + ".",
                ),
            )
        }
        return true
    }

    private fun failQr(reason: String, now: Long, payload: ApproveQrPayload?) {
        update {
            copy(
                qr = QrApprovalUiState(
                    phase = QrApprovalPhase.FAILED,
                    payload = payload,
                    error = reason,
                    nowSec = now,
                ),
            )
        }
    }

    private fun signKeyRequired(error: Throwable): Boolean =
        (error as? ApprovalSigningException)?.code == "approval_sign_key_required" ||
            error.message == QrVerification.BIND_REQUIRED

    private fun approvalError(error: Throwable): String {
        val code = (error as? ApprovalSigningException)?.code
        return QrVerification.userMessage(code, error.message)
    }

    private fun messageOf(error: Throwable): String =
        error.message?.takeIf { it.isNotBlank() } ?: "An error occurred."

    private fun update(block: CloudProjectsUiState.() -> CloudProjectsUiState) {
        _uiState.update { it.block() }
    }

    private fun updateQr(block: QrApprovalUiState.() -> QrApprovalUiState) {
        update { copy(qr = qr.block()) }
    }
}
