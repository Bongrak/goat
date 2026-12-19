package si.goat.mobile.features.settingssuite

// Project overview and archived threads pages.

internal fun overview(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val label = snapshot.hubInputs.selectedProjectLabel ?: "Unavailable project"
    return page(
        SettingsRoute.PROJECT_OVERVIEW,
        listOf(
            section(
info("project.label", "Project", label),
SettingsControl.Action(
                    id = "project.remove",
                    label = "Remove project",
                    destructive = true,
                    effect = SettingsActionEffect.Confirm(SettingsConfirmation.RemoveProject(label)),
                )
),
        ),
    )
}

internal fun archived(snapshot: SettingsSuiteSnapshot, ui: SettingsPageUi): SettingsPage {
    val query = SettingsSearch.fold(ui.archivedQuery)
    val sorted = snapshot.archived.sortedBy { if (ui.archivedNewestFirst) -it.archivedAtMillis else it.archivedAtMillis }
    val rows = sorted.filter { query.isEmpty() || SettingsSearch.fold(it.title).contains(query) }
        .map { thread -> info("archived." + thread.id, thread.title, thread.machine) }
    return page(SettingsRoute.ARCHIVED_THREADS, listOf(section(
*rows.toTypedArray()
)))
}
