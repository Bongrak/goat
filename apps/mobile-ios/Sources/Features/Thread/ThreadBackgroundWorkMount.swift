import SwiftUI

/// RN `BackgroundWorkStopRequest` and `isBackgroundWorkStopPending` (`threadExecution.ts:773-790`): a sent stop keeps
/// "Stopping..." while any task it named is still listed, for at most 10 s after the call returns.
struct ThreadBackgroundStopRequest: Equatable {
    static let retryAfter: TimeInterval = 10
    var threadID: String
    var taskIDs: [String]
    /// nil while the stop call is in flight.
    var retryAt: Date?

    func isPending(threadID: String, tasks: [ThreadBackgroundWork.Item], now: Date) -> Bool {
        guard self.threadID == threadID else { return false }
        guard let retryAt else { return true }
        guard now < retryAt else { return false }
        return tasks.contains { taskIDs.contains($0.taskID) }
    }
}

extension ThreadFloatingControlLogic {
    /// The floating status native can source today: background work (RN `ThreadDetailScreen.tsx:885-912` through
    /// `resolveComposerBackgroundPlacement`). Connection, stop, hold, child input and Pi wait on the live client and
    /// are not rendered. Without a Background work screen there is no status, so nothing points at a missing sheet.
    static func backgroundStatus(
        work: ThreadBackgroundWork?,
        isDraft: Bool,
        isReady: Bool,
        hasPendingRequest: Bool,
        stopping: Bool,
        availableWidth: Double,
        control: FloatingControlState,
        canOpenSheet: Bool
    ) -> FloatingWorkingStatus? {
        guard canOpenSheet, let work, let presentation = presentThreadBackgroundWork(work) else { return nil }
        var input = FloatingWorkingStatusInput()
        input.draft = isDraft
        input.ready = isReady
        input.pendingApproval = hasPendingRequest
        input.background = FloatingWorkingStatusInput.Background(
            title: presentation.title,
            waiting: presentation.rows.contains { $0.item.waiting },
            items: presentation.rows.map { .init(taskId: $0.item.taskID, kind: $0.item.kind.rawValue, label: $0.item.label) }
        )
        input.activeThreadBusy = work.parentBusy
        input.canOperateThread = work.canOperateThread
        input.stopping = stopping
        input.availableWidth = availableWidth
        input.showScrollToEnd = control.showsScrollToEnd
        input.agentsLabel = control.agents?.label
        input.queuedCount = control.queuedCount
        input.devicePreviewCount = control.devicePreviewCount
        input.browserTabCount = control.browserTabCount
        guard let status = FloatingWorkingStatus.resolve(input), status.kind == .background || !status.cardBackgroundItems.isEmpty
        else { return nil }
        return status
    }

    /// RN passes the background status's Stop as the capsule's trailing action (`floating-working-control.tsx:96-99`).
    static func withBackgroundStop(_ control: FloatingControlState, status: FloatingWorkingStatus?) -> FloatingControlState {
        guard let status, status.kind == .background, status.placement == .capsule, status.secondaryAction == .stop else {
            return control
        }
        var state = control
        state.stop = FloatingStopAction(
            label: status.secondaryActionLabel ?? "Stop",
            accessibilityLabel: status.secondaryActionAccessibilityLabel ?? "Stop background work",
            disabled: status.secondaryActionDisabled
        )
        return state
    }

    /// RN `availableLabelWidth` (`floating-working-control.tsx:105-117`) with the resolver's segment estimates.
    static func backgroundLabelMaxWidth(availableWidth: Double, control: FloatingControlState, stopping: Bool) -> CGFloat {
        let scroll = control.showsScrollToEnd ? 76.0 : 16.0
        let stop = stopping ? 96.0 : 62.0
        let agents = control.agents.map { 40.0 + Double($0.label.utf16.count * 7) } ?? 0
        let queue = control.queuedCount > 0 ? 44.0 + ceil(Double("\(control.queuedCount) queued".utf16.count) * 6.5) : 0
        let preview = Double((control.devicePreviewCount > 0 ? 44 : 0) + (control.browserTabCount > 0 ? 44 : 0))
        return CGFloat(max(96, availableWidth - scroll - stop - agents - queue - preview))
    }
}

extension ThreadFloatingControlModel {
    func followBackgroundWork(environmentID: String, threadID: String, client: any GoatCoreClientProtocol) async {
        do {
            for try await work in client.subscribeThreadBackgroundWork(environmentID: environmentID, threadID: threadID) {
                backgroundWork = work
            }
        } catch {
            backgroundWork = nil
        }
    }

