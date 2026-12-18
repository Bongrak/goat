import SwiftUI

// MARK: - 8. Provider Accounts & Backup Models (`SettingsProviderAccountsRouteScreen` parity)

public struct SettingsSuiteProviderAccountsView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Provider Accounts") { snapshot in
            let signedInCount = snapshot.providerAccounts.filter { $0.authState == .signedIn }.count

            SettingsSuiteSection {
                SettingsSuiteMetricStrip(items: [
                    (label: "Ready", value: "\(signedInCount)/\(snapshot.providerAccounts.count)"),
                    (label: "Attention", value: "\(snapshot.providersNeedingAttentionCount)"),
                    (label: "Backups", value: "\(snapshot.backupModels.count)"),
                ])
            }

            SettingsSuiteSection(
                title: "Providers",
                footer: "All seven GOAT 2 agent providers run on your paired hosts. Healthy providers stay quiet; only sign-in or rate-limit exceptions surface."
            ) {
                ForEach(Array(snapshot.providerAccounts.enumerated()), id: \.element.id) { index, provider in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 54)
                    }
                    HStack(spacing: 12) {
                        Text(provider.id.badgeGlyph)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(palette.primaryForeground.color)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(palette.primary.color))
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(provider.id.displayName)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(palette.foreground.color)
                            Text("\(provider.defaultModelLabel) · \(provider.accountLabel)")
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        if let exception = provider.authState.exceptionLabel {
                            Button(provider.authState == .needsSignIn ? "Sign In" : exception) {
                                Task { await viewModel.signInProvider(provider.id) }
                            }
                            .font(SettingsSuiteMetrics.rowCaptionFont)
                            .foregroundStyle(
                                provider.authState == .needsSignIn ? palette.danger.color : palette.warning.color
                            )
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .buttonStyle(.plain)
                            .disabled(viewModel.isMutating)
                        }
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, 8)
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                }
            }

            SettingsSuiteSection(
                title: "Backup Models",
                footer: "Used automatically in order when your primary provider hits quota or fails."
            ) {
                ForEach(Array(snapshot.backupModels.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    HStack(spacing: 10) {
                        Text("\(index + 1)")
                            .font(SettingsSuiteMetrics.rowCaptionFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .frame(width: 18, alignment: .leading)
                            .goatTabularDigits()

                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.modelName)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(palette.foreground.color)
                            Text(entry.provider.displayName)
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                        }

                        Spacer(minLength: 4)

                        Button {
                            Task { await viewModel.moveBackupModel(id: entry.id, direction: -1) }
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(index == 0 ? palette.border.color : palette.icon.color)
                                .goatMinTouchTarget()
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isMutating || index == 0)
                        .accessibilityLabel("Move \(entry.modelName) up")

                        Button {
                            Task { await viewModel.moveBackupModel(id: entry.id, direction: 1) }
                        } label: {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(
                                    index == snapshot.backupModels.count - 1 ? palette.border.color : palette.icon.color
                                )
                                .goatMinTouchTarget()
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isMutating || index == snapshot.backupModels.count - 1)
                        .accessibilityLabel("Move \(entry.modelName) down")
                    }
                    .padding(.leading, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.trailing, 8)
                    .padding(.vertical, 6)
                }
            }
        }
    }
}

// MARK: - 9. GOAT Bot & Proactive Settings (`SettingsGoatBotRouteScreen` parity)

