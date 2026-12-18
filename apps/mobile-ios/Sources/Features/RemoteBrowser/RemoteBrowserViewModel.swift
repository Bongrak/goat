import CoreGraphics
import Foundation
import ImageIO
import Observation

/// MainActor state for the native remote browser live view: a port of useGoat2LiveView.ts plus the
/// Goat2LiveViewScreen gating in BrowserPreviewRouteScreen.tsx.
///
/// Safety rules:
/// - Input reaches the host only while this phone holds the tab's lease (controller "you", canOperate), the
///   picture is live (no privacy curtain or other unavailable reason), the app is in the foreground and Stop has
///   not been pressed. The gate is checked when an action is queued and again right before it is sent, so a
///   queued click never lands after a tab switch, a stop, a curtain or a lease change.
/// - Take and release run one at a time. A release that fails is kept and retried (250 ms doubling to 5 s) and
///   blocks the next take until it succeeds; only a closed session clears it.
/// - Frames are bound to their subscription; a switched tab never flashes the previous tab's picture.
/// - Diagnostics never hold a page path, query, typed text or token.
@Observable
@MainActor
public final class RemoteBrowserViewModel {
    public enum LoadState: Equatable, Sendable {
        case idle
        case loading
        case live
        case failed(String)
    }

    public static let diagnosticsLimit = 50
    public static let stopReason = "Browser control stop requested from mobile live view"
    public static let browserStoppedMessage = "Browser control stopped. The conversation keeps going. Resume on desktop."

    public let threadId: String
    /// Names the machine in the Stop disclosure for a remote thread; nil means this machine.
    public let remoteMachineName: String?

    public private(set) var loadState: LoadState = .idle
    public private(set) var capabilities = RemoteBrowserCapabilities(wire: [])
    public private(set) var tabs: [RemoteBrowserTab] = []
    public private(set) var activeTabId: String?
    public private(set) var frame: RemoteBrowserFrame?
    public private(set) var frameImage: CGImage?
    public private(set) var control: RemoteBrowserControlState?
    public private(set) var isControlBusy = false
    public private(set) var isStopping = false
    public private(set) var isNavigating = false
    public private(set) var isForeground = true
    public private(set) var browserStoppedNotice: String?
    public private(set) var errorMessage: String?
    public private(set) var addressError: String?
    public var addressDraft = "" {
        didSet {
            if addressDraft != oldValue, addressError != nil { addressError = nil }
        }
    }

    public var textDraft = ""
    public private(set) var diagnostics: [String] = []
    public private(set) var blockedActionCount = 0
    public private(set) var droppedStaleFrameCount = 0
    public private(set) var lastDispatchedActionSeq = 0
    /// Bumps whenever the target, stop or foreground changes so the viewport forgets a touch in progress.
    public private(set) var interactionEpoch = 0

    private var tabsLoaded = false
    private var streamUnavailableReason: RemoteBrowserUnavailableReason?
    private var inputLatchedOff = false
    private var pendingReleases: [String: String] = [:]

    @ObservationIgnored private let service: any RemoteBrowserServiceProtocol
    @ObservationIgnored private let sleep: @Sendable (UInt64) async -> Void
    @ObservationIgnored private var targetEpoch = 0
    @ObservationIgnored private var controlEpoch = 0
    @ObservationIgnored private var frameGeneration = 0
    @ObservationIgnored private var navigationGeneration = 0
    @ObservationIgnored private var lastFrameSeq: Int?
    @ObservationIgnored private var nextActionSeq = 0
    @ObservationIgnored private var controlInFlight = false
    @ObservationIgnored private var activeLease: (epoch: Int, tabId: String?)?
    @ObservationIgnored private var wheelRemainder = (x: 0.0, y: 0.0)
    @ObservationIgnored private var frameTask: Task<Void, Never>?
    @ObservationIgnored private var controlTask: Task<Void, Never>?
    @ObservationIgnored private var tabsTask: Task<Void, Never>?
    @ObservationIgnored private var reconcileTask: Task<Void, Never>?
    @ObservationIgnored private var inputTail: Task<Void, Never>?
    @ObservationIgnored private var controlTail: Task<Void, Never>?

