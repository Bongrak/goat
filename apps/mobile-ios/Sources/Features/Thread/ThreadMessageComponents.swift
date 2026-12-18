import SwiftUI

/// Dedicated lightweight leaf view isolating streaming token text updates from ancestor feed layout.
/// Consumes incrementally parsed blocks from `ThreadStreamingTailStore` so completed prefix blocks
/// are never reparsed on `@MainActor` (`RENDER-STABILITY-01`, Audit-N2 P0-2).
public struct StreamingMessageTailView: View {
    @Environment(\.goatPalette) private var palette
    public let messageID: String
    public let fallbackText: String
    public let streamingTail: ThreadStreamingTailStore
    public let isStreaming: Bool

    public init(
        messageID: String,
        fallbackText: String,
        streamingTail: ThreadStreamingTailStore,
        isStreaming: Bool
    ) {
        self.messageID = messageID
        self.fallbackText = fallbackText
        self.streamingTail = streamingTail
        self.isStreaming = isStreaming
    }

    public var body: some View {
        let usesLiveTail = streamingTail.messageID == messageID && !streamingTail.text.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            if usesLiveTail {
                ThreadMarkdownRendererView(blocks: streamingTail.renderedBlocks)
            } else if !fallbackText.isEmpty {
                ThreadMarkdownRendererView(markdown: fallbackText)
            }
            if isStreaming {
                // Monochrome streaming indicator (PHIL-03 / §1.2: zero raw green dot) with pinned height
                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.foregroundMuted.color)
                        .frame(width: 6, height: 6)
                    Text("Streaming response")
                        .font(GoatTokens.Typography.badge)
                        .foregroundStyle(palette.foregroundMuted.color)
                }
                .frame(minHeight: 20, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Streaming response")
            }
        }
    }
}

/// Single-layer collapsible tool-call card displaying monochrome status, tabular duration,
/// arguments, and output (`PHIL-01`, `PHIL-02`, `PHIL-03`: danger reserved strictly for `.failed`).
public struct ThreadToolCallCardView: View {
    @Environment(\.goatPalette) private var palette
    public let toolCall: ThreadToolCallCard
    @State private var isExpanded: Bool = false

    public init(toolCall: ThreadToolCallCard) {
        self.toolCall = toolCall
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: statusSymbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(statusColor)
                    Text(toolCall.toolName)
                        .font(GoatTokens.Typography.mono)
                        .foregroundStyle(palette.foreground.color)
                        .lineLimit(1)
                    Spacer()
                    Text(toolCall.durationLabel)
                        .font(GoatTokens.Typography.badge)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .goatTabularDigits()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.iconMuted.color)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(toolCall.toolName), \(statusAccessibilityLabel), \(toolCall.durationLabel)")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                Divider().overlay(palette.border.color)
                VStack(alignment: .leading, spacing: 6) {
                    if !toolCall.argumentsPreview.isEmpty {
                        Text("Args: \(toolCall.argumentsPreview)")
                            .font(GoatTokens.Typography.mono)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .textSelection(.enabled)
                    }
                    if !toolCall.outputPreview.isEmpty {
                        Text(toolCall.outputPreview)
                            .font(GoatTokens.Typography.mono)
                            .foregroundStyle(palette.foreground.color)
                            .textSelection(.enabled)
                    }
                }
                .padding(12)
            }
        }
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
    }

    private var statusSymbol: String {
        switch toolCall.status {
        case .running:
            return "clock"
        case .succeeded:
            return "checkmark.circle"
        case .failed:
            return "xmark.circle"
        }
    }

    private var statusColor: Color {
        switch toolCall.status {
        case .running:
            return palette.foreground.color
        case .succeeded:
            return palette.iconMuted.color
        case .failed:
            return palette.danger.color
        }
    }

    private var statusAccessibilityLabel: String {
        switch toolCall.status {
        case .running:
            return "running"
        case .succeeded:
            return "completed"
        case .failed:
            return "failed"
        }
    }
}

/// Thread message view obeying the Recessed Precision Surface Decision Tree (`DESIGN.md §2`, `PHIL-01`):
/// - `.user` renders as a trailing-aligned `L2-Bubble` (`14pt` radius, `groupedCard`, `1pt` border),
///   suppressing nested borders on embedded markdown blocks (`insideBorderedSurface: true`).
/// - `.assistant` / `.system` / `.tool` render directly on the open transparent `L1-Flat` canvas
///   (zero outer card box/border), keeping embedded code/diff/tool/approval/ask cards single-layer.
public struct ThreadMessageCardView: View {
    @Environment(\.goatPalette) private var palette
    public let message: ThreadMessageItem
    public let streamingTail: ThreadStreamingTailStore?
    @Binding public var askDraftText: String
    public let isDecisionInFlight: Bool
    public let onResolveApproval: (String, InboxDecisionAction) -> Void
    public let onAnswerAsk: (String, String) -> Void