public struct SettingsSuiteGoatBotView: View {
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "GOAT Bot") { snapshot in
            let currentHome = snapshot.environments.first(where: { $0.id == snapshot.goatBotHomeHostID })

            SettingsSuiteSection(
                title: "Home & Proactive Behavior",
                footer: "GOAT Bot coordinates channels, routines, and check-ins from its designated home computer."
            ) {
                SettingsSuiteMenuRow(
                    symbolName: "desktopcomputer",
                    title: "Home computer",
                    selectedLabel: currentHome?.name ?? "Select host",
                    options: snapshot.environments,
                    optionLabel: \.name,
                    isSelected: { $0.id == snapshot.goatBotHomeHostID },
                    isDisabled: viewModel.isMutating
                ) { host in
                    Task {
                        await viewModel.updateGoatBot(
                            homeHostID: host.id,
                            proactiveCadence: snapshot.goatBotProactiveCadence,
                            alertLevel: snapshot.goatBotAlertLevel
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "clock.badge.checkmark",
                    title: "Proactive check-ins",
                    selectedLabel: snapshot.goatBotProactiveCadence.rawValue,
                    options: SettingsBotProactiveCadence.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.goatBotProactiveCadence },
                    isDisabled: viewModel.isMutating
                ) { cadence in
                    Task {
                        await viewModel.updateGoatBot(
                            homeHostID: snapshot.goatBotHomeHostID,
                            proactiveCadence: cadence,
                            alertLevel: snapshot.goatBotAlertLevel
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "bell",
                    title: "Bot alerts",
                    selectedLabel: snapshot.goatBotAlertLevel.rawValue,
                    options: SettingsBotAlertLevel.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.goatBotAlertLevel },
                    isDisabled: viewModel.isMutating
                ) { level in
                    Task {
                        await viewModel.updateGoatBot(
                            homeHostID: snapshot.goatBotHomeHostID,
                            proactiveCadence: snapshot.goatBotProactiveCadence,
                            alertLevel: level
                        )
                    }
                }
            }

            SettingsSuiteSection(title: "Session Maintenance") {
                SettingsSuiteActionRow(
                    symbolName: "arrow.counterclockwise",
                    title: "Reset GOAT Bot Memory",
                    subtitle: "Clears working bot state without removing thread transcripts.",
                    isDestructive: true,
                    isDisabled: viewModel.isMutating
                ) {
                    viewModel.requestConfirmation(.resetBotMemory)
                }
            }
        }
    }
}

// MARK: - 10. Messaging Channels (`SettingsChannelsRouteScreen` parity — Slack, Discord, Telegram)

public struct SettingsSuiteChannelsView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Channels") { snapshot in
            SettingsSuiteSection {
                SettingsSuiteMetricStrip(items: [
                    (label: "Linked", value: "\(snapshot.connectedChannelsCount)/\(snapshot.channels.count)"),
                    (label: "Home host", value: snapshot.environments.first(where: { $0.id == snapshot.goatBotHomeHostID })?.name ?? "None"),
                ])
            }

            SettingsSuiteSection(
                title: "Messaging Platforms",
                footer: "Channels run on GOAT Bot's home computer and route mentions, DMs, and approval cards."
            ) {
                ForEach(Array(snapshot.channels.enumerated()), id: \.element.id) { index, channel in
                    if index > 0 {
                        SettingsSuiteDivider()
                    }
                    HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
                        Image(systemName: channel.id.sfSymbol)
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(channel.isConnected ? palette.icon.color : palette.iconMuted.color)
                            .frame(width: SettingsSuiteMetrics.iconGutterWidth)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(channel.id.displayName)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(palette.foreground.color)
                            Text("\(channel.workspaceLabel) · \(channel.transportSummary)")
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .lineLimit(2)
                        }

                        Spacer(minLength: 8)

                        if channel.isConnected {
                            Button("Disconnect") {
                                viewModel.requestConfirmation(
                                    .disconnectChannel(platform: channel.id, workspaceLabel: channel.workspaceLabel)
                                )
                            }
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.danger.color)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .buttonStyle(.plain)
                            .disabled(viewModel.isMutating)
                        } else {
                            Button("Connect") {
                                Task { await viewModel.connectChannel(channel.id) }
                            }
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foreground.color)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .buttonStyle(.plain)
                            .disabled(viewModel.isMutating)
                        }
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, 8)
                }
            }
        }
    }
}

// MARK: - 11. MCP Connectors & Tool Approvals (`SettingsConnectorsRouteScreen` parity)