    public init(
        service: any RemoteBrowserServiceProtocol,
        threadId: String,
        initialTabId: String? = nil,
        remoteMachineName: String? = nil,
        sleep: @escaping @Sendable (UInt64) async -> Void = { milliseconds in
            try? await Task.sleep(nanoseconds: milliseconds * 1_000_000)
        }
    ) {
        self.service = service
        self.threadId = threadId
        self.activeTabId = initialTabId
        self.remoteMachineName = remoteMachineName
        self.sleep = sleep
    }

    // MARK: Derived state

    /// Why no picture is shown, or nil while it is live.
    public var unavailableReason: RemoteBrowserUnavailableReason? {
        guard loadState == .live else { return nil }
        if !capabilities.previewFrames { return .hostUnsupported }
        if let streamUnavailableReason { return streamUnavailableReason }
        if tabsLoaded, tabs.isEmpty, frame == nil { return .tabClosed }
        return nil
    }

    /// controller "you" with canOperate on this tab.
    public var isInControl: Bool {
        control?.controller == .you && control?.canOperate == true
    }

    /// RN canInteract: the only state in which clicks, scrolls, text, history, reload and addresses are sent.
    public var hasControlLease: Bool {
        loadState == .live
            && isForeground
            && capabilities.liveControl
            && !inputLatchedOff
            && !isStopping
            && unavailableReason == nil
            && frame != nil
            && isInControl
    }

    public var canTakeControl: Bool {
        loadState == .live
            && capabilities.liveControl
            && !isControlBusy
            && !isStopping
            && control?.controller != .anotherViewer
            && !(unavailableReason?.blocksControl ?? false)
    }

    /// The address field is offered to a phone that may take control; it works only while in control.
    public var showsAddressBar: Bool { loadState == .live && capabilities.liveControl }

    /// The Tabs menu appears with two or more tabs.
    public var showsTabMenu: Bool { tabs.count > 1 }

    public var showsStop: Bool {
        loadState == .live && capabilities.computerUseStop && unavailableReason != .disconnected
            && browserStoppedNotice == nil
    }

    public var stopDisclosure: String? {
        guard showsStop else { return nil }
        let machine = remoteMachineName ?? "this machine"
        return "Stop pauses all agent control of browsers, screens and devices on \(machine) right away. The conversation keeps going. Resume on desktop."
    }

    public var statusNotice: String? {
        if control?.controller == .anotherViewer { return "Another viewer is in control." }
        if loadState == .live, !capabilities.liveControl, unavailableReason == nil {
            return "Live control is not enabled on this host."
        }
        return nil
    }

    public var pendingReleaseCount: Int { pendingReleases.count }

    /// The agent's cursor, shown only while this phone is watching.
    public var agentCursor: RemoteBrowserNormalizedPoint? {
        guard !hasControlLease, unavailableReason == nil, let frame, let cursor = frame.cursor,
              frame.cursorPhase != "hidden", frame.cursorPhase != "yielded",
              cursor.x.isFinite, cursor.y.isFinite, (0...1).contains(cursor.x), (0...1).contains(cursor.y)
        else {
            return nil
        }
        return cursor
    }

    public func tabLabel(at index: Int) -> String { "Browser \(index + 1)" }

    // MARK: Lifecycle

    public func load() async {
        cancelStreams()
        loadState = .loading
        errorMessage = nil
        do {
            capabilities = try await service.capabilities()
            let initial = try await service.listTabs(threadId: threadId)
            tabs = RemoteBrowserTabs.sorted(initial)
            tabsLoaded = true
            activeTabId = RemoteBrowserTabs.resolveActive(tabs, selected: activeTabId)
            loadState = .live
            startTabUpdates()
            retarget()
        } catch {
            loadState = .failed(Self.message(for: error, fallback: RemoteBrowserUnavailableReason.loadFailed.message))
            log("load failed: \(Self.message(for: error, fallback: "unknown"))")
        }
    }

