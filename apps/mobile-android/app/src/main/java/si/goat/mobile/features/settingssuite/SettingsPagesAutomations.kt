package si.goat.mobile.features.settingssuite

// Automation pages: GOAT Bot, channels, connectors, scheduled tasks.

internal fun goatBot(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val prefs = snapshot.goatBot
    return page(
        SettingsRoute.GOAT_BOT,
        listOf(
            section(
info("goatBot.home", "Home computer", prefs.homeComputer ?: "Not chosen yet")
),
            section(
toggle(SettingsControlIds.GOAT_BOT_SHOW_THREADS, "Show GOAT Bot threads", prefs.showGoatBotThreads),
toggle(SettingsControlIds.GOAT_BOT_SEPARATE_MEMORY, "Keep memory separate", prefs.keepMemorySeparate, "Changing memory needs the computer connected."),
toggle(SettingsControlIds.GOAT_BOT_AUTO_WORKER, "Automatically choose a worker computer", prefs.autoWorker),
toggle(SettingsControlIds.GOAT_BOT_ASK, "Ask before switching", prefs.askBeforeSwitching, "If its model can't run, GOAT asks you before using another one."),
info("goatBot.model", "GOAT Bot model", prefs.model.ifBlank { "Not chosen yet" })
),
        ),
    )
}

internal fun channels(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val rows = SettingsChannelPlatform.entries.map { platform ->
        val channel = snapshot.channels.firstOrNull { it.platform == platform }
        info("channel." + platform.name, platform.name.lowercase().replaceFirstChar { it.titlecase() }, if (channel?.connected == true) channel.workspaceLabel.ifBlank { "Connected" } else "Not connected")
    }
    return page(SettingsRoute.CHANNELS, listOf(section(
*rows.toTypedArray(),
footer = "Channels run on the computer GOAT Bot works from."
)))
}

internal fun connectors(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val rows = buildList {
        snapshot.connectorApprovals.forEach { approval ->
            add(SettingsControl.Action("connector.approve." + approval.id, "Approve", subtitle = approval.name))
            add(SettingsControl.Action("connector.deny." + approval.id, "Deny", subtitle = approval.name, destructive = true))
        }
        snapshot.connectors.forEach { connector ->
            add(info("connector." + connector.id, connector.name, connector.status.label + " · " + connector.access.label))
        }
    }
    return page(SettingsRoute.CONNECTORS, listOf(section(
*rows.toTypedArray(),
title = "Installed connectors"
)))
}

internal fun scheduled(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val rows = snapshot.scheduledTasks.map { task -> info("task." + task.id, task.title, task.scheduleLabel) }
    return page(
        SettingsRoute.SCHEDULED_TASKS,
        listOf(section(
*rows.toTypedArray()
)),
        emptyTitle = if (rows.isEmpty()) "Connect an environment to view and create scheduled tasks." else null,
    )
}