public struct SettingsSuiteConnectorsView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Connectors & Approvals") { snapshot in
            if !snapshot.pendingToolApprovals.isEmpty {
                SettingsSuiteSection(
                    title: "Pending Tool Approvals",
                    footer: "Draft-to-Send email approvals remain enforced even in Full Access mode."
                ) {
                    ForEach(Array(snapshot.pendingToolApprovals.enumerated()), id: \.element.id) { index, approval in
                        if index > 0 {
                            SettingsSuiteDivider(leadingInset: 16)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(approval.actionTitle)
                                    .font(SettingsSuiteMetrics.rowLabelMediumFont)
                                    .foregroundStyle(palette.foreground.color)
                                Spacer()
                                Text(approval.connectorName)
                                    .font(SettingsSuiteMetrics.rowCaptionFont)
                                    .foregroundStyle(palette.warning.color)
                            }
                            Text(approval.summary)
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .fixedSize(horizontal: false, vertical: true)
                            if approval.isDraftToSend {
                                VStack(alignment: .leading, spacing: 4) {
                                    if let from = approval.draftFrom, !from.isEmpty {
                                        Text("From: \(from)")
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foreground.color)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if !approval.draftRecipients.isEmpty {
                                        Text("To: \(approval.draftRecipients.joined(separator: ", "))")
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foreground.color)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if !approval.draftCc.isEmpty {
                                        Text("Cc: \(approval.draftCc.joined(separator: ", "))")
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foreground.color)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if !approval.draftBcc.isEmpty {
                                        Text("Bcc: \(approval.draftBcc.joined(separator: ", "))")
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foreground.color)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if let subject = approval.draftSubject, !subject.isEmpty {
                                        Text("Subject: \(subject)")
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foreground.color)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if !approval.draftAttachments.isEmpty {
                                        Text("Attachments: \(approval.draftAttachments.joined(separator: ", "))")
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foregroundMuted.color)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if let preview = approval.draftBodyPreview, !preview.isEmpty {
                                        Text(preview)
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foregroundMuted.color)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            if !approval.canApprove {
                                Text("Approval blocked: draft preview or approval hash is incomplete. Refresh or deny.")
                                    .font(SettingsSuiteMetrics.rowCaptionFont)
                                    .foregroundStyle(palette.danger.color)
                            }

                            Text("\(approval.requestedByLabel) · \(approval.hasValidApprovalHash ? approval.approvalHash : "missing hash")")
                                .font(SettingsSuiteMetrics.rowCaptionFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .lineLimit(1)

                            HStack(spacing: 10) {
                                GoatPrimaryButton("Approve", isDisabled: viewModel.isMutating || !approval.canApprove) {
                                    Task {
                                        await viewModel.resolveToolApproval(
                                            approvalID: approval.id,
                                            approvalHash: approval.approvalHash,
                                            approved: true
                                        )
                                    }
                                }
                                GoatSecondaryButton("Deny", isDestructive: true, isDisabled: viewModel.isMutating) {
                                    Task {
                                        await viewModel.resolveToolApproval(
                                            approvalID: approval.id,
                                            approvalHash: approval.approvalHash,
                                            approved: false
                                        )
                                    }
                                }
                            }
                        }
                        .padding(SettingsSuiteMetrics.rowHorizontalPadding)
                    }
                }
            }

            SettingsSuiteSection(
                title: "MCP Connectors",
                footer: "Each connector uses one consistent access menu. Standing grants apply only to the paired host."
            ) {
                ForEach(Array(snapshot.connectors.enumerated()), id: \.element.id) { index, connector in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    SettingsSuiteMenuRow(
                        title: connector.name,
                        subtitle: connector.enforcesDraftToSend
                            ? "\(connector.categoryLabel) · Draft-to-Send guarded"
                            : connector.categoryLabel,
                        selectedLabel: connector.accessLevel.rawValue,
                        options: SettingsConnectorAccessLevel.allCases,
                        optionLabel: \.rawValue,
                        isSelected: { $0 == connector.accessLevel },
                        isDisabled: viewModel.isMutating
                    ) { next in
                        Task { await viewModel.setConnectorAccess(connectorID: connector.id, level: next) }
                    }
                }
            }
        }
    }
}

// MARK: - 12. Scheduled Tasks (`SettingsScheduledTasksRouteScreen` parity)