    public func retry() async {
        if !pendingReleases.isEmpty { scheduleReconcile() }
        await load()
    }

    /// Leaving the screen: release the lease and stop every stream.
    public func teardown() {
        releaseLeaseForTargetChange()
        cancelStreams()
        loadState = .idle
    }

    /// RN live = focused && foreground: going to the background drops the picture and gives the lease back.
    public func setForeground(_ foreground: Bool) {
        guard foreground != isForeground else { return }
        isForeground = foreground
        retarget()
    }

    public func selectTab(_ tabId: String) {
        guard tabId != activeTabId else { return }
        activeTabId = tabId
        retarget()
    }

    // MARK: Control

    @discardableResult
    public func takeControl() async -> Bool {
        guard loadState == .live, isForeground else {
            errorMessage = "Live view is not active."
            return false
        }
        guard capabilities.liveControl else {
            errorMessage = "This device cannot take control of live view."
            return false
        }
        guard !controlInFlight else {
            errorMessage = "A control request is already in progress."
            return false
        }
        let takeTargetEpoch = targetEpoch
        controlEpoch += 1
        let takeControlEpoch = controlEpoch
        let tab = activeTabId
        controlInFlight = true
        isControlBusy = true
        errorMessage = nil
        let granted = await enqueueControl { [self] in
            guard targetEpoch == takeTargetEpoch, controlEpoch == takeControlEpoch else { return false }
            if !pendingReleases.isEmpty {
                let reconciled = await reconcilePendingReleases()
                if !reconciled {
                    scheduleReconcile()
                    if targetEpoch == takeTargetEpoch, controlEpoch == takeControlEpoch {
                        errorMessage = pendingReleases.values.first ?? "Could not release control."
                    }
                    return false
                }
                guard targetEpoch == takeTargetEpoch, controlEpoch == takeControlEpoch else { return false }
            }
            do {
                let state = try await service.takeControl(threadId: threadId, tabId: tab)
                let isGrant = state?.controller == .you
                let resolvedTab = state?.tabId ?? tab
                guard targetEpoch == takeTargetEpoch, controlEpoch == takeControlEpoch else {
                    // Stop, a tab switch or the background arrived while the take was in flight: hand the
                    // grant straight back inside this same queue slot.
                    if isGrant { await releaseOrRecord(tabId: resolvedTab) }
                    return false
                }
                if isGrant {
                    activeLease = (takeTargetEpoch, resolvedTab)
                    inputLatchedOff = false
                    browserStoppedNotice = nil
                }
                if let state { control = state }
                log("take control: \(isGrant ? "granted" : "refused")")
                return isGrant && state?.canOperate == true
            } catch {
                if targetEpoch == takeTargetEpoch, controlEpoch == takeControlEpoch {
                    errorMessage = Self.message(for: error, fallback: "Could not take control.")
                }
                log("take control failed: \(Self.message(for: error, fallback: "unknown"))")
                return false
            }
        }
        if targetEpoch == takeTargetEpoch, controlEpoch == takeControlEpoch {
            controlInFlight = false
            isControlBusy = false
        }
        return granted
    }

