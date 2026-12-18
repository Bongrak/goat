import Foundation
import SwiftUI

/// Canonical routes owned by M4-C so `M3-INT` can plug all 5 surfaces into shell navigation in 5 lines.
public enum M4CRoute: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case settings
    case machines
    case fleetControl = "fleet"
    case notifications
    case diagnostics

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .settings: return "Settings"
        case .machines: return "Machines & Connections"
        case .fleetControl: return "Bot & Fleet Control"
        case .notifications: return "Notifications"
        case .diagnostics: return "Diagnostics"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .settings: return "gearshape"
        case .machines: return "desktopcomputer"
        case .fleetControl: return "cpu"
        case .notifications: return "bell.badge"
        case .diagnostics: return "stethoscope"
        }
    }

    public var canonicalPath: String {
        "/m4c/\(rawValue)"
    }
}

/// Optional explicit stable identity protocol for value-type services or authorizers
/// (especially closure-backed configurations) mounted inside `M4CServiceContainer`.
public protocol M4CRouteIdentityProviding: Sendable {
    var m4cRouteIdentity: String { get }
}

/// Aggregated service container passed into `M4CScreenFactory` with fail-closed cutover helper.
public struct M4CServiceContainer: Sendable {
    public let settings: any SettingsServiceProtocol
    public let machines: any MachinesServiceProtocol
    public let fleetControl: any FleetControlServiceProtocol
    public let notifications: any NotificationsServiceProtocol
    public let diagnostics: any DiagnosticsServiceProtocol
    public let biometricAuthorizer: any BiometricApprovalAuthorizer
    public let identity: GoatAppIdentity
    public let configurationID: String?
    private let instanceNonce: UUID

    /// Original 7-parameter M3-INT initializer preserved verbatim for 100% source & function-reference compatibility.
    public init(
        settings: any SettingsServiceProtocol,
        machines: any MachinesServiceProtocol,
        fleetControl: any FleetControlServiceProtocol,
        notifications: any NotificationsServiceProtocol,
        diagnostics: any DiagnosticsServiceProtocol,
        biometricAuthorizer: any BiometricApprovalAuthorizer = FailClosedBiometricAuthorizer(),
        identity: GoatAppIdentity = .preview
    ) {
        self.init(
            settings: settings,
            machines: machines,
            fleetControl: fleetControl,
            notifications: notifications,
            diagnostics: diagnostics,
            biometricAuthorizer: biometricAuthorizer,
            identity: identity,
            configurationID: nil
        )
    }

    /// Extended initializer accepting an explicit stable `configurationID` for route state invalidation.
    public init(
        settings: any SettingsServiceProtocol,
        machines: any MachinesServiceProtocol,
        fleetControl: any FleetControlServiceProtocol,
        notifications: any NotificationsServiceProtocol,
        diagnostics: any DiagnosticsServiceProtocol,
        biometricAuthorizer: any BiometricApprovalAuthorizer = FailClosedBiometricAuthorizer(),
        identity: GoatAppIdentity = .preview,
        configurationID: String?
    ) {
        self.settings = settings
        self.machines = machines
        self.fleetControl = fleetControl
        self.notifications = notifications
        self.diagnostics = diagnostics
        self.biometricAuthorizer = biometricAuthorizer
        self.identity = identity
        self.configurationID = configurationID
        self.instanceNonce = UUID()
    }

    /// Honest fail-closed default before M1-INT UniFFI native bindings are linked.
    public static func unconfigured(identity: GoatAppIdentity = .current()) -> M4CServiceContainer {
        M4CServiceContainer(
            settings: UnconfiguredSettingsService(),
            machines: UnconfiguredMachinesService(),
            fleetControl: UnconfiguredFleetControlService(),
            notifications: UnconfiguredNotificationsService(),
            diagnostics: UnconfiguredDiagnosticsService(),
            biometricAuthorizer: FailClosedBiometricAuthorizer(),
            identity: identity
        )
    }