public struct SettingsSuiteScheduledTasksView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Scheduled Tasks") { snapshot in
            let pausedCount = snapshot.scheduledTasks.filter { $0.isEnabled && $0.isPaused }.count

            SettingsSuiteSection {
                SettingsSuiteMetricStrip(items: [
                    (label: "Active", value: "\(snapshot.activeScheduledTasksCount)"),
                    (label: "Paused", value: "\(pausedCount)"),
                    (label: "Total", value: "\(snapshot.scheduledTasks.count)"),
                ])
            }

            SettingsSuiteSection(
                title: "Routines & Webhooks",
                footer: "Scheduled tasks execute on their target host even while this phone is asleep."
            ) {
                ForEach(Array(snapshot.scheduledTasks.enumerated()), id: \.element.id) { index, task in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        SettingsSuiteToggleRow(
                            title: task.title,
                            subtitle: "\(task.scheduleLabel) · \(task.hostLabel)",
                            isOn: task.isEnabled,
                            isDisabled: viewModel.isMutating
                        ) { enabled in
                            Task { await viewModel.setScheduledTaskEnabled(taskID: task.id, enabled: enabled) }
                        }

                        HStack(spacing: 14) {
                            Text(task.isPaused ? "Paused · \(task.lastRunSummary)" : task.lastRunSummary)
                                .font(SettingsSuiteMetrics.rowCaptionFont)
                                .foregroundStyle(task.isPaused ? palette.warning.color : palette.foregroundMuted.color)
                                .lineLimit(1)

                            Spacer(minLength: 6)

                            Button("Run Now") {
                                Task { await viewModel.runScheduledTaskNow(taskID: task.id) }
                            }
                            .font(SettingsSuiteMetrics.rowCaptionFont)
                            .foregroundStyle(palette.foreground.color)
                            .frame(minHeight: 36)
                            .buttonStyle(.plain)
                            .disabled(viewModel.isMutating)

                            if task.isEnabled {
                                Button(task.isPaused ? "Resume" : "Pause") {
                                    Task {
                                        await viewModel.setScheduledTaskPaused(
                                            taskID: task.id,
                                            paused: !task.isPaused
                                        )
                                    }
                                }
                                .font(SettingsSuiteMetrics.rowCaptionFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .frame(minHeight: 36)
                                .buttonStyle(.plain)
                                .disabled(viewModel.isMutating)
                            }
                        }
                        .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                        .padding(.bottom, 10)
                    }
                }
            }
        }
    }
}

// MARK: - 13. Memory V2 Configuration (`PHIL-05`: Clean Native Menu Rows, Zero Switch/Segmented Soup)

public struct SettingsSuiteMemoryV2View: View {
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Memory") { snapshot in
            SettingsSuiteSection {
                SettingsSuiteMetricStrip(items: [
                    (label: "Stored facts", value: "\(snapshot.memoryEntryCount)"),
                    (label: "Index size", value: StorageCacheBreakdown.formatBytes(snapshot.memoryStorageBytes)),
                ])
            }

            SettingsSuiteSection(
                title: "Memory V2 Policy",
                footer: "All Memory V2 policies use native menus so every option stays scannable in one consistent grammar."
            ) {
                SettingsSuiteMenuRow(
                    symbolName: "tray.full",
                    title: "Capture scope",
                    selectedLabel: snapshot.memoryCaptureScope.rawValue,
                    options: SettingsMemoryCaptureScope.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.memoryCaptureScope },
                    isDisabled: viewModel.isMutating
                ) { scope in
                    Task {
                        await viewModel.updateMemoryV2(
                            retention: snapshot.memoryRetention,
                            captureScope: scope,
                            model: snapshot.memoryModel,
                            conflictStrategy: snapshot.memoryConflictStrategy
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "calendar.badge.clock",
                    title: "Retention window",
                    selectedLabel: snapshot.memoryRetention.rawValue,
                    options: SettingsMemoryRetentionPolicy.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.memoryRetention },
                    isDisabled: viewModel.isMutating
                ) { retention in
                    Task {
                        await viewModel.updateMemoryV2(
                            retention: retention,
                            captureScope: snapshot.memoryCaptureScope,
                            model: snapshot.memoryModel,
                            conflictStrategy: snapshot.memoryConflictStrategy
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "cpu",
                    title: "Generation model",
                    selectedLabel: snapshot.memoryModel.rawValue,
                    options: SettingsMemoryModelOption.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.memoryModel },
                    isDisabled: viewModel.isMutating
                ) { model in
                    Task {
                        await viewModel.updateMemoryV2(
                            retention: snapshot.memoryRetention,
                            captureScope: snapshot.memoryCaptureScope,
                            model: model,
                            conflictStrategy: snapshot.memoryConflictStrategy
                        )
                    }
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "arrow.triangle.merge",
                    title: "Conflict resolution",
                    selectedLabel: snapshot.memoryConflictStrategy.rawValue,
                    options: SettingsMemoryConflictStrategy.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.memoryConflictStrategy },
                    isDisabled: viewModel.isMutating
                ) { strategy in
                    Task {
                        await viewModel.updateMemoryV2(
                            retention: snapshot.memoryRetention,
                            captureScope: snapshot.memoryCaptureScope,
                            model: snapshot.memoryModel,
                            conflictStrategy: strategy
                        )
                    }
                }
            }