    @discardableResult
    public func releaseControl() async -> Bool {
        let releaseTargetEpoch = targetEpoch
        controlEpoch += 1
        let releaseControlEpoch = controlEpoch
        let leaseTab = activeLease?.epoch == releaseTargetEpoch ? activeLease?.tabId : activeTabId
        controlInFlight = true
        isControlBusy = true
        errorMessage = nil
        let released = await enqueueControl { [self] in
            let fresh = { self.targetEpoch == releaseTargetEpoch && self.controlEpoch == releaseControlEpoch }
            do {
                let state = try await service.releaseControl(threadId: threadId, tabId: leaseTab)
                pendingReleases[Self.releaseKey(leaseTab)] = nil
                if activeLease?.epoch == releaseTargetEpoch { activeLease = nil }
                let reconciled = pendingReleases.isEmpty ? true : await reconcilePendingReleases()
                if fresh() {
                    control = state
                    if !reconciled { errorMessage = pendingReleases.values.first ?? "Could not release control." }
                }
                log("release control")
                return reconciled
            } catch {
                recordReleaseFailure(error, tabId: leaseTab)
                if fresh() { errorMessage = Self.message(for: error, fallback: "Could not release control.") }
                return false
            }
        }
        if targetEpoch == releaseTargetEpoch, controlEpoch == releaseControlEpoch {
            controlInFlight = false
            isControlBusy = false
        }
        return released
    }

    /// Stop browser control: input is latched off before anything else, any pending take is invalidated, the
    /// lease is released beside the stop request (never ahead of it), and the page stays on screen.
    public func emergencyStop() async {
        guard !isStopping, capabilities.computerUseStop else { return }
        isStopping = true
        inputLatchedOff = true
        errorMessage = nil
        controlEpoch += 1
        controlInFlight = false
        isControlBusy = false
        interactionEpoch += 1
        let lease = activeLease?.epoch == targetEpoch ? activeLease : nil
        activeLease = nil
        let releaseTask = Task { [self] () -> Bool in
            guard let lease else {
                return pendingReleases.isEmpty ? true : await enqueueControl { await self.reconcilePendingReleases() }
            }
            return await enqueueControl { await self.releaseOrRecord(tabId: lease.tabId) }
        }
        do {
            try await service.stopBrowserControl(reason: Self.stopReason)
            browserStoppedNotice = Self.browserStoppedMessage
            log("stop browser control")
            let released = await releaseTask.value
            if !released { errorMessage = "Stopped, but control may still be held." }
        } catch {
            errorMessage = Self.message(for: error, fallback: "Could not stop browser control.")
            log("stop failed: \(Self.message(for: error, fallback: "unknown"))")
        }
        isStopping = false
    }

    // MARK: Input

    /// Maps a viewport gesture to goat2.liveViewInput events and queues them. Returns false (and sends
    /// nothing) unless this phone holds the lease.
    @discardableResult
    public func handle(_ intent: RemoteBrowserGestureIntent, containerSize: CGSize) -> Bool {
        guard hasControlLease, let frame else {
            blockedActionCount += 1
            return false
        }
        let viewportWidth = Double(control?.viewportWidth ?? frame.viewportWidth ?? frame.width)
        let viewportHeight = Double(control?.viewportHeight ?? frame.viewportHeight ?? frame.height)
        let containerWidth = Double(containerSize.width)
        let containerHeight = Double(containerSize.height)
        switch intent {
        case let .click(x, y, clickCount):
            guard let point = RemoteBrowserCoordinateMapper.mapTouch(
                locationX: x, locationY: y,
                containerWidth: containerWidth, containerHeight: containerHeight,
                viewportWidth: viewportWidth, viewportHeight: viewportHeight,
                frameWidth: Double(frame.width), frameHeight: Double(frame.height)
            ) else {
                blockedActionCount += 1
                return false
            }
            enqueueInput(RemoteBrowserInputFactory.click(at: point, clickCount: clickCount))
            return true
        case let .scroll(x, y, deltaX, deltaY):
            guard let rect = RemoteBrowserCoordinateMapper.contentRect(
                containerWidth: containerWidth, containerHeight: containerHeight,
                mediaWidth: Double(frame.width), mediaHeight: Double(frame.height)
            ),
                let point = RemoteBrowserCoordinateMapper.mapTouch(
                    locationX: x, locationY: y,
                    containerWidth: containerWidth, containerHeight: containerHeight,
                    viewportWidth: viewportWidth, viewportHeight: viewportHeight,
                    frameWidth: Double(frame.width), frameHeight: Double(frame.height)
                )
            else {
                blockedActionCount += 1
                return false
            }
            // One scale for both axes (CSS px per fitted point), with sub-pixel remainders carried forward.
            let scale = viewportWidth / rect.width
            let totalX = deltaX * scale + wheelRemainder.x
            let totalY = deltaY * scale + wheelRemainder.y
            guard let event = RemoteBrowserInputFactory.wheel(at: point, deltaX: totalX, deltaY: totalY),
                  case let .wheel(_, _, sentX, sentY, _) = event
            else {
                wheelRemainder = (totalX, totalY)
                return true
            }
            wheelRemainder = (totalX - Double(sentX), totalY - Double(sentY))
            if abs(wheelRemainder.x) >= 1 || abs(wheelRemainder.y) >= 1 { wheelRemainder = (0, 0) }
            enqueueInput([event])
            return true
        }
    }

