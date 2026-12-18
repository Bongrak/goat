package si.goat.mobile.features.cloudprojects

/**
 * Cloud account, cloud-run status, project removal, QR approval and the incoming share inbox.
 *
 * React Native is the source of truth. Apple sign-in is omitted because the Android card returns null
 * for it (apps/mobile/src/features/connection/MobileAccountSignInCard.tsx).
 * The pure rules live in the sibling files in this package. This file is the repository seam.
 */

data class ApprovalKeyBindResult(
    val alreadyBoundSameKey: Boolean,
)

interface CloudProjectsRepository {
    suspend fun refreshAccount(): Result<CloudAccountSnapshot>
    suspend fun signIn(): Result<CloudAccountSnapshot>

    /**
     * Ends the browser sign-in and returns the session to signed out.
     * MobileAccountSignInCard.tsx:298-303. handleCancelSignIn bumps the flow generation,
     * ends the browser flow, stops polling, and clears the error.
     * There is no live browser session in this default, so the result is signed out with no error.
     */
    suspend fun cancelSignIn(): Result<CloudAccountSnapshot> = Result.success(
        CloudAccountSnapshot(
            status = CloudAccountStatus.SIGNED_OUT,
            account = null,
            roomState = CloudRoomState.IDLE,
            pendingApproval = null,
            error = null,
            browserFlow = null,
            busyMachineId = null,
        ),
    )

    /**
     * Reopens the browser for the attempt the person left unfinished.
     * MobileAccountSignInCard.tsx handleContinueSignIn. This does not claim the account signed in.
     */
    suspend fun continueSignIn(): Result<CloudAccountSnapshot> = Result.success(
        CloudAccountSnapshot(
            status = CloudAccountStatus.SIGNING_IN,
            browserFlow = BrowserFlowState.WAITING,
            error = null,
        ),
    )

    suspend fun signOut(): Result<Unit>
    suspend fun requestMachineApproval(nodeId: String): Result<CloudAccountSnapshot>
    suspend fun latestCloudRun(threadId: String): Result<CloudRunCard?>
    suspend fun retryCloudRun(threadId: String): Result<Unit>
    suspend fun projects(): Result<List<ProjectGroup>>
    suspend fun projectThreads(groupId: String): Result<Pair<List<ProjectThreadRef>, Int?>>
    suspend fun deleteProject(projectId: String, force: Boolean): Result<Unit>
    suspend fun inspectMeshJoin(payload: ApproveQrPayload.MeshJoin): Result<MeshInspect>
    suspend fun inspectTempWeb(payload: ApproveQrPayload.TempWeb): Result<WebInspect>
    suspend fun approve(payload: ApproveQrPayload, signature: String, code: String): Result<Unit>

    /**
     * Asks the selected computer to pin this phone's biometric approval key.
     * QrApprovalSheet.tsx:379-409. A repository that cannot reach the computer must not report the key as bound.
     */
    suspend fun requestApprovalKeyBinding(hostId: String, signature: String): Result<ApprovalKeyBindResult> {
        if (hostId.isBlank() || signature.isBlank()) {
            return Result.failure(
                ApprovalSigningException(
                    code = "ERR_APPROVAL_SIGNING_UNAVAILABLE",
                    message = "Could not complete approval.",
                ),
            )
        }
        return Result.failure(
            ApprovalSigningException(
                code = "approval_sign_key_required",
                message = QrVerification.BIND_REQUIRED,
            ),
        )
    }

    suspend fun pendingShares(): Result<List<IncomingShareDraft>>
    suspend fun dismissShare(id: String): Result<Unit>
}

/** In-memory sample used by previews. It does not talk to a live host. */
class PreviewCloudProjectsRepository : CloudProjectsRepository {
    private var account = CloudAccountSnapshot(
        status = CloudAccountStatus.SIGNED_IN,
        account = CloudAccount(
            accountId = "acct-preview",
            email = "jun@trygoat.ai",
            machines = listOf(
                CloudMachine(nodeId = "node-mbp", name = "MacBook Pro", online = true),
                CloudMachine(nodeId = "node-mini", name = "Mac mini", online = false),
            ),
        ),
        roomState = CloudRoomState.CONNECTED,
    )
    private var cloudRun: CloudRunCard? = CloudRunCard(
        provider = "Codex",
        phase = CloudRunPhase.RUNNING,
        title = CloudRunPresenter.headline("Codex", CloudRunPhase.RUNNING),
        message = null,
        stages = listOf(
            CloudRunStage("prepare", "Prepare launch", CloudRunStageStatus.DONE),
            CloudRunStage("run", "Run in the cloud", CloudRunStageStatus.RUNNING, detail = "Running tests"),
        ),
        startedAtMs = null,
        endedAtMs = null,
        taskUrl = "https://cloud.example/t/1",
        prUrl = null,
    )
    private val groups = mutableListOf(
        ProjectGroup(
            id = "group-goat",
            name = "goat",
            members = listOf(
                ProjectCheckout("proj-mbp", "goat", "env-mbp", "MacBook Pro", "/src/goat"),
                ProjectCheckout("proj-mini", "goat", "env-mini", "Mac mini", "/src/goat-mini"),
            ),
        ),
    )
    private val threads = listOf(
        ProjectThreadRef("thread-1", "proj-mbp"),
        ProjectThreadRef("thread-2", "proj-mini"),
    )
    private val shares = mutableListOf(
        IncomingShareDraft(
            id = "share-1",
            createdAtMs = 1_700_000_000_000L,
            text = "Notes from the desktop",
            attachments = listOf(
                IncomingShareAttachment(
                    uri = "file:///data/user/0/si.goat.mobile/cache/shared-0f8fad5b-d9cb-469f-a165-70867728950e/notes.txt",
                    name = "notes.txt",
                    mimeType = "text/plain",
                    sizeBytes = 128L,
                ),
            ),
            warnings = listOf("One shared file could not be read."),
        ),
    )
    private val hosts = listOf(QrHostOption("env-mbp", "MacBook Pro"))

