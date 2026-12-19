package si.goat.mobile.features.settingssuite

// Decision inbox page (RN SettingsDecisionInboxRouteScreen).

internal fun decisions(snapshot: SettingsSuiteSnapshot, ui: SettingsPageUi): SettingsPage {
    val visible = snapshot.decisions.filter { ui.showAnsweredDecisions || it.state == SettingsDecisionState.OPEN }
    val rows = visible.map { item -> info("decision." + item.id, item.title, item.state.name.lowercase().replaceFirstChar { it.titlecase() }) }
    val empty = if (ui.showAnsweredDecisions) "No decisions yet." else "No open decisions."
    return page(
        SettingsRoute.DECISION_INBOX,
        listOf(section(
toggle(SettingsControlIds.DECISIONS_SHOW_ANSWERED, "Show answered", ui.showAnsweredDecisions),
*rows.toTypedArray()
)),
        emptyTitle = if (visible.isEmpty()) empty else null,
    )
}
