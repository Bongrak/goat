package si.goat.mobile.features.settingssuite

// Interface pages: notifications, appearance, language, navigation tabs, microphone.

/**
 * Notifications page (RN SettingsNotificationsRouteScreen.tsx:7-20,
 * GoatBotLocalNotificationsSettings.tsx:40-110, HostNotificationSettingsSection.tsx:98-229).
 */
internal fun notifications(snapshot: SettingsSuiteSnapshot, ui: SettingsPageUi = SettingsPageUi()): SettingsPage {
    val prefs = snapshot.notifications
    val botAlertsEnabled = SettingsNotificationsModel.botAlertsEnabled(prefs)
    val localControls = buildList {
        add(
            toggle(
                SettingsControlIds.NOTIFICATIONS_BOT_ALERTS,
                "Bot alerts on this device",
                botAlertsEnabled,
                "Show alerts from paired computers while GOAT is running.",
            ),
        )
        if (prefs.permission == SettingsNotificationPermission.NOT_ASKED) {
            add(
                SettingsControl.Action(
                    id = SettingsControlIds.NOTIFICATIONS_ALLOW,
                    label = SettingsNotificationsModel.ALLOW_LABEL,
                    subtitle = SettingsNotificationsModel.ALLOW_SUBTITLE,
                    effect = SettingsActionEffect.Mutate,
                ),
            )
        }
        if (prefs.permission == SettingsNotificationPermission.DISABLED) {
            add(
                SettingsControl.Action(
                    id = SettingsControlIds.NOTIFICATIONS_OPEN_SYSTEM,
                    label = SettingsNotificationsModel.OPEN_SYSTEM_LABEL,
                    subtitle = SettingsNotificationsModel.OPEN_SYSTEM_SUBTITLE,
                    effect = SettingsActionEffect.OpenSystemNotificationSettings,
                ),
            )
        }
        if (botAlertsEnabled) {
            add(
                SettingsControl.Action(
                    id = SettingsControlIds.NOTIFICATIONS_SEND_TEST,
                    label = SettingsNotificationsModel.SEND_TEST_LABEL,
                    subtitle = if (ui.testNotificationSent) SettingsNotificationsModel.TEST_SENT_SUBTITLE else null,
                    effect = SettingsActionEffect.Mutate,
                ),
            )
        }
    }

    val sections = buildList {
        add(section(*localControls.toTypedArray(), title = "GOAT Bot"))
        if (SettingsNotificationsModel.isHostConnected(snapshot)) {
            val quietSubtitle = if (prefs.quietHoursEnabled) {
                "${prefs.quietStart} – ${prefs.quietEnd}"
            } else {
                "Mute non-urgent alerts during your scheduled quiet window."
            }
            val deliveryControls = buildList {
                add(toggle(SettingsControlIds.NOTIFICATIONS_QUIET, "Quiet hours", prefs.quietHoursEnabled, quietSubtitle))
                if (prefs.quietHoursEnabled) {
                    add(
                        choice(
                            SettingsControlIds.NOTIFICATIONS_QUIET_PRESET,
                            SettingsNotificationsModel.QUIET_WINDOW_LABEL,
                            SettingsNotificationsModel.QUIET_WINDOW_PRESETS.map { it.label },
                            SettingsNotificationsModel.selectedQuietPresetIndex(prefs.quietStart, prefs.quietEnd),
                        ),
                    )
                    add(
                        toggle(
                            SettingsControlIds.NOTIFICATIONS_NEEDS_YOU,
                            "Needs you bypasses quiet hours",
                            prefs.needsYouBypassesQuietHours,
                            "Still alert for approvals, questions, and sign-in codes.",
                        ),
                    )
                }
                add(
                    toggle(
                        SettingsControlIds.NOTIFICATIONS_ONLY_AWAY,
                        "Only notify phone when away",
                        prefs.onlyWhenAway,
                        "Avoid buzzing your phone while you are actively using GOAT on desktop.",
                    ),
                )
            }
            add(section(*deliveryControls.toTypedArray(), title = "Delivery & quiet hours"))
            add(
                section(
                    choice(
                        SettingsControlIds.NOTIFICATIONS_FINISHED,
                        "Finished turns",
                        SettingsFinishedTurnAlerts.entries.map { it.label },
                        selected(SettingsFinishedTurnAlerts.entries, prefs.finishedTurns),
                    ),
                    title = "Finished turns",
                ),
            )
            add(
                section(
                    choice(
                        SettingsControlIds.NOTIFICATIONS_GRACE,
                        "Desktop grace before phone alert",
                        SettingsDesktopGrace.entries.map { it.label },
                        selected(SettingsDesktopGrace.entries, prefs.desktopGrace),
                    ),
                    title = "Desktop grace before phone alert",
                ),
            )
        }
    }
    return page(SettingsRoute.NOTIFICATIONS, sections)
}

