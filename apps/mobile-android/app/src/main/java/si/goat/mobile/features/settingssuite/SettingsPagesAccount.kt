package si.goat.mobile.features.settingssuite

// Account, deletion, machines and hub devices pages (RN SettingsAccountRouteScreen, SettingsAccountDeleteRouteScreen, SettingsEnvironmentsRouteScreen, SettingsHubNodesRouteScreen).

internal fun deletion(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val pending = snapshot.account.deletionPending
    val runs = snapshot.account.activeRunsCount
    // RN SettingsAccountDeleteRouteScreen.tsx:222-276: warning, deleted, kept and active-run blocks.
    // Info labels are the bullet lines; the delete form draws them as a list.
    val blocks = buildList {
        add(
            section(
                title = "Before you delete",
                footer = if (pending) {
                    "Your previous cloud account deletion did not finish. Confirm below to retry completing it."
                } else {
                    "Deleting your GOAT Cloud account is permanent and cannot be undone."
                },
            ),
        )
        add(
            section(
                info("account.delete.deleted.identity", "GOAT Cloud account and linked sign-in identity", ""),
                info("account.delete.deleted.entitlement", "Early Access and managed E2EE relay entitlement", ""),
                info("account.delete.deleted.push", "Remote push tokens and mesh account binding", ""),
                info(
                    "account.delete.deleted.offline",
                    "Offline computers may keep local sessions until they reconnect or you sign out locally.",
                    "",
                ),
                title = "Permanently deleted",
            ),
        )
        add(
            section(
                info("account.delete.kept.projects", "Local projects and git repositories", ""),
                info(
                    "account.delete.kept.history",
                    "Local thread history in ~/.goat2 (unless you delete local files separately)",
                    "",
                ),
                title = "Stays on your computer",
            ),
        )
        if (runs > 0) {
            add(
                section(
                    title = "$runs active agent run(s) on this computer",
                    footer = "Active runs will keep working locally, but cloud relay and remote sync will disconnect immediately.",
                ),
            )
        }
    }
    return SettingsPage(SettingsRoute.ACCOUNT_DELETE, SettingsAccountDeletion.title(pending), blocks)
}

internal fun account(snapshot: SettingsSuiteSnapshot, ui: SettingsPageUi): SettingsPage {
    val account = snapshot.account
    if (!account.signedIn && !account.deletionPending) {
        return page(
            SettingsRoute.ACCOUNT,
            listOf(
                section(
info("account.signedOut", "Not signed in", "Sign in on your GOAT desktop app to connect your cloud account and relay."),
footer = "Cloud relay remains disconnected on this machine until you sign in again."
),
            ),
        )
    }
    val signOut = SettingsConfirmation.SignOut(account.displayName.ifBlank { account.email }, account.machineName)
    val unbind = SettingsConfirmation.UnbindMesh(account.machineName)
    return page(
        SettingsRoute.ACCOUNT,
        listOf(
            section(
info("account.name", "Name", account.displayName),
info("account.email", "Email", account.email),
info("account.provider", "Provider", account.providerLabel),
info("account.plan", "Plan", account.plan.label),
info("account.id", "Account ID", account.maskedAccountId(ui.revealAccountId)),
info("account.mesh", "Mesh binding", if (account.meshBound) "Bound to account" else "Not bound")
),
            section(
SettingsControl.Action(SettingsControlIds.ACCOUNT_SIGN_OUT, "Sign out", effect = SettingsActionEffect.Confirm(signOut), destructive = true),
SettingsControl.Action(SettingsControlIds.ACCOUNT_REFRESH, "Refresh status"),
title = "Session",
footer = "Signs out this machine only. Local projects and threads stay."
),
            section(
*deviceControls(snapshot),
title = "Paired devices",
footer = "1-tap revocation immediately removes a device and rotates account keys."
),
            section(
SettingsControl.Action(SettingsControlIds.ACCOUNT_UNBIND, "Unbind mesh from account", effect = SettingsActionEffect.Confirm(unbind), destructive = true),
SettingsControl.Navigate(SettingsControlIds.ACCOUNT_DELETE, "Delete account", SettingsRoute.ACCOUNT_DELETE, "Permanently delete your GOAT Cloud account, relay access, and bindings."),
title = "Danger zone"
),
        ),
    )
}

internal fun deviceControls(snapshot: SettingsSuiteSnapshot): Array<SettingsControl> {
    if (snapshot.devices.isEmpty()) {
        return arrayOf(info("account.devices.empty", "Paired devices", "No other paired phones or mesh computers listed."))
    }
    return snapshot.devices.map { device ->
        SettingsControl.Action(
            id = "account.revoke." + device.id,
            label = if (device.revoked) "Revoked" else "Revoke",
            subtitle = device.displayName + " · " + device.subtitle(),
            destructive = true,
            enabled = !device.revoked,
            effect = SettingsActionEffect.Confirm(SettingsConfirmation.RevokeDevice(device.id, device.displayName)),
        )
    }.toTypedArray()
}

internal fun machines(snapshot: SettingsSuiteSnapshot): SettingsPage {
    // RN SettingsEnvironmentsRouteScreen.tsx:111,145-156: unpaired empty copy + Pair a machine action.
    if (snapshot.machines.isEmpty()) {
        return page(
            SettingsRoute.PAIRED_HOSTS,
            listOf(
                section(
                    SettingsControl.Action(
                        SettingsControlIds.PAIR_MACHINE,
                        "Pair a machine",
                        effect = SettingsActionEffect.External("pair.machine"),
                    ),
                ),
            ),
            emptyTitle = "No machine paired",
            emptyDetail = "Pair this phone with a computer running GOAT to reach its bots, threads, and approvals here.",
        )
    }
    val online = snapshot.machines.count { it.online }
    val hub = snapshot.machines.firstOrNull { it.isHub }
    return page(
        SettingsRoute.PAIRED_HOSTS,
        listOf(
            section(
info("machines.hub", "Hub", hub?.label ?: "No Hub selected"),
info("machines.fleet", "Fleet", "$online/" + snapshot.machines.size + " online"),
SettingsControl.Action(SettingsControlIds.PAIR_MACHINE, "Pair another machine", effect = SettingsActionEffect.External("pair.machine")),
title = "Hub",
footer = "Always-on primary machine that coordinates your fleet, mobile sync, and bots."
),
        ),
    )
}

internal fun hubDevices(snapshot: SettingsSuiteSnapshot): SettingsPage {
    // RN SettingsHubNodesRouteScreen.tsx:131-141,278,439-445: empty state copy when no hub or no devices.
    val rows = snapshot.hubDevices.map { device ->
        info("hub." + device.id, device.label, if (device.connected) "Connected" else "Not connected")
    }
    val hasConnectedHub = snapshot.environments.any { it.connected }
    return page(
        SettingsRoute.HUB_DEVICES,
        listOf(
            section(
                *rows.toTypedArray(),
            ),
        ),
        emptyTitle = if (rows.isEmpty()) "No devices added yet." else null,
        emptyDetail = if (rows.isEmpty()) {
            if (hasConnectedHub) {
                "Add devices from the hub's Settings on desktop or web."
            } else {
                "Select a connected hub in Settings to see its devices."
            }
        } else {
            null
        },
    )
}
