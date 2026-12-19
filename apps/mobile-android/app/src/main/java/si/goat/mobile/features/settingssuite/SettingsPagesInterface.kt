package si.goat.mobile.features.settingssuite

// Interface pages: notifications, appearance, language, navigation tabs, microphone.

internal fun notifications(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val prefs = snapshot.notifications
    val quiet = if (prefs.quietHoursEnabled) prefs.quietStart + " – " + prefs.quietEnd else "Mute non-urgent alerts during your scheduled quiet window."
    return page(
        SettingsRoute.NOTIFICATIONS,
        listOf(
            section(
toggle(SettingsControlIds.NOTIFICATIONS_BOT_ALERTS, "Bot alerts on this device", prefs.botAlertsOnDevice, "Show alerts from paired computers while GOAT is running."),
title = "GOAT Bot"
),
            section(
toggle(SettingsControlIds.NOTIFICATIONS_QUIET, "Quiet hours", prefs.quietHoursEnabled, quiet),
toggle(SettingsControlIds.NOTIFICATIONS_NEEDS_YOU, "Needs you bypasses quiet hours", prefs.needsYouBypassesQuietHours, "Still alert for approvals, questions, and sign-in codes."),
toggle(SettingsControlIds.NOTIFICATIONS_ONLY_AWAY, "Only notify phone when away", prefs.onlyWhenAway, "Avoid buzzing your phone while you are actively using GOAT on desktop."),
title = "Delivery & quiet hours"
),
            section(
choice(SettingsControlIds.NOTIFICATIONS_FINISHED, "Finished turns", SettingsFinishedTurnAlerts.entries.map { it.label }, selected(SettingsFinishedTurnAlerts.entries, prefs.finishedTurns)),
title = "Finished turns"
),
            section(
choice(SettingsControlIds.NOTIFICATIONS_GRACE, "Desktop grace before phone alert", SettingsDesktopGrace.entries.map { it.label }, selected(SettingsDesktopGrace.entries, prefs.desktopGrace)),
title = "Desktop grace before phone alert"
),
        ),
    )
}

internal fun appearance(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val prefs = snapshot.appearance
    val controls = buildList {
        add(choice(SettingsControlIds.APPEARANCE_SCHEME, "Color scheme", SettingsColorScheme.entries.map { it.label }, selected(SettingsColorScheme.entries, prefs.colorScheme)))
        add(choice(SettingsControlIds.APPEARANCE_PALETTE, "Theme", SettingsThemePalette.entries.map { it.label }, selected(SettingsThemePalette.entries, prefs.palette)))
        if (snapshot.dynamicColorAvailable) add(toggle(SettingsControlIds.APPEARANCE_MATERIAL_YOU, "Material You", prefs.useMaterialYou))
        add(toggle(SettingsControlIds.APPEARANCE_SYNC_COMPUTER, "Sync computer theme", prefs.syncComputerTheme, "Use custom colors and layout set on your connected computer."))
        add(SettingsControl.Stepper(SettingsControlIds.APPEARANCE_TEXT_SIZE, "Text size", prefs.textSizePt, 11..22))
        add(toggle(SettingsControlIds.APPEARANCE_RENDER_MATH, "Render math", prefs.renderMath))
        add(toggle(SettingsControlIds.APPEARANCE_TERMINAL_CUSTOM, "Custom font size", prefs.terminalCustomFont))
        if (prefs.terminalCustomFont) add(SettingsControl.Stepper(SettingsControlIds.APPEARANCE_TERMINAL_SIZE, "Font size", prefs.terminalFontPt.toInt(), 8..24))
        add(toggle(SettingsControlIds.APPEARANCE_CODE_CUSTOM, "Custom font size", prefs.codeCustomFont))
        if (prefs.codeCustomFont) add(SettingsControl.Stepper(SettingsControlIds.APPEARANCE_CODE_SIZE, "Font size", prefs.codeFontPt, 8..18))
        add(toggle(SettingsControlIds.APPEARANCE_WORD_BREAK, "Word break", prefs.codeWordBreak))
    }
    return page(SettingsRoute.APPEARANCE, listOf(section(
*controls.toTypedArray()
)))
}

internal fun language(snapshot: SettingsSuiteSnapshot) = page(
    SettingsRoute.LANGUAGE,
    listOf(section(
choice(SettingsControlIds.LANGUAGE_LOCALE, "Language", SettingsLocale.entries.map { it.nativeName }, selected(SettingsLocale.entries, snapshot.locale))
)),
)

internal fun navigation(snapshot: SettingsSuiteSnapshot) = page(
    SettingsRoute.NAVIGATION_TABS,
    listOf(section(
*snapshot.hubInputs.registeredTabs.mapIndexed { index, tab -> info("nav.$index", tab, "") }.toTypedArray(),
title = "Tab order"
)),
)

internal fun microphone() = page(
    SettingsRoute.MICROPHONE,
    listOf(
        section(
info("microphone.available", "Not available on this device", ""),
title = "Voice input",
footer = "GOAT's voice recording is not available on this device. You can still manage voice models on a connected environment."
),
    ),
)