/**
 * Appearance page split into RN sections (RN SettingsAppearanceRouteScreen.tsx:16-29,
 * appearance/sections/ThemeAppearanceSection.tsx:333-396, TextAppearanceSection.tsx:22-43,
 * TerminalAppearanceSection.tsx:37-60, CodeAppearanceSection.tsx:31-64).
 */
internal fun appearance(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val prefs = snapshot.appearance
    val themeOptions = SettingsAppearanceModel.availableThemeOptions(snapshot.dynamicColorAvailable)
    val themeLabels = themeOptions.map { it.label }
    val terminalControls = buildList {
        add(toggle(SettingsControlIds.APPEARANCE_TERMINAL_CUSTOM, "Custom font size", prefs.terminalCustomFont))
        if (prefs.terminalCustomFont) {
            val size = kotlin.math.round(prefs.terminalFontPt).toInt().coerceIn(
                SettingsAppearanceModel.TERMINAL_SIZE_RANGE.first,
                SettingsAppearanceModel.TERMINAL_SIZE_RANGE.last,
            )
            add(
                SettingsControl.Stepper(
                    SettingsControlIds.APPEARANCE_TERMINAL_SIZE,
                    "Font size",
                    size,
                    SettingsAppearanceModel.TERMINAL_SIZE_RANGE,
                ),
            )
        }
    }
    val codeControls = buildList {
        add(toggle(SettingsControlIds.APPEARANCE_CODE_CUSTOM, "Custom font size", prefs.codeCustomFont))
        if (prefs.codeCustomFont) {
            add(
                SettingsControl.Stepper(
                    SettingsControlIds.APPEARANCE_CODE_SIZE,
                    "Font size",
                    prefs.codeFontPt.coerceIn(
                        SettingsAppearanceModel.CODE_SIZE_RANGE.first,
                        SettingsAppearanceModel.CODE_SIZE_RANGE.last,
                    ),
                    SettingsAppearanceModel.CODE_SIZE_RANGE,
                ),
            )
        }
        add(toggle(SettingsControlIds.APPEARANCE_WORD_BREAK, "Word break", prefs.codeWordBreak))
    }
    val sections = buildList {
        add(
            section(
                choice(
                    SettingsControlIds.APPEARANCE_SCHEME,
                    "Color scheme",
                    SettingsColorScheme.entries.map { it.label },
                    selected(SettingsColorScheme.entries, prefs.colorScheme),
                ),
                choice(
                    SettingsControlIds.APPEARANCE_LIGHT_THEME,
                    "Themes (Light)",
                    themeLabels,
                    SettingsAppearanceModel.selectedThemeIndex(themeOptions, prefs.lightThemeId),
                ),
                choice(
                    SettingsControlIds.APPEARANCE_DARK_THEME,
                    "Themes (Dark)",
                    themeLabels,
                    SettingsAppearanceModel.selectedThemeIndex(themeOptions, prefs.darkThemeId),
                ),
                title = SettingsAppearanceModel.SECTION_THEME,
            ),
        )
        add(
            section(
                toggle(
                    SettingsControlIds.APPEARANCE_SYNC_COMPUTER,
                    "Sync computer theme",
                    prefs.syncComputerTheme,
                    "Use custom colors and layout set on your connected computer.",
                ),
                title = SettingsAppearanceModel.SECTION_COMPUTER_THEME,
            ),
        )
        if (prefs.hostThemeCustomized) {
            add(
                section(
                    SettingsControl.Action(
                        id = SettingsControlIds.APPEARANCE_AGENT_RESET,
                        label = SettingsAppearanceModel.AGENT_RESET_LABEL,
                        subtitle = SettingsAppearanceModel.AGENT_RESET_SUBTITLE,
                        effect = SettingsActionEffect.Mutate,
                    ),
                    title = SettingsAppearanceModel.SECTION_AGENT_THEME,
                ),
            )
        }
        add(
            section(
                SettingsControl.Stepper(
                    SettingsControlIds.APPEARANCE_TEXT_SIZE,
                    "Text size",
                    prefs.textSizePt.coerceIn(
                        SettingsAppearanceModel.TEXT_SIZE_RANGE.first,
                        SettingsAppearanceModel.TEXT_SIZE_RANGE.last,
                    ),
                    SettingsAppearanceModel.TEXT_SIZE_RANGE,
                ),
                toggle(SettingsControlIds.APPEARANCE_RENDER_MATH, "Render math", prefs.renderMath),
                title = SettingsAppearanceModel.SECTION_TEXT,
            ),
        )
        add(section(*terminalControls.toTypedArray(), title = SettingsAppearanceModel.SECTION_TERMINAL))
        add(section(*codeControls.toTypedArray(), title = SettingsAppearanceModel.SECTION_CODE_DIFFS))
    }
    return page(SettingsRoute.APPEARANCE, sections)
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