    func isBackgroundStopPending(threadID: String, now: Date = Date()) -> Bool {
        backgroundStop?.isPending(threadID: threadID, tasks: backgroundWork?.items ?? [], now: now) ?? false
    }

    /// RN `runStatusAction("stop")` (`ThreadDetailScreen.tsx:676-756`): one stop at a time, only when the thread may be
    /// operated; a failure that was not an interruption opens the alert with the per-target summary.
    func stopBackgroundWork(threadID: String, client: any GoatCoreClientProtocol) async {
        guard let work = backgroundWork, work.canOperateThread, !isBackgroundStopPending(threadID: threadID) else { return }
        let request = ThreadBackgroundStopRequest(threadID: threadID, taskIDs: work.items.map(\.taskID), retryAt: nil)
        backgroundStop = request
        let result = await stopThreadBackgroundWork(parent: threadID, work: work, client: client)
        if result.failed && !result.interrupted {
            backgroundStopFailure = result.targetSummary ?? result.detail ?? "Try again."
        }
        guard backgroundStop == request else { return }
        guard !result.failed else { backgroundStop = nil; return }
        let sent = ThreadBackgroundStopRequest(threadID: threadID, taskIDs: request.taskIDs,
                                               retryAt: Date().addingTimeInterval(ThreadBackgroundStopRequest.retryAfter))
        backgroundStop = sent
        // The retry window ends on its own (RN `useDeadlinePassed(retryAt)`), so Stop comes back without a new update.
        try? await Task.sleep(for: .seconds(ThreadBackgroundStopRequest.retryAfter))
        if backgroundStop == sent { backgroundStop = nil }
    }
}

/// The background status inside the capsule: a muted symbol and the label; it opens Background work
/// (RN `floating-working-control.tsx:494-517`).
struct ThreadBackgroundStatusLabel: View {
    let status: FloatingWorkingStatus
    let maxWidth: CGFloat
    let onOpen: () -> Void
    @Environment(\.goatPalette) private var palette

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 6) {
                Image(systemName: Self.symbol(status.backgroundIcon))
                    .font(.system(size: 13))
                    .foregroundStyle(palette.foregroundMuted.color)
                Text(status.label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.foreground.color)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: maxWidth, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(status.accessibilityLabel)
    }

    static func symbol(_ icon: FloatingWorkingStatus.BackgroundIcon?) -> String {
        switch icon {
        case .eye: return "eye"
        case .hourglass: return "hourglass"
        case .terminal, nil: return "terminal"
        }
    }
}

/// The composer card when the capsule has no room (RN `ComposerBackgroundWorkBanner`, `ComposerStatusBanners.tsx:225-287`).
struct ThreadBackgroundWorkCard: View {
    let title: String
    let items: [FloatingWorkingStatusInput.Background.Item]
    let waiting: Bool
    let stopping: Bool
    let canOperateThread: Bool
    let onOpen: () -> Void
    let onStop: () -> Void
    @Environment(\.goatPalette) private var palette

    var body: some View {
        let labels = items.map(\.label).joined(separator: ", ")
        let stopDisabled = !canOperateThread || stopping
        HStack(spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 8) {
                    Image(systemName: Self.symbol(items: items, waiting: waiting))
                        .font(.system(size: 14))
                        .foregroundStyle(palette.iconMuted.color)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.caption.weight(.semibold)).foregroundStyle(palette.foreground.color).lineLimit(1)
                        if items.count > 1 {
                            Text(labels).font(.caption).foregroundStyle(palette.foregroundMuted.color).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title): \(labels)")
            Button(action: onStop) {
                Text(stopping ? "Stopping..." : "Stop")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.foreground.color)
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(stopDisabled)
            .opacity(stopDisabled ? 0.5 : 1)
            .accessibilityLabel("Stop background work")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.groupedCard.color))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(palette.border.color, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    /// RN: eye for a PR watch, person.2 while waiting, terminal otherwise (`ComposerStatusBanners.tsx:240-245`).
    static func symbol(items: [FloatingWorkingStatusInput.Background.Item], waiting: Bool) -> String {
        if let first = items.first, first.taskId.hasPrefix("pull-request-watch:") { return "eye" }
        return waiting ? "person.2" : "terminal"
    }
}