    /// Deterministic stateful preview container for interactive shell previews and QA.
    public static func preview(
        identity: GoatAppIdentity = .preview,
        biometricAuthorizer: any BiometricApprovalAuthorizer = FailClosedBiometricAuthorizer()
    ) -> M4CServiceContainer {
        M4CServiceContainer(
            settings: PreviewSettingsService(),
            machines: PreviewMachinesService(),
            fleetControl: PreviewFleetControlService(),
            notifications: PreviewNotificationsService(),
            diagnostics: PreviewDiagnosticsService(),
            biometricAuthorizer: biometricAuthorizer,
            identity: identity
        )
    }

    /// Wraps every M4-C service behind `BootstrapCutoverGate` so no surface can bypass cutover.
    public func cutoverGated(using gate: BootstrapCutoverGate) -> M4CServiceContainer {
        M4CServiceContainer(
            settings: CutoverGatedSettingsService(underlying: settings, cutoverGate: gate),
            machines: CutoverGatedMachinesService(underlying: machines, cutoverGate: gate),
            fleetControl: CutoverGatedFleetControlService(underlying: fleetControl, cutoverGate: gate),
            notifications: CutoverGatedNotificationsService(underlying: notifications, cutoverGate: gate),
            diagnostics: CutoverGatedDiagnosticsService(underlying: diagnostics, cutoverGate: gate),
            biometricAuthorizer: biometricAuthorizer,
            identity: identity,
            configurationID: configurationID
        )
    }

    /// Deterministic identity key for a route's backing services and full app identity.
    /// Stable across SwiftUI body re-renders when identical instances/configurations are passed,
    /// yet changes whenever any service, authorizer configuration, or identity field is swapped
    /// (preventing stale `@State` ViewModels).
    internal func serviceIdentityKey(for route: M4CRoute) -> M4CRouteServiceIdentityKey {
        let identityFingerprint = [
            identity.bundleIdentifier,
            identity.displayName,
            identity.urlScheme,
            identity.keychainAccessGroup,
            identity.appGroupIdentifier,
            identity.penChannel.rawValue,
            configurationID ?? "",
        ].joined(separator: "|")
        switch route {
        case .settings:
            return M4CRouteServiceIdentityKey(
                route: route,
                primaryService: M4CServiceInstanceFingerprint(settings, fallbackNonce: instanceNonce),
                secondaryService: M4CServiceInstanceFingerprint(biometricAuthorizer, fallbackNonce: instanceNonce),
                identityFingerprint: identityFingerprint
            )
        case .machines:
            return M4CRouteServiceIdentityKey(
                route: route,
                primaryService: M4CServiceInstanceFingerprint(machines, fallbackNonce: instanceNonce),
                secondaryService: nil,
                identityFingerprint: identityFingerprint
            )
        case .fleetControl:
            return M4CRouteServiceIdentityKey(
                route: route,
                primaryService: M4CServiceInstanceFingerprint(fleetControl, fallbackNonce: instanceNonce),
                secondaryService: nil,
                identityFingerprint: identityFingerprint
            )
        case .notifications:
            return M4CRouteServiceIdentityKey(
                route: route,
                primaryService: M4CServiceInstanceFingerprint(notifications, fallbackNonce: instanceNonce),
                secondaryService: nil,
                identityFingerprint: identityFingerprint
            )
        case .diagnostics:
            return M4CRouteServiceIdentityKey(
                route: route,
                primaryService: M4CServiceInstanceFingerprint(diagnostics, fallbackNonce: instanceNonce),
                secondaryService: nil,
                identityFingerprint: identityFingerprint
            )
        }
    }
}

internal struct M4CServiceInstanceFingerprint: Hashable, Sendable {
    let typeName: String
    let structuralToken: String

    init(_ value: Any, fallbackNonce: UUID) {
        self.typeName = String(reflecting: type(of: value))
        self.structuralToken = Self.computeToken(value, fallbackNonce: fallbackNonce, depth: 0)
    }