            SettingsSuiteSection(title: "Maintenance") {
                SettingsSuiteActionRow(
                    symbolName: "trash",
                    title: "Clear Memory V2 Store",
                    subtitle: "Removes indexed facts from the active host.",
                    isDestructive: true,
                    isDisabled: viewModel.isMutating || snapshot.memoryEntryCount == 0
                ) {
                    viewModel.requestConfirmation(.resetMemoryV2)
                }
            }
        }
    }
}

// MARK: - 14. Environments, Hub Nodes & Mesh Devices (`SettingsEnvironmentsRouteScreen` parity)

public struct SettingsSuiteEnvironmentsView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Environments & Devices") { snapshot in
            SettingsSuiteSection {
                SettingsSuiteMetricStrip(items: [
                    (label: "Hosts online", value: "\(snapshot.onlineEnvironmentsCount)/\(snapshot.environments.count)"),
                    (label: "Active devices", value: "\(snapshot.activeMeshDevicesCount)"),
                ])
            }

            SettingsSuiteSection(
                title: "Paired Hosts & Hub Nodes",
                footer: "Choose the default execution machine for new threads started from this phone."
            ) {
                let defaultHost = snapshot.environments.first(where: { $0.id == snapshot.defaultExecutionHostID })
                SettingsSuiteMenuRow(
                    symbolName: "desktopcomputer",
                    title: "Default execution host",
                    selectedLabel: defaultHost?.name ?? "None",
                    options: snapshot.environments,
                    optionLabel: \.name,
                    isSelected: { $0.id == snapshot.defaultExecutionHostID },
                    isDisabled: viewModel.isMutating
                ) { host in
                    Task { await viewModel.setDefaultExecutionHost(hostID: host.id) }
                }

                ForEach(snapshot.environments) { host in
                    SettingsSuiteDivider()
                    HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
                        Image(systemName: host.isHubNode ? "server.rack" : "desktopcomputer")
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(host.isOnline ? palette.icon.color : palette.iconMuted.color)
                            .frame(width: SettingsSuiteMetrics.iconGutterWidth)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(host.name)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(palette.foreground.color)
                            Text("\(host.roleLabel) · \(host.routeLabel)")
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                        }

                        Spacer(minLength: 8)

                        if !host.isOnline {
                            Text("Offline")
                                .font(SettingsSuiteMetrics.rowCaptionFont)
                                .foregroundStyle(palette.warning.color)
                        } else if let latency = host.latencyMillis {
                            Text("\(latency) ms")
                                .font(SettingsSuiteMetrics.rowCaptionFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                                .goatTabularDigits()
                        }
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
                }
            }

            SettingsSuiteSection(
                title: "Mesh Devices",
                footer: "Revoking a paired device blocks Pen relay immediately. You can restore trust without re-scanning."
            ) {
                ForEach(Array(snapshot.meshDevices.enumerated()), id: \.element.id) { index, device in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(device.isRevoked ? palette.foregroundMuted.color : palette.foreground.color)
                            Text("\(device.platformLabel) · \(device.lastSeenLabel)")
                                .font(SettingsSuiteMetrics.rowValueFont)
                                .foregroundStyle(device.isRevoked ? palette.warning.color : palette.foregroundMuted.color)
                        }

                        Spacer(minLength: 8)

                        if device.isCurrentDevice {
                            Text("This device")
                                .font(SettingsSuiteMetrics.rowCaptionFont)
                                .foregroundStyle(palette.foregroundMuted.color)
                        } else if device.isRevoked {
                            Button("Restore") {
                                Task { await viewModel.restoreMeshDevice(deviceID: device.id) }
                            }
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foreground.color)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .buttonStyle(.plain)
                            .disabled(viewModel.isMutating)
                        } else {
                            Button("Revoke") {
                                viewModel.requestConfirmation(
                                    .revokeMeshDevice(deviceID: device.id, deviceName: device.name)
                                )
                            }
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.danger.color)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .buttonStyle(.plain)
                            .disabled(viewModel.isMutating)
                        }
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, 8)
                }
            }
        }
    }
}