    public func goBack() { sendCommand(.history(.back)) }
    public func goForward() { sendCommand(.history(.forward)) }
    public func reload() { sendCommand(.reload(ignoreCache: nil)) }

    /// Send (or return) in the text row.
    public func sendText() {
        guard hasControlLease else {
            blockedActionCount += 1
            return
        }
        switch RemoteBrowserInputFactory.text(textDraft) {
        case .failure(.empty):
            return
        case .failure(.tooLong):
            errorMessage = "This text is too long to send."
        case let .success(event):
            textDraft = ""
            enqueueInput([event])
        }
    }

    /// Go in the address field. The field never shows the page's own address.
    public func navigate() async {
        guard hasControlLease else {
            blockedActionCount += 1
            return
        }
        let url: String
        switch RemoteBrowserAddress.parse(addressDraft) {
        case let .failure(failure):
            addressError = failure.message
            return
        case let .success(normalized):
            url = normalized
        }
        addressDraft = url
        addressError = nil
        let navTargetEpoch = targetEpoch
        let navControlEpoch = controlEpoch
        navigationGeneration += 1
        let generation = navigationGeneration
        let tab = activeTabId
        isNavigating = true
        log("navigate \(RemoteBrowserRedactor.redactURL(url))")
        let isCurrent = {
            self.targetEpoch == navTargetEpoch && self.controlEpoch == navControlEpoch
                && self.navigationGeneration == generation
        }
        do {
            let state = try await service.navigate(threadId: threadId, tabId: tab, url: url)
            guard isCurrent() else {
                if navigationGeneration == generation { isNavigating = false }
                log("navigate reply dropped (target changed)")
                return
            }
            isNavigating = false
            errorMessage = nil
            if let opened = state?.tabId, opened != tab {
                // The shown tab was gone: the host opened the address in a new tab, so follow it.
                selectTab(opened)
            } else if let state {
                control = state
            }
        } catch {
            guard isCurrent() else {
                if navigationGeneration == generation { isNavigating = false }
                return
            }
            isNavigating = false
            errorMessage = Self.message(for: error, fallback: "Could not open this address.")
            log("navigate failed: \(Self.message(for: error, fallback: "unknown"))")
        }
    }

    // MARK: Internals

    private func sendCommand(_ event: RemoteBrowserInputEvent) {
        guard hasControlLease else {
            blockedActionCount += 1
            return
        }
        enqueueInput([event])
    }

    /// FIFO input: each event waits for the previous one and re-checks the gate right before it is sent.
    private func enqueueInput(_ events: [RemoteBrowserInputEvent]) {
        let epoch = targetEpoch
        let tab = activeTabId
        for event in events {
            nextActionSeq += 1
            let seq = nextActionSeq
            let previous = inputTail
            inputTail = Task { [weak self] in
                await previous?.value
                guard let self else { return }
                guard self.targetEpoch == epoch, self.hasControlLease else {
                    self.blockedActionCount += 1
                    return
                }
                guard seq > self.lastDispatchedActionSeq else { return }
                self.lastDispatchedActionSeq = seq
                self.log(event.diagnosticLabel)
                do {
                    try await self.service.sendInput(threadId: self.threadId, tabId: tab, event: event)
                } catch {
                    if self.targetEpoch == epoch {
                        let message = Self.message(for: error, fallback: "")
                        if !message.isEmpty { self.errorMessage = message }
                    }
                }
            }
        }
    }