    private static func computeToken(_ value: Any, fallbackNonce: UUID, depth: Int) -> String {
        guard depth < 8 else {
            return "depth:\(fallbackNonce.uuidString)"
        }
        if let explicit = value as? any M4CRouteIdentityProviding {
            return "explicit:\(String(reflecting: type(of: value)))=\(explicit.m4cRouteIdentity)"
        }
        let runtimeType = type(of: value)
        if runtimeType is AnyClass {
            return "ref:\(String(reflecting: runtimeType)):\(ObjectIdentifier(value as AnyObject))"
        }
        let typeDescription = String(describing: runtimeType)
        if typeDescription.contains("->") {
            return "closure:\(typeDescription):\(fallbackNonce.uuidString)"
        }
        let mirror = Mirror(reflecting: value)
        if mirror.children.isEmpty {
            return "leaf:\(String(reflecting: runtimeType))=\(String(reflecting: value))"
        }
        let childTokens = mirror.children.enumerated().map { index, child in
            let label = child.label ?? "_\(index)"
            return "\(label)=\(computeToken(child.value, fallbackNonce: fallbackNonce, depth: depth + 1))"
        }
        return "struct:\(String(reflecting: runtimeType))(\(childTokens.joined(separator: ",")))"
    }
}

internal struct M4CRouteServiceIdentityKey: Hashable, Sendable {
    let route: M4CRoute
    let primaryService: M4CServiceInstanceFingerprint
    let secondaryService: M4CServiceInstanceFingerprint?
    let identityFingerprint: String
}

/// Strict fail-closed route metadata and URI resolver for all M4-C screens.
public enum M4CRouteRegistry {
    public static let allRoutes: [M4CRoute] = M4CRoute.allCases

    private static let allowedSchemes: Set<String> = [
        "goat2",
        "goat2-native",
        "goat2-native-dev",
    ]

    /// Parses a clean GOAT URI (`goat2://settings`) or canonical `/m4c/<route>` path.
    /// Rejects userinfo, ports, non-empty paths, traversal, percent encoding, query, and fragments.
    public static func resolve(uriOrPath raw: String) -> M4CRoute? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("%"),
              !trimmed.contains("\\"),
              !trimmed.contains("?"),
              !trimmed.contains("#"),
              trimmed.unicodeScalars.allSatisfy({ $0.value > 0x20 && $0.value < 0x7F }) else {
            return nil
        }

        if trimmed.hasPrefix("/m4c/") {
            let parts = trimmed.split(separator: "/").map(String.init)
            guard parts.count == 2, parts[0] == "m4c" else { return nil }
            return route(forSlug: parts[1].lowercased())
        }

        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              allowedSchemes.contains(scheme),
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.query == nil,
              components.fragment == nil,
              components.percentEncodedPath.isEmpty || components.percentEncodedPath == "/",
              let host = components.host?.lowercased() else {
            return nil
        }
        return route(forSlug: host)
    }

    private static func route(forSlug slug: String) -> M4CRoute? {
        switch slug {
        case "settings":
            return .settings
        case "machines", "connections":
            return .machines
        case "fleet", "fleet-control", "bots-control":
            return .fleetControl
        case "notifications", "alerts":
            return .notifications
        case "diagnostics", "health":
            return .diagnostics
        default:
            return nil
        }
    }
}

/// Callbacks supplied by the host shell (`M3-INT`) when mounting M4-C screens.
public struct M4CScreenCallbacks: Sendable {
    public let onNavigateBack: (@MainActor @Sendable () -> Void)?
    public let onAppearanceApplied: (@MainActor @Sendable (AppearancePreference) -> Void)?
    public let onPairNewMachine: (@MainActor @Sendable () -> Void)?
    public let onOpenDeepLink: (@MainActor @Sendable (NotificationDeepLinkTarget) -> Void)?
    public let onExportReady: (@MainActor @Sendable (RedactedDiagnosticsExport) -> Void)?

    public init(
        onNavigateBack: (@MainActor @Sendable () -> Void)? = nil,
        onAppearanceApplied: (@MainActor @Sendable (AppearancePreference) -> Void)? = nil,
        onPairNewMachine: (@MainActor @Sendable () -> Void)? = nil,
        onOpenDeepLink: (@MainActor @Sendable (NotificationDeepLinkTarget) -> Void)? = nil,
        onExportReady: (@MainActor @Sendable (RedactedDiagnosticsExport) -> Void)? = nil
    ) {
        self.onNavigateBack = onNavigateBack
        self.onAppearanceApplied = onAppearanceApplied
        self.onPairNewMachine = onPairNewMachine
        self.onOpenDeepLink = onOpenDeepLink
        self.onExportReady = onExportReady
    }
}