// MARK: - 15. Server Controls & Remote Live Access (`SettingsServerControlsRouteScreen` parity)

public struct SettingsSuiteServerControlsView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Server Controls") { snapshot in
            SettingsSuiteSection(title: "New Threads & Permissions") {
                SettingsSuiteMenuRow(
                    symbolName: "arrow.triangle.branch",
                    title: "Default workspace",
                    selectedLabel: snapshot.defaultWorkspaceEnvMode.rawValue,
                    options: SettingsWorkspaceEnvMode.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.defaultWorkspaceEnvMode },
                    isDisabled: viewModel.isMutating
                ) { next in
                    applyServerControls(snapshot: snapshot, workspaceMode: next)
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "lock.open",
                    title: "Default runtime mode",
                    selectedLabel: snapshot.defaultRuntimeMode.rawValue,
                    options: SettingsDefaultRuntimeMode.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.defaultRuntimeMode },
                    isDisabled: viewModel.isMutating
                ) { next in
                    applyServerControls(snapshot: snapshot, runtimeMode: next)
                }

                SettingsSuiteDivider()

                SettingsSuiteMenuRow(
                    symbolName: "waveform.path",
                    title: "Response streaming",
                    selectedLabel: snapshot.responseStreamingMode.rawValue,
                    options: SettingsResponseStreamingMode.allCases,
                    optionLabel: \.rawValue,
                    isSelected: { $0 == snapshot.responseStreamingMode },
                    isDisabled: viewModel.isMutating
                ) { next in
                    applyServerControls(snapshot: snapshot, streamingMode: next)
                }
            }

            SettingsSuiteSection(title: "Source Control") {
                SettingsSuiteToggleRow(
                    symbolName: "arrow.down.circle",
                    title: "Automatically pull on new thread",
                    subtitle: "Fetch and fast-forward base branches before opening a worktree.",
                    isOn: snapshot.autoPullOnNewThread,
                    isDisabled: viewModel.isMutating
                ) { next in
                    applyServerControls(snapshot: snapshot, autoPull: next)
                }

                SettingsSuiteDivider()

                SettingsSuiteToggleRow(
                    symbolName: "person.2",
                    title: "Include agent co-authors",
                    subtitle: "Append Co-authored-by trailers to commits created by agents.",
                    isOn: snapshot.includeAgentCoAuthors,
                    isDisabled: viewModel.isMutating
                ) { next in
                    applyServerControls(snapshot: snapshot, includeCoAuthors: next)
                }
            }

            remoteLiveAccessSection(state: snapshot.remoteLiveAccess)
        }
    }

    @ViewBuilder
    private func remoteLiveAccessSection(state: SettingsRemoteLiveAccessState) -> some View {
        switch state {
        case .unsupported:
            EmptyView()
        case .outdated(let hostName):
            SettingsSuiteSection(title: "Live Access on \(hostName)") {
                HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(palette.iconMuted.color)
                        .frame(width: SettingsSuiteMetrics.iconGutterWidth)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update GOAT on \(hostName)")
                            .font(SettingsSuiteMetrics.rowLabelFont)
                            .foregroundStyle(palette.foreground.color)
                        Text("This version does not limit live access from other devices. Update it to choose what they may watch and control.")
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                    }
                }
                .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
            }
        case .unavailable(let hostName):
            SettingsSuiteSection(
                title: "Live Access on \(hostName)",
                footer: "What other machines and paired phones may watch or control. Change it in GOAT on \(hostName)."
            ) {
                HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(palette.warning.color)
                        .frame(width: SettingsSuiteMetrics.iconGutterWidth)
                    Text("Could not read live access")
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(palette.foreground.color)
                }
                .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
            }
        case .supported(let hostName, let modes):
            SettingsSuiteSection(
                title: "Live Access on \(hostName)",
                footer: "What other machines and paired phones may watch or control. Change it in GOAT on \(hostName)."
            ) {
                readOnlyLiveAccessRow(symbol: "iphone", label: "Devices", mode: modes.devices)
                SettingsSuiteDivider()
                readOnlyLiveAccessRow(symbol: "desktopcomputer", label: "Desktop", mode: modes.desktop)
                SettingsSuiteDivider()
                readOnlyLiveAccessRow(symbol: "globe", label: "Browser", mode: modes.browser)
            }
        }
    }

    private func readOnlyLiveAccessRow(
        symbol: String,
        label: String,
        mode: SettingsLiveAccessMode
    ) -> some View {
        HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(palette.icon.color)
                .frame(width: SettingsSuiteMetrics.iconGutterWidth)
            Text(label)
                .font(SettingsSuiteMetrics.rowLabelFont)
                .foregroundStyle(palette.foreground.color)
            Spacer(minLength: 8)
            Text(mode.displayLabel)
                .font(SettingsSuiteMetrics.rowValueFont)
                .foregroundStyle(palette.foregroundMuted.color)
        }
        .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
        .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(mode.displayLabel)")
    }

    private func applyServerControls(
        snapshot: SettingsSuiteSnapshot,
        workspaceMode: SettingsWorkspaceEnvMode? = nil,
        runtimeMode: SettingsDefaultRuntimeMode? = nil,
        autoPull: Bool? = nil,
        includeCoAuthors: Bool? = nil,
        streamingMode: SettingsResponseStreamingMode? = nil
    ) {
        Task {
            await viewModel.updateServerControls(
                workspaceMode: workspaceMode ?? snapshot.defaultWorkspaceEnvMode,
                runtimeMode: runtimeMode ?? snapshot.defaultRuntimeMode,
                autoPull: autoPull ?? snapshot.autoPullOnNewThread,
                includeCoAuthors: includeCoAuthors ?? snapshot.includeAgentCoAuthors,
                streamingMode: streamingMode ?? snapshot.responseStreamingMode
            )
        }
    }
}

