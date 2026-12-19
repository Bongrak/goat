package si.goat.mobile.features.settingssuite

/**
 * Memory page (RN apps/mobile/src/features/settings/SettingsMemoryRouteScreen.tsx:186-223, 305).
 */
internal fun memory(snapshot: SettingsSuiteSnapshot, ui: SettingsPageUi = SettingsPageUi()): SettingsPage {
    val envId = ui.memoryEnvironmentId
    if (envId != null) {
        val env = snapshot.environments.firstOrNull { it.id == envId }
        val hostTitle = env?.label ?: envId
        if (env != null && !env.connected) {
            return page(
                route = SettingsRoute.MEMORY,
                sections = emptyList(),
                emptyTitle = "Reconnect this environment to manage its memory.",
                emptyDetail = hostTitle,
            )
        }
        val items = snapshot.memory.filter { it.environmentId == envId }
        val rows = items.map(::memoryForgetControl)
        return page(
            route = SettingsRoute.MEMORY,
            sections = if (rows.isEmpty()) emptyList() else listOf(section(*rows.toTypedArray(), title = hostTitle)),
            emptyTitle = if (rows.isEmpty()) "No memories found" else null,
            emptyDetail = if (rows.isEmpty()) hostTitle else null,
        )
    }

    val untagged = snapshot.memory.filter { it.environmentId == null }
    if (untagged.isNotEmpty()) {
        return page(
            route = SettingsRoute.MEMORY,
            sections = listOf(section(*untagged.map(::memoryForgetControl).toTypedArray())),
        )
    }

    return page(
        route = SettingsRoute.MEMORY,
        sections = emptyList(),
        emptyTitle = "Choose the environment whose memory you want to manage.",
        emptyDetail = "Missing an environment? Connect it or update its server to use Memory.",
    )
}

private fun memoryForgetControl(item: SettingsMemoryItem): SettingsControl.Action =
    SettingsControl.Action(
        id = "memory.forget." + item.id,
        label = "Forget",
        subtitle = item.text,
        destructive = true,
        enabled = !item.forgetPending,
        effect = SettingsActionEffect.Confirm(SettingsConfirmation.ForgetMemory(item.id)),
    )
