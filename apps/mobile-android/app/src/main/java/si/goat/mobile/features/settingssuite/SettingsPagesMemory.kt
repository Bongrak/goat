package si.goat.mobile.features.settingssuite

// Memory page (RN SettingsMemoryRouteScreen).

internal fun memory(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val rows = snapshot.memory.map { item ->
        SettingsControl.Action(
            id = "memory.forget." + item.id,
            label = "Forget",
            subtitle = item.text,
            destructive = true,
            enabled = !item.forgetPending,
            effect = SettingsActionEffect.Confirm(SettingsConfirmation.ForgetMemory(item.id)),
        )
    }
    return page(SettingsRoute.MEMORY, listOf(section(
*rows.toTypedArray()
)))
}