// MARK: - 16. Client Storage (`SettingsClientStorageRouteScreen` parity)

public struct SettingsSuiteClientStorageView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "Client Storage") { snapshot in
            SettingsSuiteSection {
                SettingsSuiteMetricStrip(items: [
                    (label: "Volatile caches", value: StorageCacheBreakdown.formatBytes(snapshot.totalVolatileCacheBytes)),
                    (label: "Credentials kept", value: "\(snapshot.preservedCredentialsCount)"),
                ])
            }

            SettingsSuiteSection(
                title: "Environment Caches",
                footer: snapshot.lastCacheClearedLabel ?? "Clearing caches removes offline threads, render buffers, and thumbnails while preserving saved connections and credentials."
            ) {
                ForEach(Array(snapshot.environmentCaches.enumerated()), id: \.element.id) { index, cache in
                    if index > 0 {
                        SettingsSuiteDivider(leadingInset: 16)
                    }
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(cache.environmentLabel)
                                .font(SettingsSuiteMetrics.rowLabelFont)
                                .foregroundStyle(palette.foreground.color)
                            Text(
                                "Threads \(StorageCacheBreakdown.formatBytes(cache.offlineThreadsBytes)) · Render \(StorageCacheBreakdown.formatBytes(cache.renderCacheBytes)) · Media \(StorageCacheBreakdown.formatBytes(cache.mediaThumbnailBytes))"
                            )
                            .font(SettingsSuiteMetrics.rowCaptionFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .goatTabularDigits()
                        }

                        Spacer(minLength: 8)

                        Button("Clear") {
                            viewModel.requestConfirmation(
                                .clearEnvironmentCache(environmentID: cache.id, label: cache.environmentLabel)
                            )
                        }
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(cache.totalBytes > 0 ? palette.danger.color : palette.iconMuted.color)
                        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                        .buttonStyle(.plain)
                        .disabled(viewModel.isMutating || cache.totalBytes == 0)
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                    .padding(.vertical, 8)
                }
            }

            SettingsSuiteSection {
                SettingsSuiteActionRow(
                    symbolName: "trash",
                    title: "Clear All Client Caches",
                    trailingLabel: StorageCacheBreakdown.formatBytes(snapshot.totalVolatileCacheBytes),
                    isDestructive: true,
                    isDisabled: viewModel.isMutating || snapshot.totalVolatileCacheBytes == 0
                ) {
                    viewModel.requestConfirmation(.clearAllClientCaches)
                }
            }
        }
    }
}

