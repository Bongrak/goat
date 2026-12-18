import SwiftUI

public struct InboxBucketSectionHeader: View {
    @Environment(\.goatPalette) private var palette
    public let bucket: InboxPriorityBucket
    public let count: Int

    public init(bucket: InboxPriorityBucket, count: Int) {
        self.bucket = bucket
        self.count = count
    }

    public var body: some View {
        let presentation = InboxBucketHeaderPresentation.presentation(for: bucket)
        HStack(spacing: 8) {
            if presentation.showsDot {
                Circle()
                    .fill(dotColor(for: presentation.tone))
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            }
            Text(bucket.rawValue)
                .font(GoatTokens.Typography.sectionTitle)
                .foregroundStyle(palette.foreground.color)
            Spacer()
            Text("\(count)")
                .font(GoatTokens.Typography.badge)
                .foregroundStyle(palette.foregroundMuted.color)
                .goatTabularDigits()
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    private func dotColor(for tone: InboxBucketHeaderPresentation.Tone) -> Color {
        switch tone {
        case .attention:
            return palette.attention.color
        case .neutral:
            return palette.foreground.color
        }
    }
}

public struct InboxDecisionCard: View {
    @Environment(\.goatPalette) private var palette
    public let item: InboxDecisionItem
    public let isBusy: Bool
    @Binding public var answerDraft: String
    public let onApprove: () -> Void
    public let onDeny: () -> Void
    public let onAnswer: (String) -> Void
    public let onSnooze: () -> Void
    public let onUnsnooze: () -> Void
    public let onMarkRead: () -> Void
    public let onOpenThread: () -> Void

    public init(
        item: InboxDecisionItem,
        isBusy: Bool,
        answerDraft: Binding<String>,
        onApprove: @escaping () -> Void,
        onDeny: @escaping () -> Void,
        onAnswer: @escaping (String) -> Void,
        onSnooze: @escaping () -> Void,
        onUnsnooze: @escaping () -> Void,
        onMarkRead: @escaping () -> Void,
        onOpenThread: @escaping () -> Void
    ) {
        self.item = item
        self.isBusy = isBusy
        self._answerDraft = answerDraft
        self.onApprove = onApprove
        self.onDeny = onDeny
        self.onAnswer = onAnswer
        self.onSnooze = onSnooze
        self.onUnsnooze = onUnsnooze
        self.onMarkRead = onMarkRead
        self.onOpenThread = onOpenThread
    }

    private var presentation: InboxItemPresentation {
        InboxItemPresentation.presentation(for: item)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow

            Text(item.title)
                .font(.system(size: 16, weight: presentation.usesSemiboldTitle ? .semibold : .regular))
                .foregroundStyle(palette.foreground.color)

            Text(item.summary)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)

            if let snoozeLabel = item.snoozeUntilLabel {
                HStack(spacing: 6) {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.iconMuted.color)
                        .accessibilityHidden(true)
                    Text(snoozeLabel)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                }
            }

            actionControls
        }
        .padding(GoatTokens.Layout.cardPadding)
        .goatCardStyle(palette)
        .opacity(isBusy ? 0.65 : 1.0)
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            if let symbolName = presentation.symbolName {
                Image(systemName: symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(kindColor(for: presentation.tone))
                    .accessibilityHidden(true)
            }
            Text(item.sourceLabel)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
                .lineLimit(1)
            if item.requiresBiometricApproval {
                Image(systemName: "faceid")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.iconMuted.color)
                    .accessibilityLabel("Requires Face ID")
            }
            if presentation.showsUnreadDot {
                Circle()
                    .fill(palette.foreground.color)
                    .frame(width: 6, height: 6)
                    .accessibilityLabel("Unread")
            }
            Spacer()
            Text(item.ageLabel)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
                .goatTabularDigits()
        }
    }

    @ViewBuilder
    private var actionControls: some View {
        switch item.bucket {
        case .snoozed:
            HStack(spacing: 8) {
                GoatPrimaryButton("Unsnooze", systemImage: "bell", isDisabled: isBusy, action: onUnsnooze)
                openThreadButton
                Spacer()
            }

        case .needsYou:
            if item.kind == .question {
                VStack(alignment: .leading, spacing: 8) {
                    if !item.quickAnswerOptions.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(item.quickAnswerOptions, id: \.self) { option in
                                    GoatCardActionButton(option, isDisabled: isBusy) {
                                        onAnswer(option)
                                    }
                                }
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        TextField("Write an answer...", text: $answerDraft)
                            .font(GoatTokens.Typography.body)
                            .foregroundStyle(palette.foreground.color)
                            .padding(.horizontal, 12)
                            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                            .background(palette.groupedCard.color)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityLabel("Answer for \(item.title)")
                        GoatPrimaryButton("Answer", isDisabled: isBusy || answerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                            onAnswer(answerDraft)
                        }
                        openThreadButton
                    }
                }
            } else {
                HStack(spacing: 8) {
                    GoatPrimaryButton("Approve", isFullWidth: true, isDisabled: isBusy, action: onApprove)
                    GoatCardActionButton("Deny", isFullWidth: true, isDisabled: isBusy, action: onDeny)
                    GoatCardIconButton(
                        systemImage: "clock",
                        accessibilityLabel: "Snooze item",
                        isDisabled: isBusy,
                        action: onSnooze
                    )
                    openThreadButton
                }
            }

        case .running:
            HStack(spacing: 8) {
                GoatCardActionButton("Inspect live run", systemImage: "arrow.up.right", action: onOpenThread)
                GoatCardActionButton("Snooze", systemImage: "clock", isDisabled: isBusy, action: onSnooze)
                Spacer()
            }

        case .unreadDone:
            HStack(spacing: 8) {
                GoatPrimaryButton("Mark read", systemImage: "checkmark", isDisabled: isBusy, action: onMarkRead)
                GoatCardActionButton("Open thread", systemImage: "arrow.up.right", action: onOpenThread)
                Spacer()
            }
        }
    }

    private var openThreadButton: some View {
        GoatCardIconButton(
            systemImage: "arrow.up.right",
            accessibilityLabel: "Open thread",
            action: onOpenThread
        )
    }

    private func kindColor(for tone: InboxItemPresentation.Tone) -> Color {
        switch tone {
        case .attention:
            return palette.attention.color
        case .neutral:
            return item.kind == .runFailure ? palette.foregroundMuted.color : palette.icon.color
        }
    }
}
