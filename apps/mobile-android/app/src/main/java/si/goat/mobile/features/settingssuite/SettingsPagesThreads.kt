package si.goat.mobile.features.settingssuite

// Project grouping, thread behavior and follow-up pages.

internal fun grouping(snapshot: SettingsSuiteSnapshot) = page(
    SettingsRoute.PROJECT_GROUPING,
    listOf(section(
choice(SettingsControlIds.GROUPING_MODE, "Project grouping", SettingsProjectGrouping.entries.map { it.label }, selected(SettingsProjectGrouping.entries, snapshot.grouping))
)),
)

internal fun threads(snapshot: SettingsSuiteSnapshot): SettingsPage {
    val prefs = snapshot.threadBehavior
    return page(
        SettingsRoute.THREAD_BEHAVIOR,
        listOf(
            section(
toggle(SettingsControlIds.THREAD_USE_LAST_PROJECT, "Use last project", prefs.useLastProject),
title = "New threads"
),
            section(
toggle(SettingsControlIds.THREAD_SHOW_GOAT_BOT, "Show GOAT Bot threads", prefs.showGoatBotThreads, "List bot conversations and the work bots keep under their tasks. Search finds them either way. Applies to this device."),
title = "Thread list"
),
            section(
toggle(SettingsControlIds.THREAD_RESUME_LIMITS, "Resume after usage limits", prefs.resumeAfterUsageLimits, "Automatically resume threads when their usage limits reset. You can cancel auto-resume in each thread."),
toggle(SettingsControlIds.THREAD_SNOOZE, "Snooze until limits reset", prefs.snoozeUntilLimitsReset, "Snooze threads until their usage limits reset. Enable auto-resume to continue the agent after the reset."),
title = "Usage limits"
),
            section(
toggle(SettingsControlIds.THREAD_AUTO_SETTLE_MERGED, "Auto-settle merged threads", prefs.autoSettleMerged),
toggle(SettingsControlIds.THREAD_AUTO_SETTLE_INACTIVE, "Auto-settle inactive threads", prefs.autoSettleInactive),
SettingsControl.Stepper(SettingsControlIds.THREAD_INACTIVE_DAYS, "Inactive days", prefs.inactiveDays, 1..90),
title = "Auto-settle"
),
            section(
toggle(SettingsControlIds.THREAD_WORKING_SECTION, "Working section", prefs.workingSection),
title = "Beta"
),
            section(
choice(SettingsControlIds.THREAD_TOOL_CALLS, "Tool calls in chat", SettingsToolCallVisibility.entries.map { it.label }, selected(SettingsToolCallVisibility.entries, prefs.toolCalls)),
title = "Beta: Tool calls in chat",
footer = "Hide the commands, edits, and searches agents run, so a thread reads like a conversation. Hide successful keeps calls that fail. Zen also hides the agent's in-between messages and shows only final answers. Approvals, questions, and errors always show."
),
        ),
    )
}

internal fun followUps(snapshot: SettingsSuiteSnapshot) = page(
    SettingsRoute.FOLLOW_UPS,
    listOf(
        section(
choice(SettingsControlIds.FOLLOW_UP_BEHAVIOR, "Follow-ups", SettingsFollowUpBehavior.entries.map { it.label }, selected(SettingsFollowUpBehavior.entries, snapshot.followUp)),
title = "While the agent is running",
footer = "Long-press the send button to use the other option for a single message. With a hardware keyboard, hold Control while sending."
),
    ),
)