    private func enqueueControl<T: Sendable>(_ operation: @escaping @MainActor () async -> T) async -> T {
        let previous = controlTail
        let task = Task { @MainActor in
            await previous?.value
            return await operation()
        }
        controlTail = Task { _ = await task.value }
        return await task.value
    }

    /// Releases once, retries once, then records the lease for background reconciliation.
    @discardableResult
    private func releaseOrRecord(tabId: String?) async -> Bool {
        for attempt in 0..<2 {
            do {
                let state = try await service.releaseControl(threadId: threadId, tabId: tabId)
                pendingReleases[Self.releaseKey(tabId)] = nil
                if let state, state.tabId == activeTabId { control = state }
                return true
            } catch {
                if Self.isSessionClosed(error) {
                    pendingReleases.removeAll()
                    return true
                }
                if attempt == 1 { recordReleaseFailure(error, tabId: tabId) }
            }
        }
        return false
    }

    private func recordReleaseFailure(_ error: any Error, tabId: String?) {
        if Self.isSessionClosed(error) {
            pendingReleases.removeAll()
            return
        }
        pendingReleases[Self.releaseKey(tabId)] = Self.message(for: error, fallback: "Could not release control.")
        log("release failed; will retry")
        scheduleReconcile()
    }

    private func reconcilePendingReleases() async -> Bool {
        for key in pendingReleases.keys.sorted() {
            do {
                _ = try await service.releaseControl(threadId: threadId, tabId: key.isEmpty ? nil : key)
                pendingReleases[key] = nil
            } catch {
                if Self.isSessionClosed(error) {
                    pendingReleases.removeAll()
                    return true
                }
                pendingReleases[key] = Self.message(for: error, fallback: "Could not release control.")
            }
        }
        return pendingReleases.isEmpty
    }

    /// Background retries 250 ms, 500 ms, 1 s, 2 s, 4 s, then every 5 s until the host confirms.
    private func scheduleReconcile() {
        guard reconcileTask == nil, !pendingReleases.isEmpty else { return }
        reconcileTask = Task { [weak self] in
            var attempt = 0
            while let self, !self.pendingReleases.isEmpty, !Task.isCancelled {
                let delay = min(250 * (1 << UInt64(min(attempt, 5))), 5_000)
                await self.sleep(UInt64(delay))
                attempt = min(attempt + 1, 5)
                let done = await self.enqueueControl { await self.reconcilePendingReleases() }
                if done { break }
            }
            self?.reconcileTask = nil
        }
    }

    private func releaseLeaseForTargetChange() {
        guard let lease = activeLease, lease.epoch == targetEpoch else { return }
        activeLease = nil
        Task { [self] in
            _ = await enqueueControl { await self.releaseOrRecord(tabId: lease.tabId) }
        }
    }

    /// Tab, foreground or load change: drop the picture and control in the same update, hand back the old
    /// lease, and (when live) subscribe to the new target.
    private func retarget() {
        releaseLeaseForTargetChange()
        targetEpoch += 1
        controlEpoch += 1
        interactionEpoch += 1
        controlInFlight = false
        isControlBusy = false
        isNavigating = false
        frameGeneration += 1
        lastFrameSeq = nil
        wheelRemainder = (0, 0)
        frame = nil
        frameImage = nil
        streamUnavailableReason = nil
        control = nil
        frameTask?.cancel()
        controlTask?.cancel()
        frameTask = nil
        controlTask = nil
        guard loadState == .live, isForeground, capabilities.previewFrames else { return }
        let generation = frameGeneration
        let epoch = targetEpoch
        let frames = service.frames(threadId: threadId, tabId: activeTabId)
        frameTask = Task { [weak self] in
            for await event in frames {
                guard let self, !Task.isCancelled else { return }
                self.apply(event, generation: generation)
            }
        }
        let controls = service.controlUpdates(threadId: threadId, tabId: activeTabId)
        controlTask = Task { [weak self] in
            for await state in controls {
                guard let self, !Task.isCancelled else { return }
                self.applyControl(state, epoch: epoch)
            }
        }
    }

