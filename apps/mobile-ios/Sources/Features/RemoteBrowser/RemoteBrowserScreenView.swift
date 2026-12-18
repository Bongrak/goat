import SwiftUI

/// Native port of the GOAT 2 live browser screen (Goat2LiveViewScreen in BrowserPreviewRouteScreen.tsx):
/// header with Tabs and Close, the "You are controlling" strip, the live picture or its status, and the
/// bottom dock with the address field, notices, Back / Forward / Reload, Stop browser control, Take or
/// Release control and the text row.
public struct RemoteBrowserScreenView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Bindable private var viewModel: RemoteBrowserViewModel
    private let onClose: (() -> Void)?
    private let managesLifecycle: Bool

    @State private var isEditingAddress = false
    @State private var isEditingText = false
    @FocusState private var addressFocused: Bool
    @FocusState private var textFocused: Bool

    public init(viewModel: RemoteBrowserViewModel, onClose: (() -> Void)? = nil, managesLifecycle: Bool = true) {
        self.viewModel = viewModel
        self.onClose = onClose
        self.managesLifecycle = managesLifecycle
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            if viewModel.hasControlLease {
                controllingStrip
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            dock
        }
        .background(palette.sheet.color)
        .task {
            if managesLifecycle, viewModel.loadState == .idle { await viewModel.load() }
        }
        .onDisappear {
            if managesLifecycle { viewModel.teardown() }
        }
        .onChange(of: scenePhase) { _, phase in
            if managesLifecycle { viewModel.setForeground(phase == .active) }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 4) {
            Text("Browser")
                .font(GoatTokens.Typography.headerTitle)
                .foregroundStyle(palette.foreground.color)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if viewModel.showsTabMenu {
                tabsMenu
            }
            if let onClose {
                iconButton("xmark", label: "Close browser", isEnabled: true, action: onClose)
            }
        }
        .padding(.leading, GoatTokens.Layout.screenHorizontalPadding)
        .padding(.trailing, 6)
        .frame(height: GoatTokens.Layout.workspaceHeaderHeight)
    }

    private var tabsMenu: some View {
        Menu {
            Picker("Tabs", selection: Binding<String?>(
                get: { viewModel.activeTabId },
                set: { next in if let next { viewModel.selectTab(next) } }
            )) {
                ForEach(Array(viewModel.tabs.enumerated()), id: \.element.id) { index, tab in
                    Text(viewModel.tabLabel(at: index)).tag(Optional(tab.id))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "square.on.square")
                .font(.system(size: GoatTokens.Layout.headerIconSize, weight: .regular))
                .foregroundStyle(palette.icon.color)
                .goatMinTouchTarget()
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel("Tabs")
    }

    private var controllingStrip: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "cursorarrow")
                    .font(.system(size: 12, weight: .semibold))
                Text("You are controlling")
                    .font(GoatTokens.Typography.badge)
            }
            .foregroundStyle(palette.foreground.color)
            Spacer(minLength: 8)
            Text("Tap Release control when done.")
                .font(.system(size: 12))
                .foregroundStyle(palette.foregroundMuted.color)
                .lineLimit(1)
        }
        .padding(.horizontal, GoatTokens.Layout.screenHorizontalPadding)
        .padding(.vertical, 8)
        .background(palette.recessedTray.color)
        .accessibilityElement(children: .combine)
    }

    // MARK: Picture

    @ViewBuilder
    private var content: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            ProgressView()
                .tint(palette.icon.color)
                .accessibilityLabel("Loading browser")
        case let .failed(message):
            statusView(symbol: "exclamationmark.triangle", message: message, offersReconnect: true)
        case .live:
            if let frame = viewModel.frame, viewModel.unavailableReason == nil {
                RemoteBrowserViewportView(
                    image: viewModel.frameImage,
                    frameWidth: frame.width,
                    frameHeight: frame.height,
                    agentCursor: viewModel.agentCursor,
                    isInteractive: viewModel.hasControlLease,
                    interactionEpoch: viewModel.interactionEpoch,
                    onIntent: { intent, size in viewModel.handle(intent, containerSize: size) }
                )
                .aspectRatio(frame.height > 0 ? CGFloat(frame.width) / CGFloat(frame.height) : 16 / 10, contentMode: .fit)
                .goatCardStyle(palette, radius: 12)
            } else if let reason = viewModel.unavailableReason {
                statusView(symbol: reason.symbolName, message: reason.message, offersReconnect: reason.offersReconnect)
            } else {
                ProgressView()
                    .tint(palette.icon.color)
                    .accessibilityLabel("Loading browser")
            }
        }
    }

    private func statusView(symbol: String, message: String, offersReconnect: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(palette.iconMuted.color)
                .accessibilityHidden(true)
            Text(message)
                .font(GoatTokens.Typography.caption)
                .foregroundStyle(palette.foregroundMuted.color)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            if offersReconnect {
                GoatSecondaryButton("Reconnect") {
                    Task { await viewModel.retry() }
                }
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 24)
    }

    // MARK: Dock

    private var dock: some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.showsAddressBar {
                addressBar
            }
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.danger.color)
                    .accessibilityAddTraits(.isStaticText)
            }
            ForEach(notices, id: \.self) { notice in
                Text(notice)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // RN flex-wrap row: history on the left, Stop and Take/Release on the right, wrapping to a
            // second line when the phone is too narrow for both groups.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    historyButtons
                    Spacer(minLength: 0)
                    controlButtons
                }
                VStack(alignment: .leading, spacing: 6) {
                    historyButtons
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        controlButtons
                    }
                }
            }
            if viewModel.hasControlLease {
                textRow
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(palette.card.color)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.border.color)
                .frame(height: GoatTokens.Layout.hairlineWidth)
        }
    }

    private var historyButtons: some View {
        HStack(spacing: 2) {
            iconButton("chevron.left", label: "Back", isEnabled: viewModel.hasControlLease) { viewModel.goBack() }
            iconButton("chevron.right", label: "Forward", isEnabled: viewModel.hasControlLease) { viewModel.goForward() }
            iconButton("arrow.clockwise", label: "Reload page", isEnabled: viewModel.hasControlLease) { viewModel.reload() }
        }
    }

    private var controlButtons: some View {
        HStack(spacing: 8) {
            if viewModel.showsStop {
                GoatSecondaryButton(
                    viewModel.isStopping ? "Stopping..." : "Stop browser control",
                    systemImage: "stop.fill",
                    isDestructive: true,
                    isDisabled: viewModel.isStopping
                ) {
                    Task { await viewModel.emergencyStop() }
                }
                .fixedSize()
            }
            if viewModel.isInControl {
                GoatSecondaryButton(
                    "Release control",
                    isDisabled: viewModel.isControlBusy || viewModel.isStopping
                ) {
                    Task { await viewModel.releaseControl() }
                }
                .fixedSize()
            } else if viewModel.unavailableReason != .liveAccessViewOnly {
                GoatSecondaryButton("Take control", isDisabled: !viewModel.canTakeControl) {
                    Task { await viewModel.takeControl() }
                }
                .fixedSize()
            }
        }
    }

    private var notices: [String] {
        [viewModel.statusNotice, viewModel.stopDisclosure, viewModel.browserStoppedNotice].compactMap { $0 }
    }

    private var addressBar: some View {
        let enabled = viewModel.hasControlLease && !viewModel.isNavigating
        let canSubmit = enabled && !viewModel.addressDraft.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Group {
                    if isEditingAddress, enabled {
                        TextField("Enter a URL", text: $viewModel.addressDraft)
                            .textFieldStyle(.plain)
                            .font(GoatTokens.Typography.body)
                            .foregroundStyle(palette.foreground.color)
                            .autocorrectionDisabled()
                            .focused($addressFocused)
                            .onSubmit { submitAddress() }
                            .goatURLFieldTraits()
                            .accessibilityLabel("Address")
                    } else {
                        Button {
                            isEditingAddress = true
                            addressFocused = true
                        } label: {
                            Text(viewModel.addressDraft.isEmpty ? "Enter a URL" : viewModel.addressDraft)
                                .font(GoatTokens.Typography.body)
                                .foregroundStyle(
                                    viewModel.addressDraft.isEmpty ? palette.foregroundMuted.color : palette.foreground.color
                                )
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!enabled)
                        .accessibilityLabel("Address")
                        .accessibilityValue(viewModel.addressDraft)
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                .background(palette.groupedCard.color)
                .clipShape(Capsule())
                .opacity(enabled ? 1 : 0.45)

                if viewModel.isNavigating {
                    ProgressView()
                        .tint(palette.icon.color)
                        .frame(minWidth: 56, minHeight: GoatTokens.Layout.minTouchTarget)
                } else {
                    GoatSecondaryButton("Go", isDisabled: !canSubmit) { submitAddress() }
                        .fixedSize()
                }
            }
            if let addressError = viewModel.addressError {
                Text(addressError)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.danger.color)
                    .padding(.horizontal, 16)
            }
        }
        .onChange(of: addressFocused) { _, focused in
            if !focused { isEditingAddress = false }
        }
        .onChange(of: viewModel.hasControlLease) { _, inControl in
            if !inControl {
                addressFocused = false
                isEditingAddress = false
            }
        }
    }

    private var textRow: some View {
        HStack(spacing: 8) {
            Group {
                if isEditingText {
                    TextField("Type into the browser...", text: $viewModel.textDraft)
                        .textFieldStyle(.plain)
                        .font(GoatTokens.Typography.body)
                        .foregroundStyle(palette.foreground.color)
                        .autocorrectionDisabled()
                        .goatPlainTextFieldTraits()
                        .focused($textFocused)
                        .onSubmit { viewModel.sendText() }
                } else {
                    Button {
                        isEditingText = true
                        textFocused = true
                    } label: {
                        Text(viewModel.textDraft.isEmpty ? "Type into the browser..." : viewModel.textDraft)
                            .font(GoatTokens.Typography.body)
                            .foregroundStyle(
                                viewModel.textDraft.isEmpty ? palette.foregroundMuted.color : palette.foreground.color
                            )
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            .background(palette.groupedCard.color)
            .clipShape(Capsule())
            GoatSecondaryButton("Send", isDisabled: viewModel.textDraft.isEmpty) { viewModel.sendText() }
                .fixedSize()
        }
        .onChange(of: textFocused) { _, focused in
            if !focused { isEditingText = false }
        }
    }

    private func submitAddress() {
        Task {
            await viewModel.navigate()
            if viewModel.addressError == nil { addressFocused = false }
        }
    }

    private func iconButton(
        _ symbol: String,
        label: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(palette.icon.color)
                .goatMinTouchTarget()
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

private extension View {
    /// URL keyboard with no auto-capitalization and Go as the return key.
    @ViewBuilder
    func goatURLFieldTraits() -> some View {
        #if os(iOS)
        self
            .textInputAutocapitalization(.never)
            .keyboardType(.URL)
            .textContentType(.URL)
            .submitLabel(.go)
        #else
        self
        #endif
    }

    /// No auto-capitalization and Send as the return key.
    @ViewBuilder
    func goatPlainTextFieldTraits() -> some View {
        #if os(iOS)
        self
            .textInputAutocapitalization(.never)
            .submitLabel(.send)
        #else
        self
        #endif
    }
}