    override suspend fun refreshAccount(): Result<CloudAccountSnapshot> = Result.success(account)

    override suspend fun signIn(): Result<CloudAccountSnapshot> {
        val existing = account.account ?: CloudAccount("acct-preview", "jun@trygoat.ai", emptyList())
        account = account.copy(
            status = CloudAccountStatus.SIGNED_IN,
            account = existing,
            browserFlow = null,
            error = null,
        )
        return Result.success(account)
    }

    override suspend fun signOut(): Result<Unit> {
        account = CloudAccountSnapshot()
        return Result.success(Unit)
    }

    override suspend fun requestMachineApproval(nodeId: String): Result<CloudAccountSnapshot> {
        val machine = account.account?.machines?.firstOrNull { it.nodeId == nodeId }
            ?: return Result.failure(IllegalStateException())
        account = account.copy(
            status = CloudAccountStatus.AWAITING_APPROVAL,
            pendingApproval = PendingMachineApproval(machine.nodeId, machine.name, "123456"),
            busyMachineId = null,
            error = null,
        )
        return Result.success(account)
    }

    override suspend fun latestCloudRun(threadId: String): Result<CloudRunCard?> = Result.success(cloudRun)

    override suspend fun retryCloudRun(threadId: String): Result<Unit> {
        val current = cloudRun ?: return Result.success(Unit)
        cloudRun = current.copy(
            phase = CloudRunPhase.RUNNING,
            title = CloudRunPresenter.headline(current.provider, CloudRunPhase.RUNNING),
            message = null,
        )
        return Result.success(Unit)
    }

    override suspend fun projects(): Result<List<ProjectGroup>> = Result.success(groups.toList())

    override suspend fun projectThreads(groupId: String): Result<Pair<List<ProjectThreadRef>, Int?>> {
        val group = groups.firstOrNull { it.id == groupId }
            ?: return Result.success(emptyList<ProjectThreadRef>() to 0)
        val ids = group.members.map { it.projectId }.toSet()
        return Result.success(threads.filter { it.projectId in ids } to 0)
    }

    override suspend fun deleteProject(projectId: String, force: Boolean): Result<Unit> {
        // RN shows the server error, or "An error occurred." (SettingsProjectOverviewRouteScreen.tsx:278).
        if (!force) return Result.failure(IllegalStateException())
        var removed = false
        val next = mutableListOf<ProjectGroup>()
        for (group in groups) {
            val members = group.members.filterNot { it.projectId == projectId }
            if (members.size != group.members.size) removed = true
            if (members.isNotEmpty()) next += group.copy(members = members)
        }
        if (!removed) return Result.failure(IllegalStateException())
        groups.clear()
        groups += next
        return Result.success(Unit)
    }

    override suspend fun inspectMeshJoin(payload: ApproveQrPayload.MeshJoin): Result<MeshInspect> =
        Result.success(
            MeshInspect(
                deviceName = "Mac Studio",
                os = "macOS",
                network = null,
                account = account.account?.email,
                hostFingerprint = "SHA256:ab",
                expiresAtMs = payload.expSec * 1000L,
            ),
        )

    override suspend fun inspectTempWeb(payload: ApproveQrPayload.TempWeb): Result<WebInspect> =
        Result.success(
            WebInspect(
                origin = payload.origin,
                browser = "Chrome",
                network = null,
                computers = hosts,
                expiresAtMs = payload.expSec * 1000L,
            ),
        )

    override suspend fun approve(payload: ApproveQrPayload, signature: String, code: String): Result<Unit> =
        Result.success(Unit)

    override suspend fun pendingShares(): Result<List<IncomingShareDraft>> =
        Result.success(IncomingShareModel.sortAndDedupe(shares.toList()))

    override suspend fun dismissShare(id: String): Result<Unit> {
        val before = shares.size
        shares.removeAll { it.id == id }
        return if (shares.size == before) {
            Result.failure(IllegalStateException("The shared content is no longer in the inbox."))
        } else {
            Result.success(Unit)
        }
    }

    override suspend fun cancelSignIn(): Result<CloudAccountSnapshot> {
        account = CloudAccountSnapshot()
        return Result.success(account)
    }

    override suspend fun continueSignIn(): Result<CloudAccountSnapshot> {
        account = account.copy(
            status = CloudAccountStatus.SIGNING_IN,
            browserFlow = BrowserFlowState.WAITING,
            error = null,
            pendingApproval = null,
            busyMachineId = null,
        )
        return Result.success(account)
    }

    override suspend fun requestApprovalKeyBinding(
        hostId: String,
        signature: String,
    ): Result<ApprovalKeyBindResult> {
        if (hostId.isBlank() || signature.isBlank()) {
            return Result.failure(
                ApprovalSigningException(
                    code = "ERR_APPROVAL_SIGNING_UNAVAILABLE",
                    message = "Could not complete approval.",
                ),
            )
        }
        return Result.success(ApprovalKeyBindResult(alreadyBoundSameKey = false))
    }
}