    private func startTabUpdates() {
        tabsTask?.cancel()
        let updates = service.tabUpdates(threadId: threadId)
        tabsTask = Task { [weak self] in
            for await next in updates {
                guard let self, !Task.isCancelled else { return }
                self.applyTabs(next)
            }
        }
    }

    private func applyTabs(_ next: [RemoteBrowserTab]) {
        tabs = RemoteBrowserTabs.sorted(next)
        let resolved = RemoteBrowserTabs.resolveActive(tabs, selected: activeTabId)
        if resolved != activeTabId {
            activeTabId = resolved
            retarget()
        }
    }

    private func apply(_ event: RemoteBrowserFrameEvent, generation: Int) {
        guard generation == frameGeneration else { return }
        switch event {
        case let .frame(next):
            if let lastFrameSeq, next.seq <= lastFrameSeq {
                droppedStaleFrameCount += 1
                return
            }
            lastFrameSeq = next.seq
            frame = next
            frameImage = Self.decode(next.data)
            streamUnavailableReason = nil
        case let .unavailable(reason):
            frame = nil
            frameImage = nil
            streamUnavailableReason = RemoteBrowserUnavailableReason(wireReason: reason)
            interactionEpoch += 1
            log("picture unavailable: \(reason)")
        }
    }

    private func applyControl(_ state: RemoteBrowserControlState?, epoch: Int) {
        guard epoch == targetEpoch else { return }
        guard let state else {
            // Session closed: the host dropped every lease on this connection.
            pendingReleases.removeAll()
            activeLease = nil
            control = nil
            return
        }
        if state.controller == .you {
            activeLease = (epoch, state.tabId ?? activeTabId)
        } else {
            pendingReleases[Self.releaseKey(state.tabId ?? activeTabId)] = nil
            if activeLease?.epoch == epoch { activeLease = nil }
            if control?.controller == .you { interactionEpoch += 1 }
        }
        control = state
    }

    private func cancelStreams() {
        frameTask?.cancel()
        controlTask?.cancel()
        tabsTask?.cancel()
        frameTask = nil
        controlTask = nil
        tabsTask = nil
        targetEpoch += 1
        controlEpoch += 1
        frameGeneration += 1
        interactionEpoch += 1
        controlInFlight = false
        isControlBusy = false
        frame = nil
        frameImage = nil
        control = nil
        streamUnavailableReason = nil
    }

    private func log(_ entry: String) {
        diagnostics.append(RemoteBrowserRedactor.redact(entry))
        if diagnostics.count > Self.diagnosticsLimit {
            diagnostics.removeFirst(diagnostics.count - Self.diagnosticsLimit)
        }
    }

    private static func releaseKey(_ tabId: String?) -> String { tabId ?? "" }

    private static func isSessionClosed(_ error: any Error) -> Bool {
        (error as? RemoteBrowserServiceError)?.isSessionClosed ?? false
    }

    static func message(for error: any Error, fallback: String) -> String {
        if let serviceError = error as? RemoteBrowserServiceError {
            let message = serviceError.message.trimmingCharacters(in: .whitespacesAndNewlines)
            return message.isEmpty ? fallback : message
        }
        return fallback
    }

    static func decode(_ data: Data) -> CGImage? {
        guard !data.isEmpty, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