    public init(
        message: ThreadMessageItem,
        streamingTail: ThreadStreamingTailStore?,
        askDraftText: Binding<String>,
        isDecisionInFlight: Bool = false,
        onResolveApproval: @escaping (String, InboxDecisionAction) -> Void,
        onAnswerAsk: @escaping (String, String) -> Void
    ) {
        self.message = message
        self.streamingTail = streamingTail
        self._askDraftText = askDraftText
        self.isDecisionInFlight = isDecisionInFlight
        self.onResolveApproval = onResolveApproval
        self.onAnswerAsk = onAnswerAsk
    }

    public var body: some View {
        switch ThreadMessageSurfaceTier.tier(for: message.role) {
        case .l2UserBubble:
            userBubbleBody
        case .l1FlatCanvas:
            flatCanvasBody
        }
    }

    private var userBubbleBody: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 48)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(message.authorLabel)
                        .font(GoatTokens.Typography.badge)
                        .foregroundStyle(palette.foregroundMuted.color)
                    Spacer(minLength: 8)
                    Text(message.timestampLabel)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .goatTabularDigits()
                }
                messageBodyContent(isMutedProse: false, insideBorderedSurface: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: 520, alignment: .leading)
            .background(palette.groupedCard.color)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
            )
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var flatCanvasBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(message.authorLabel)
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(palette.foregroundMuted.color)
                Spacer()
                Text(message.timestampLabel)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .goatTabularDigits()
            }

            messageBodyContent(isMutedProse: message.role == .system, insideBorderedSurface: false)

            ForEach(message.toolCalls) { toolCall in
                ThreadToolCallCardView(toolCall: toolCall)
            }

            if let diff = message.diffPreview {
                ThreadDiffPreviewCard(diff: diff)
            }

            if let approval = message.inlineApproval {
                inlineApprovalCard(approval)
            }

            if let ask = message.askRequest {
                inlineAskCard(ask)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func messageBodyContent(isMutedProse: Bool, insideBorderedSurface: Bool) -> some View {
        if let streamingTail {
            StreamingMessageTailView(
                messageID: message.id,
                fallbackText: message.body,
                streamingTail: streamingTail,
                isStreaming: message.isStreaming
            )
        } else if !message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ThreadMarkdownRendererView(
                markdown: message.body,
                isMutedProse: isMutedProse,
                insideBorderedSurface: insideBorderedSurface
            )
        }
    }

    private func inlineApprovalCard(_ approval: ThreadInlineApprovalCard) -> some View {
        let isBusy = isDecisionInFlight
            || ThreadDecisionInFlightBridge.shared.isDecisionInFlight(approval.decisionID)
        let resolvedTone = approval.resolutionLabel.map {
            ThreadApprovalResolutionTone.classify(resolutionLabel: $0)
        }
        let headerIconColor: Color = {
            guard let tone = resolvedTone else {
                return palette.attention.color
            }
            switch tone {
            case .neutralResolved:
                return palette.iconMuted.color
            case .dangerDenied:
                return palette.danger.color
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(headerIconColor)
                Text(approval.title)
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
                if approval.requiresBiometricApproval && approval.resolutionLabel == nil {
                    Image(systemName: "faceid")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.iconMuted.color)
                        .accessibilityLabel("Requires biometric authentication")
                }
            }
            Text(approval.summary)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)

            if let resolution = approval.resolutionLabel {
                let resolutionColor: Color = resolvedTone == .dangerDenied
                    ? palette.danger.color
                    : palette.foregroundMuted.color
                Text(resolution)
                    .font(GoatTokens.Typography.badge)
                    .foregroundStyle(resolutionColor)
            } else {
                // Single-layer controls inside card: solid monochrome primary + borderless tonal secondary
                // Disabled state uses opaque semantic tokens (zero .opacity(0.45) double-dimming).
                let approveColors = Self.primaryActionColors(palette: palette, isDisabled: isBusy)
                let denyColors = Self.secondaryActionColors(palette: palette, isDisabled: isBusy)
                HStack(spacing: 8) {
                    Button {
                        onResolveApproval(approval.decisionID, .approve)
                    } label: {
                        Text("Approve")
                            .font(GoatTokens.Typography.pill)
                            .foregroundStyle(approveColors.foreground.color)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .background(approveColors.background.color)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)

                    Button {
                        onResolveApproval(approval.decisionID, .deny)
                    } label: {
                        Text("Deny")
                            .font(GoatTokens.Typography.pill)
                            .foregroundStyle(denyColors.foreground.color)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .background(denyColors.background.color)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
    }

    private func inlineAskCard(_ ask: ThreadAskRequestCard) -> some View {
        let isBusy = isDecisionInFlight
            || ThreadDecisionInFlightBridge.shared.isDecisionInFlight(ask.decisionID)
        let isAnswered = ask.answeredText != nil
        let isSendDisabled = isBusy
            || askDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "questionmark.bubble")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isAnswered ? palette.iconMuted.color : palette.attention.color)
                Text(ask.question)
                    .font(GoatTokens.Typography.sectionTitle)
                    .foregroundStyle(palette.foreground.color)
            }

            if let answered = ask.answeredText {
                // Calm neutral ink, full multi-line wrapping (never bright green, never clipped)
                Text("Answered: \(answered)")
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                if !ask.options.isEmpty {
                    let optionColors = Self.secondaryActionColors(palette: palette, isDisabled: isBusy)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ask.options, id: \.self) { option in
                                Button {
                                    onAnswerAsk(ask.decisionID, option)
                                } label: {
                                    Text(option)
                                        .font(GoatTokens.Typography.pill)
                                        .foregroundStyle(optionColors.foreground.color)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                                        .background(optionColors.background.color)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .disabled(isBusy)
                            }
                        }
                    }
                }
                if ask.allowCustomAnswer {
                    // Borderless recessed input (concentric 8pt inside 12pt card) — zero box-in-box borders
                    // Send button uses explicit opaque disabled tokens (no .opacity(0.45) double-dimming).
                    let sendColors = Self.primaryActionColors(palette: palette, isDisabled: isSendDisabled)
                    HStack(spacing: 8) {
                        TextField("Custom answer...", text: $askDraftText)
                            .font(GoatTokens.Typography.body)
                            .foregroundStyle(palette.foreground.color)
                            .padding(.horizontal, 12)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .background(palette.groupedCard.color)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .disabled(isBusy)

                        Button {
                            onAnswerAsk(ask.decisionID, askDraftText)
                        } label: {
                            Text("Send")
                                .font(GoatTokens.Typography.pill)
                                .foregroundStyle(sendColors.foreground.color)
                                .padding(.horizontal, 16)
                                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                                .background(sendColors.background.color)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(isSendDisabled)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.border.color, lineWidth: GoatTokens.Layout.borderWidth)
        )
    }

    /// Opaque accessible monochrome colors for primary inline card actions (Approve / Send),
    /// eliminating `.opacity(0.45)` double-dimming when combined with SwiftUI `.disabled(true)`.
    public nonisolated static func primaryActionColors(
        palette: GoatColorPalette,
        isDisabled: Bool
    ) -> (foreground: GoatHexColor, background: GoatHexColor) {
        if isDisabled {
            return (foreground: palette.foregroundMuted, background: palette.groupedCard)
        }
        return (foreground: palette.primaryForeground, background: palette.primary)
    }

    /// Opaque accessible monochrome colors for secondary inline card actions (Deny / quick options).
    public nonisolated static func secondaryActionColors(
        palette: GoatColorPalette,
        isDisabled: Bool
    ) -> (foreground: GoatHexColor, background: GoatHexColor) {
        if isDisabled {
            return (foreground: palette.foregroundMuted, background: palette.groupedCard)
        }
        return (foreground: palette.foreground, background: palette.groupedCard)
    }
}

/// Floating pill shown when scrolled away from bottom, displaying unread count in tabular digits.
public struct JumpToBottomPill: View {
    @Environment(\.goatPalette) private var palette
    public let unreadCount: Int
    public let action: () -> Void

    public init(unreadCount: Int, action: @escaping () -> Void) {
        self.unreadCount = unreadCount
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                if unreadCount > 0 {
                    Text("\(unreadCount) new")
                        .font(GoatTokens.Typography.badge)
                        .goatTabularDigits()
                } else {
                    Text("Latest")
                        .font(GoatTokens.Typography.badge)
                }
            }
            .foregroundStyle(palette.primaryForeground.color)
            .padding(.horizontal, 14)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            .background(palette.primary.color)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unreadCount > 0 ? "Jump to bottom, \(unreadCount) new messages" : "Jump to bottom")
    }
}