// MARK: - 17. About, Legal & Open-Source Licenses (`SettingsAboutRouteScreen` + `SettingsLegalRouteScreen` parity)

public struct SettingsSuiteAboutLegalView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel

    public init(viewModel: SettingsSuiteViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        SettingsSuiteSubScreenContainer(viewModel: viewModel, title: "About & Legal") { snapshot in
            SettingsSuiteSection(title: "Application") {
                HStack {
                    Text("Version")
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(palette.foreground.color)
                    Spacer()
                    Text(snapshot.appVersionLabel)
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .goatTabularDigits()
                }
                .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)

                SettingsSuiteDivider(leadingInset: 16)

                HStack {
                    Text("Transport")
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(palette.foreground.color)
                    Spacer()
                    Text(snapshot.transportSummary)
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                }
                .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)

                SettingsSuiteDivider(leadingInset: 16)

                SettingsSuiteActionRow(
                    symbolName: "arrow.triangle.2.circlepath",
                    title: "Check for Updates",
                    trailingLabel: snapshot.updateStatusLabel,
                    isDisabled: viewModel.isMutating
                ) {
                    Task { await viewModel.checkForAppUpdate() }
                }
            }

            SettingsSuiteSection(title: "Legal & Licenses") {
                SettingsSuiteNavigationRow(
                    symbolName: "hand.raised",
                    title: SettingsLegalDocumentKind.privacyPolicy.title
                ) {
                    viewModel.activeLegalDocument = .privacyPolicy
                }

                SettingsSuiteDivider()

                SettingsSuiteNavigationRow(
                    symbolName: "doc.text",
                    title: SettingsLegalDocumentKind.termsOfService.title
                ) {
                    viewModel.activeLegalDocument = .termsOfService
                }

                SettingsSuiteDivider()

                SettingsSuiteNavigationRow(
                    symbolName: "doc.plaintext",
                    title: "Open-Source Licenses",
                    trailingValue: "\(snapshot.openSourceLicenses.count)"
                ) {
                    viewModel.showsOpenSourceLicenses = true
                }
            }
        }
        .sheet(item: $viewModel.activeLegalDocument) { doc in
            NavigationStack {
                ScrollView {
                    SettingsSuiteSection(title: doc.urlDisplay) {
                        Text(doc.summaryText)
                            .font(SettingsSuiteMetrics.rowLabelFont)
                            .foregroundStyle(palette.foreground.color)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(SettingsSuiteMetrics.rowHorizontalPadding)
                    }
                    .padding(SettingsSuiteMetrics.horizontalInset)
                }
                .background(palette.screen.color.ignoresSafeArea())
                .navigationTitle(doc.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { viewModel.activeLegalDocument = nil }
                    }
                }
            }
            .environment(\.goatPalette, palette)
        }
        .sheet(isPresented: $viewModel.showsOpenSourceLicenses) {
            NavigationStack {
                ScrollView {
                    if let snapshot = viewModel.snapshot {
                        SettingsSuiteSection(title: "Third-Party Notices") {
                            ForEach(Array(snapshot.openSourceLicenses.enumerated()), id: \.element.id) { index, item in
                                if index > 0 {
                                    SettingsSuiteDivider(leadingInset: 16)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(item.packageName)
                                            .font(SettingsSuiteMetrics.rowLabelFont)
                                            .foregroundStyle(palette.foreground.color)
                                        Spacer()
                                        Text(item.licenseType)
                                            .font(SettingsSuiteMetrics.rowCaptionFont)
                                            .foregroundStyle(palette.foregroundMuted.color)
                                    }
                                    Text(item.copyrightNotice)
                                        .font(SettingsSuiteMetrics.rowCaptionFont)
                                        .foregroundStyle(palette.foregroundMuted.color)
                                }
                                .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
                                .padding(.vertical, 10)
                            }
                        }
                        .padding(SettingsSuiteMetrics.horizontalInset)
                    }
                }
                .background(palette.screen.color.ignoresSafeArea())
                .navigationTitle("Open-Source Licenses")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { viewModel.showsOpenSourceLicenses = false }
                    }
                }
            }
            .environment(\.goatPalette, palette)
        }
    }
}