/// 5-line entry seam factory instantiating state-retaining SwiftUI route containers for any `M4CRoute`.
@MainActor
public struct M4CScreenFactory {
    public let services: M4CServiceContainer
    public let callbacks: M4CScreenCallbacks

    public init(
        services: M4CServiceContainer,
        callbacks: M4CScreenCallbacks = M4CScreenCallbacks()
    ) {
        self.services = services
        self.callbacks = callbacks
    }

    @ViewBuilder
    public func makeView(for route: M4CRoute) -> some View {
        let identityKey = services.serviceIdentityKey(for: route)
        switch route {
        case .settings:
            M4CSettingsRouteContainer(services: services, callbacks: callbacks)
                .id(identityKey)
        case .machines:
            M4CMachinesRouteContainer(services: services, callbacks: callbacks)
                .id(identityKey)
        case .fleetControl:
            M4CFleetRouteContainer(services: services, callbacks: callbacks)
                .id(identityKey)
        case .notifications:
            M4CNotificationsRouteContainer(services: services, callbacks: callbacks)
                .id(identityKey)
        case .diagnostics:
            M4CDiagnosticsRouteContainer(services: services, callbacks: callbacks)
                .id(identityKey)
        }
    }
}

private struct M4CSettingsRouteContainer: View {
    @State private var viewModel: SettingsViewModel
    let callbacks: M4CScreenCallbacks

    init(services: M4CServiceContainer, callbacks: M4CScreenCallbacks) {
        _viewModel = State(
            initialValue: SettingsViewModel(
                service: services.settings,
                biometricAuthorizer: services.biometricAuthorizer
            )
        )
        self.callbacks = callbacks
    }

    var body: some View {
        SettingsScreenView(
            viewModel: viewModel,
            onNavigateBack: callbacks.onNavigateBack,
            onAppearanceApplied: callbacks.onAppearanceApplied
        )
    }
}

private struct M4CMachinesRouteContainer: View {
    @State private var viewModel: MachinesViewModel
    let callbacks: M4CScreenCallbacks

    init(services: M4CServiceContainer, callbacks: M4CScreenCallbacks) {
        _viewModel = State(initialValue: MachinesViewModel(service: services.machines))
        self.callbacks = callbacks
    }

    var body: some View {
        MachinesScreenView(
            viewModel: viewModel,
            onNavigateBack: callbacks.onNavigateBack,
            onPairNewMachine: callbacks.onPairNewMachine
        )
    }
}

private struct M4CFleetRouteContainer: View {
    @State private var viewModel: FleetControlViewModel
    let callbacks: M4CScreenCallbacks

    init(services: M4CServiceContainer, callbacks: M4CScreenCallbacks) {
        _viewModel = State(initialValue: FleetControlViewModel(service: services.fleetControl))
        self.callbacks = callbacks
    }

    var body: some View {
        FleetControlScreenView(
            viewModel: viewModel,
            onNavigateBack: callbacks.onNavigateBack
        )
    }
}

private struct M4CNotificationsRouteContainer: View {
    @State private var viewModel: NotificationsViewModel
    let callbacks: M4CScreenCallbacks

    init(services: M4CServiceContainer, callbacks: M4CScreenCallbacks) {
        _viewModel = State(initialValue: NotificationsViewModel(service: services.notifications))
        self.callbacks = callbacks
    }

    var body: some View {
        NotificationsScreenView(
            viewModel: viewModel,
            onNavigateBack: callbacks.onNavigateBack,
            onOpenDeepLink: callbacks.onOpenDeepLink
        )
    }
}

private struct M4CDiagnosticsRouteContainer: View {
    @State private var viewModel: DiagnosticsViewModel
    let callbacks: M4CScreenCallbacks

    init(services: M4CServiceContainer, callbacks: M4CScreenCallbacks) {
        _viewModel = State(
            initialValue: DiagnosticsViewModel(
                service: services.diagnostics,
                identity: services.identity
            )
        )
        self.callbacks = callbacks
    }

    var body: some View {
        DiagnosticsScreenView(
            viewModel: viewModel,
            onNavigateBack: callbacks.onNavigateBack,
            onExportReady: callbacks.onExportReady
        )
    }
}
