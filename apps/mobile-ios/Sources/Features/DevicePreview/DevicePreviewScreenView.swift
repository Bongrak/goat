import SwiftUI
#if canImport(CoreMotion) && os(iOS)
import CoreMotion
import UIKit
#endif

/// Device live preview screen (RN DevicePreviewScreen, full-screen route). One floating control bar at the top
/// holds Close, the device name, Home and the options menu. Tapping the dimmed stream hides the bar so the device
/// can be used; the small bar left behind (or a shake) shows it again.
public struct DevicePreviewScreenView: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Bindable public var viewModel: DevicePreviewViewModel
    public let onClose: () -> Void

    public init(viewModel: DevicePreviewViewModel, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onClose = onClose
    }

    public static let barInset: CGFloat = 4

    public var body: some View {
        ZStack(alignment: .top) {
            palette.sheet.color.ignoresSafeArea()
            content
                .allowsHitTesting(!viewModel.liveAccessGate.viewOnly)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if viewModel.liveAccessGate.viewOnly { viewOnlyBanner }
                }
            controlsLayer
        }
        // RN previews only while the screen is focused and the app is in the foreground.
        .task(id: viewModel.threadId) { await viewModel.load() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await viewModel.load() }
            case .background: viewModel.stop()
            default: break
            }
        }
        .onChange(of: viewModel.shouldClose) { _, close in
            if close { onClose() }
        }
        .onDisappear { viewModel.stop() }
        .alert(
            viewModel.alert?.title ?? "",
            isPresented: Binding(get: { viewModel.alert != nil }, set: { if !$0 { viewModel.alert = nil } }),
            presenting: viewModel.alert
        ) { _ in
            Button("OK", role: .cancel) { viewModel.alert = nil }
        } message: { alert in
            Text(alert.message)
        }
        #if os(iOS)
        .statusBarHidden(true)
        .background(DevicePreviewShakeListener { viewModel.toggleControls() })
        #endif
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if viewModel.liveAccessGate.isBlocked {
            centered {
                Text(DeviceLiveAccessGate.offMessage)
                    .font(GoatTokens.Typography.caption)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .multilineTextAlignment(.center)
            }
        } else if case .failed(let message) = viewModel.loadState {
            centered {
                VStack(spacing: 16) {
                    Text(message)
                        .font(GoatTokens.Typography.caption)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                    GoatSecondaryButton("Retry") { Task { await viewModel.load() } }
                }
            }
        } else if viewModel.selectedPreview == nil {
            centered { ProgressView().tint(palette.icon.color) }
        } else {
            DevicePreviewStreamViewport(
                image: viewModel.displayedImage,
                status: viewModel.streamStatus,
                acceptsInput: viewModel.canControl && !viewModel.controlsVisible,
                deviceName: viewModel.selectedPreview?.name ?? "Device",
                stalledMessage: viewModel.stalledMessage,
                showsActionError: viewModel.actionError,
                onGesture: { start, end, duration, size in
                    viewModel.perform(gestureFrom: start, to: end, durationSeconds: duration, in: size)
                },
                onReconnect: { viewModel.reconnect() },
                onRetryStalled: { viewModel.retryStalled() }
            )
        }
    }

    private func centered<Content: View>(@ViewBuilder _ inner: () -> Content) -> some View {
        inner()
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var viewOnlyBanner: some View {
        Text(DeviceLiveAccessGate.viewOnlyMessage)
            .font(GoatTokens.Typography.caption)
            .foregroundStyle(palette.foregroundMuted.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(palette.card.color)
            .overlay(alignment: .top) {
                Rectangle().fill(palette.border.color).frame(height: GoatTokens.Layout.hairlineWidth)
            }
    }

    // MARK: Controls

    @ViewBuilder
    private var controlsLayer: some View {
        if viewModel.controlsVisible {
            ZStack(alignment: .top) {
                if viewModel.inputConnected {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { viewModel.hideControls() }
                        .accessibilityElement()
                        .accessibilityLabel("Hide device controls")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { viewModel.hideControls() }
                }
                controlBar
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
            }
            .transition(.opacity)
        } else {
            HStack(spacing: 4) {
                barButton("xmark", label: "Close device preview", isEnabled: true, action: onClose)
                barButton("chevron.down", label: "Show device controls", isEnabled: true) { viewModel.showControls() }
            }
            .padding(Self.barInset)
            .modifier(DevicePreviewFloatingBarStyle())
            .padding(.top, 12)
            .transition(.opacity)
        }
    }

    private var controlBar: some View {
        HStack(spacing: 4) {
            barButton("xmark", label: "Close device preview", isEnabled: true, action: onClose)
            Text(viewModel.selectedPreview?.name ?? "Devices")
                .font(GoatTokens.Typography.sectionTitle)
                .foregroundStyle(palette.foreground.color)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            barButton("house", label: "Home", isEnabled: viewModel.canControl) { viewModel.press(.home) }
            optionsMenu
        }
        .padding(Self.barInset)
        .modifier(DevicePreviewFloatingBarStyle())
    }

    /// 44 pt round control. Disabled keeps its place and draws in iconMuted (>= 3:1 on the bar in both palettes).
    private func barButton(_ symbol: String, label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: GoatTokens.Layout.headerIconSize - 1, weight: .medium))
                .foregroundStyle(isEnabled ? palette.icon.color : palette.iconMuted.color)
                .frame(width: GoatTokens.Layout.minTouchTarget, height: GoatTokens.Layout.minTouchTarget)
                .background(palette.groupedCard.color, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    private var optionsMenu: some View {
        Menu {
            if viewModel.previews.count > 1 {
                Section("Devices") {
                    ForEach(viewModel.previews) { device in
                        Button {
                            viewModel.select(device.key)
                        } label: {
                            if device.key == viewModel.selectedPreview?.key {
                                Label(device.name, systemImage: "checkmark")
                            } else {
                                Text(device.name)
                            }
                            if !device.description.isEmpty { Text(device.description) }
                        }
                    }
                }
            }
            ForEach(viewModel.snapshot?.retryableHosts ?? []) { host in
                Button("Retry \(host.label)", systemImage: "arrow.clockwise") {
                    Task { await viewModel.retry(host: host) }
                }
            }
            if viewModel.snapshot?.supportsToolInspection == true {
                Button("Check device tool versions", systemImage: "arrow.clockwise") {
                    Task { await viewModel.checkToolVersions() }
                }
            }
            Button("Device tool versions", systemImage: "info.circle") { viewModel.showToolVersions() }
            Button("Reload stream", systemImage: "arrow.clockwise") { viewModel.reconnect() }
                .disabled(viewModel.selectedPreview == nil || viewModel.isShuttingDown)
            if viewModel.selectedPreview?.capabilities.canBack == true {
                Button("Back", systemImage: "arrow.left") { viewModel.press(.back) }
                    .disabled(!viewModel.canControl)
            }
            Button("App switcher", systemImage: "square.on.square") { viewModel.press(.appSwitcher) }
                .disabled(!viewModel.canControl)
            if viewModel.selectedPreview?.capabilities.canRotate == true {
                Button("Rotate device", systemImage: "arrow.clockwise") { viewModel.press(.rotate) }
                    .disabled(!viewModel.canControl)
            }
            if viewModel.selectedPreview?.capabilities.canShutdown == true {
                Button(viewModel.isShuttingDown ? "Shutting down…" : "Shut down device", systemImage: "power") {
                    Task { await viewModel.shutDownDevice() }
                }
                .disabled(!viewModel.canShutDown)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: GoatTokens.Layout.headerIconSize, weight: .medium))
                .foregroundStyle(palette.icon.color)
                .frame(width: GoatTokens.Layout.minTouchTarget, height: GoatTokens.Layout.minTouchTarget)
                .background(palette.groupedCard.color, in: Circle())
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("Device options")
    }
}

/// The one floating surface of the screen, like RN GlassSurface (DevicePreviewRouteScreen.tsx): native Liquid Glass
/// on iOS 26 and later; elsewhere (older iOS, macOS SwiftPM) frosted material with a 0.5 pt specular rim and the
/// RN floating shadow (radius 16, y 8), so it never reads as a flat opaque slab.
struct DevicePreviewFloatingBarStyle: ViewModifier {
    @Environment(\.goatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.devicePreviewPrefersFrostedBar) private var prefersFrosted

    init() {}

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *), !prefersFrosted {
            GlassEffectContainer {
                // Tinted toward the card surface so the token ink keeps its contrast over any device picture.
                content.glassEffect(.regular.tint(palette.card.color.opacity(0.55)).interactive(), in: Capsule())
            }
        } else {
            frosted(content)
        }
        #else
        frosted(content)
        #endif
    }

    private func frosted(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        Color.white.opacity(colorScheme == .dark ? 0.16 : 0.55),
                        lineWidth: GoatTokens.Layout.hairlineWidth
                    )
            )
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.12), radius: 16, x: 0, y: 8)
    }
}

private struct DevicePreviewPrefersFrostedBarKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Draws the floating bar with the frosted fallback even where Liquid Glass exists. Only headless snapshot
    /// rendering sets it, because CALayer rendering cannot draw Liquid Glass.
    var devicePreviewPrefersFrostedBar: Bool {
        get { self[DevicePreviewPrefersFrostedBarKey.self] }
        set { self[DevicePreviewPrefersFrostedBarKey.self] = newValue }
    }
}

#if canImport(CoreMotion) && os(iOS)
/// Feeds the accelerometer into DeviceShakeDetector (RN expo-sensors at 50 ms) and plays a selection haptic on
/// each shake.
@MainActor
final class DevicePreviewShakeMonitor {
    private let motion = CMMotionManager()
    private let feedback = UISelectionFeedbackGenerator()
    private var detector = DeviceShakeDetector()
    var onShake: (@MainActor () -> Void)?

    func start() {
        guard motion.isAccelerometerAvailable, !motion.isAccelerometerActive else { return }
        detector = DeviceShakeDetector()
        motion.accelerometerUpdateInterval = 0.05
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            let x = data.acceleration.x
            let y = data.acceleration.y
            let z = data.acceleration.z
            let timestampMs = data.timestamp * 1_000
            MainActor.assumeIsolated { self?.ingest(x: x, y: y, z: z, timestampMs: timestampMs) }
        }
    }

    func stop() {
        motion.stopAccelerometerUpdates()
    }

    private func ingest(x: Double, y: Double, z: Double, timestampMs: Double) {
        guard detector.isShake(x: x, y: y, z: z, timestampMs: timestampMs) else { return }
        feedback.selectionChanged()
        onShake?()
    }
}

/// Listens for shakes while the screen is shown and the app is active.
struct DevicePreviewShakeListener: View {
    let onShake: @MainActor () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var monitor = DevicePreviewShakeMonitor()

    init(onShake: @escaping @MainActor () -> Void) {
        self.onShake = onShake
    }

    var body: some View {
        Color.clear
            .onAppear {
                monitor.onShake = onShake
                monitor.start()
            }
            .onDisappear { monitor.stop() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { monitor.start() } else { monitor.stop() }
            }
    }
}
#endif
