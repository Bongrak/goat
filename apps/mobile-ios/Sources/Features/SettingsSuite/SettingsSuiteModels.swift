import Foundation
import SwiftUI

// MARK: - Route Taxonomy & Search Index (1:1 RN Settings Parity)

/// Top-level hub section categories matching shipping RN `SettingsRouteScreen`
/// and `DESIGN.md` §6 taxonomy.
public enum SettingsSuiteSectionKind: String, CaseIterable, Identifiable, Sendable, Hashable {
    case accountAndGeneral
    case agentsAndIntegrations
    case machinesAndSystem

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .accountAndGeneral:
            return "Account & General"
        case .agentsAndIntegrations:
            return "Agents & Integrations"
        case .machinesAndSystem:
            return "Machines & System"
        }
    }
}

/// Every settings destination in the RN-parity Settings Suite.
public enum SettingsSuiteRoute: String, CaseIterable, Identifiable, Sendable, Hashable {
    // Account & General
    case account
    case accountDelete
    case appearance
    case language
    case navigationAndGrouping
    case keyboardAndVoice
    case decisionInboxAndFollowUps

    // Agents & Integrations
    case providerAccounts
    case goatBot
    case channels
    case connectors
    case scheduledTasks
    case memoryV2

    // Machines & System
    case environments
    case serverControls
    case clientStorage
    case aboutAndLegal

    public var id: String { rawValue }

    public var section: SettingsSuiteSectionKind {
        switch self {
        case .account, .accountDelete, .appearance, .language,
             .navigationAndGrouping, .keyboardAndVoice, .decisionInboxAndFollowUps:
            return .accountAndGeneral
        case .providerAccounts, .goatBot, .channels, .connectors, .scheduledTasks, .memoryV2:
            return .agentsAndIntegrations
        case .environments, .serverControls, .clientStorage, .aboutAndLegal:
            return .machinesAndSystem
        }
    }

    /// Hub routes shown directly in the root list (`accountDelete` is pushed from `account`,
    /// though still discoverable directly via search).
    public var isPrimaryHubRoute: Bool {
        self != .accountDelete
    }

    public var title: String {
        switch self {
        case .account: return "Account"
        case .accountDelete: return "Delete Account"
        case .appearance: return "Appearance"
        case .language: return "Language"
        case .navigationAndGrouping: return "Navigation & Grouping"
        case .keyboardAndVoice: return "Keyboard & Voice"
        case .decisionInboxAndFollowUps: return "Decision Inbox & Follow-ups"
        case .providerAccounts: return "Providers"
        case .goatBot: return "GOAT Bot"
        case .channels: return "Channels"
        case .connectors: return "Connectors"
        case .scheduledTasks: return "Scheduled Tasks"
        case .memoryV2: return "Memory"
        case .environments: return "Hosts & Devices"
        case .serverControls: return "Server Controls"
        case .clientStorage: return "Client Storage"
        case .aboutAndLegal: return "About & Legal"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .account: return "person.crop.circle"
        case .accountDelete: return "person.crop.circle.badge.xmark"
        case .appearance: return "paintbrush"
        case .language: return "globe"
        case .navigationAndGrouping: return "line.3.horizontal"
        case .keyboardAndVoice: return "keyboard"
        case .decisionInboxAndFollowUps: return "questionmark.bubble"
        case .providerAccounts: return "key.horizontal"
        case .goatBot: return "text.bubble"
        case .channels: return "bubble.left.and.bubble.right"
        case .connectors: return "square.grid.2x2"
        case .scheduledTasks: return "clock"
        case .memoryV2: return "book"
        case .environments: return "desktopcomputer"
        case .serverControls: return "slider.horizontal.3"
        case .clientStorage: return "internaldrive"
        case .aboutAndLegal: return "info.circle"
        }
    }

    /// RN `SETTINGS_SEARCH_TERMS` parity keywords for deterministic search matching.
    public var searchKeywords: [String] {
        switch self {
        case .account:
            return [
                "profile", "active sessions", "web sessions", "sign out", "login",
                "delete account", "unbind", "mesh", "early access", "relay",
            ]
        case .accountDelete:
            return [
                "delete account", "erase", "remove account", "danger zone", "permanent",
                "close account", "unbind mesh",
            ]
        case .appearance:
            return [
                "theme", "dark mode", "light mode", "system", "palette", "colors",
                "stock", "goat chat", "grove", "ocean", "ember", "iris",
                "font size", "text size", "code", "terminal",
            ]
        case .language:
            return [
                "locale", "translation", "deutsch", "english", "espanol", "francais",
                "japanese", "korean", "portuguese", "russian", "chinese",
                "한국어", "日本語", "中文", "русский",
            ]
        case .navigationAndGrouping:
            return [
                "tabs", "tab order", "reorder", "hide tabs", "project grouping",
                "group projects", "organization", "sidebar", "folder", "repository",
            ]
        case .keyboardAndVoice:
            return [
                "return key", "send message", "new line", "hardware keyboard",
                "prompt suggestions", "microphone", "voice", "dictation", "audio input", "bluetooth",
            ]
        case .decisionInboxAndFollowUps:
            return [
                "decisions", "questions", "approvals", "notifications", "privacy",
                "follow-up", "queue", "steer", "auto-settle", "tool calls", "work log",
            ]
        case .providerAccounts:
            return [
                "provider accounts", "providers",
                "codex", "claude", "cursor", "grok", "antigravity", "opencode", "pi",
                "backup models", "fallback", "auth", "sign in", "openai", "anthropic", "google", "xai",
            ]
        case .goatBot:
            return [
                "bot", "home", "proactive", "check-ins", "alerts", "reset bot memory",
            ]
        case .channels:
            return [
                "slack", "discord", "telegram", "messaging", "oauth", "socket mode",
                "workspace", "server", "bot token",
            ]
        case .connectors:
            return [
                "connectors", "approvals", "mcp", "gmail", "google workspace", "github", "notion", "linear",
                "figma", "apple apps", "standing grants", "draft to send", "tool approvals",
            ]
        case .scheduledTasks:
            return [
                "automations", "routines", "schedule", "cron", "recurring", "webhook",
                "pause", "run now",
            ]
        case .memoryV2:
            return [
                "memory v2", "retention", "capture", "generation model", "episodic",
                "conflicts", "forget", "storage",
            ]
        case .environments:
            return [
                "environments", "paired hosts", "hub nodes", "hub devices", "mesh devices", "fleet",
                "machines", "default machine", "tailscale", "pen relay", "revoke", "restore",
            ]
        case .serverControls:
            return [
                "new threads", "worktree", "source control", "git", "co-authors",
                "response streaming", "remote live access", "permissions", "full access",
            ]
        case .clientStorage:
            return [
                "cache", "storage", "offline threads", "render cache", "thumbnails",
                "clear cache", "disk",
            ]
        case .aboutAndLegal:
            return [
                "version", "build", "updates", "diagnostics", "legal", "privacy policy",
                "terms of service", "open source licenses", "transport", "rust", "pen",
            ]
        }
    }
}

/// One filtered section returned by `SettingsSuiteSearchEngine`.
public struct SettingsSuiteFilteredSection: Identifiable, Sendable, Equatable {
    public let section: SettingsSuiteSectionKind
    public let routes: [SettingsSuiteRoute]

    public var id: SettingsSuiteSectionKind { section }

    public init(section: SettingsSuiteSectionKind, routes: [SettingsSuiteRoute]) {
        self.section = section
        self.routes = routes
    }
}

/// Deterministic query folding and ranking engine mirroring RN `settings-search.ts`.
public enum SettingsSuiteSearchEngine {
    public static func fold(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns grouped sections for `query`. Empty query shows all primary hub routes;
    /// non-empty query searches all routes (including `accountDelete`) by title, section, and keywords.
    public static func filterSections(query: String) -> [SettingsSuiteFilteredSection] {
        let folded = fold(query)
        if folded.isEmpty {
            return SettingsSuiteSectionKind.allCases.compactMap { kind in
                let routes = SettingsSuiteRoute.allCases.filter { $0.section == kind && $0.isPrimaryHubRoute }
                return routes.isEmpty ? nil : SettingsSuiteFilteredSection(section: kind, routes: routes)
            }
        }

        let tokens = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else {
            return filterSections(query: "")
        }

        return SettingsSuiteSectionKind.allCases.compactMap { kind in
            let matches: [(route: SettingsSuiteRoute, score: Int, index: Int)] = SettingsSuiteRoute.allCases
                .enumerated()
                .compactMap { index, route in
                    guard route.section == kind else { return nil }
                    guard let score = matchScore(route: route, tokens: tokens) else { return nil }
                    return (route, score, index)
                }
                .sorted { lhs, rhs in
                    if lhs.score != rhs.score { return lhs.score > rhs.score }
                    return lhs.index < rhs.index
                }

            guard !matches.isEmpty else { return nil }
            return SettingsSuiteFilteredSection(section: kind, routes: matches.map(\.route))
        }
    }

    private static func matchScore(route: SettingsSuiteRoute, tokens: [String]) -> Int? {
        let foldedTitle = fold(route.title)
        let foldedSection = fold(route.section.title)
        let foldedKeywords = route.searchKeywords.map(fold)

        var totalScore = 0
        for token in tokens {
            var bestForToken = 0
            if foldedTitle == token {
                bestForToken = max(bestForToken, 120)
            } else if foldedTitle.hasPrefix(token) {
                bestForToken = max(bestForToken, 100)
            } else if foldedTitle.contains(token) {
                bestForToken = max(bestForToken, 80)
            }

            for keyword in foldedKeywords {
                if keyword == token {
                    bestForToken = max(bestForToken, 75)
                } else if keyword.hasPrefix(token) {
                    bestForToken = max(bestForToken, 60)
                } else if keyword.contains(token) {
                    bestForToken = max(bestForToken, 45)
                }
            }

            if foldedSection.contains(token) {
                bestForToken = max(bestForToken, 30)
            }

            guard bestForToken > 0 else { return nil }
            totalScore += bestForToken
        }
        return totalScore
    }
}

// MARK: - Six Built-in WCAG AA Palettes (DESIGN.md §2.1.1)

public enum SettingsThemePaletteID: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case stock
    case goatChat = "goat-chat"
    case grove
    case ocean
    case ember
    case iris

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .stock: return "Stock"
        case .goatChat: return "GOAT Chat"
        case .grove: return "Grove"
        case .ocean: return "Ocean"
        case .ember: return "Ember"
        case .iris: return "Iris"
        }
    }

    public var spec: SettingsThemePaletteSpec {
        switch self {
        case .stock:
            return SettingsThemePaletteSpec(
                id: .stock,
                lightCanvas: GoatHexColor(hex: 0xFBFCFD),
                lightSurface: GoatHexColor(hex: 0xEFF1F5),
                lightSurfaceRaised: GoatHexColor(hex: 0xFDFDFE),
                lightAccent: GoatHexColor(hex: 0x115EA6),
                darkCanvas: GoatHexColor(hex: 0x16171A),
                darkSurface: GoatHexColor(hex: 0x24262C),
                darkSurfaceRaised: GoatHexColor(hex: 0x2B2E35),
                darkAccent: GoatHexColor(hex: 0x83C1FF)
            )
        case .goatChat:
            return SettingsThemePaletteSpec(
                id: .goatChat,
                lightCanvas: GoatHexColor(hex: 0xFDFBFC),
                lightSurface: GoatHexColor(hex: 0xF3EEF2),
                lightSurfaceRaised: GoatHexColor(hex: 0xFEFCFD),
                lightAccent: GoatHexColor(hex: 0x9E315C),
                darkCanvas: GoatHexColor(hex: 0x19161A),
                darkSurface: GoatHexColor(hex: 0x28242C),
                darkSurfaceRaised: GoatHexColor(hex: 0x302B34),
                darkAccent: GoatHexColor(hex: 0xF3A1C5)
            )
        case .grove:
            return SettingsThemePaletteSpec(
                id: .grove,
                lightCanvas: GoatHexColor(hex: 0xF9FCFA),
                lightSurface: GoatHexColor(hex: 0xECF2EE),
                lightSurfaceRaised: GoatHexColor(hex: 0xFCFEFD),
                lightAccent: GoatHexColor(hex: 0x126847),
                darkCanvas: GoatHexColor(hex: 0x141916),
                darkSurface: GoatHexColor(hex: 0x222924),
                darkSurfaceRaised: GoatHexColor(hex: 0x29322C),
                darkAccent: GoatHexColor(hex: 0x80D6A1)
            )
        case .ocean:
            return SettingsThemePaletteSpec(
                id: .ocean,
                lightCanvas: GoatHexColor(hex: 0xF9FBFE),
                lightSurface: GoatHexColor(hex: 0xECF1F6),
                lightSurfaceRaised: GoatHexColor(hex: 0xFCFDFD),
                lightAccent: GoatHexColor(hex: 0x105E9C),
                darkCanvas: GoatHexColor(hex: 0x14181D),
                darkSurface: GoatHexColor(hex: 0x222831),
                darkSurfaceRaised: GoatHexColor(hex: 0x29303B),
                darkAccent: GoatHexColor(hex: 0x84C5FF)
            )
        case .ember:
            return SettingsThemePaletteSpec(
                id: .ember,
                lightCanvas: GoatHexColor(hex: 0xFDFBF9),
                lightSurface: GoatHexColor(hex: 0xF4EFEB),
                lightSurfaceRaised: GoatHexColor(hex: 0xFEFDFC),
                lightAccent: GoatHexColor(hex: 0x99421C),
                darkCanvas: GoatHexColor(hex: 0x1B1614),
                darkSurface: GoatHexColor(hex: 0x2B2521),
                darkSurfaceRaised: GoatHexColor(hex: 0x342D28),
                darkAccent: GoatHexColor(hex: 0xF8B08A)
            )
        case .iris:
            return SettingsThemePaletteSpec(
                id: .iris,
                lightCanvas: GoatHexColor(hex: 0xFBFAFE),
                lightSurface: GoatHexColor(hex: 0xF0EEF7),
                lightSurfaceRaised: GoatHexColor(hex: 0xFDFCFF),
                lightAccent: GoatHexColor(hex: 0x6242A6),
                darkCanvas: GoatHexColor(hex: 0x18161E),
                darkSurface: GoatHexColor(hex: 0x272431),
                darkSurfaceRaised: GoatHexColor(hex: 0x302C3A),
                darkAccent: GoatHexColor(hex: 0xC1AFFF)
            )
        }
    }
}

public struct SettingsThemePaletteSpec: Sendable, Equatable, Hashable {
    public let id: SettingsThemePaletteID
    public let lightCanvas: GoatHexColor
    public let lightSurface: GoatHexColor
    public let lightSurfaceRaised: GoatHexColor
    public let lightAccent: GoatHexColor
    public let darkCanvas: GoatHexColor
    public let darkSurface: GoatHexColor
    public let darkSurfaceRaised: GoatHexColor
    public let darkAccent: GoatHexColor

    public init(
        id: SettingsThemePaletteID,
        lightCanvas: GoatHexColor,
        lightSurface: GoatHexColor,
        lightSurfaceRaised: GoatHexColor,
        lightAccent: GoatHexColor,
        darkCanvas: GoatHexColor,
        darkSurface: GoatHexColor,
        darkSurfaceRaised: GoatHexColor,
        darkAccent: GoatHexColor
    ) {
        self.id = id
        self.lightCanvas = lightCanvas
        self.lightSurface = lightSurface
        self.lightSurfaceRaised = lightSurfaceRaised
        self.lightAccent = lightAccent
        self.darkCanvas = darkCanvas
        self.darkSurface = darkSurface
        self.darkSurfaceRaised = darkSurfaceRaised
        self.darkAccent = darkAccent
    }
}

public enum SettingsFontScalePreset: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case compact = "Compact (14pt)"
    case standard = "Standard (16pt)"
    case comfortable = "Comfortable (17pt)"

    public var id: String { rawValue }
}

// MARK: - 9 Locales + System Default (`de/en/es/fr/ja/ko/pt-BR/ru/zh`)

public enum SettingsLocaleOption: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case system = "system"
    case de = "de"
    case en = "en"
    case es = "es"
    case fr = "fr"
    case ja = "ja"
    case ko = "ko"
    case ptBR = "pt-BR"
    case ru = "ru"
    case zh = "zh"

    public var id: String { rawValue }

    /// The 9 explicit shipping RN locales in alphabetical ISO code order.
    public static let shippingLocales: [SettingsLocaleOption] = [
        .de, .en, .es, .fr, .ja, .ko, .ptBR, .ru, .zh,
    ]

    public var nativeDisplayName: String {
        switch self {
        case .system: return "System default"
        case .de: return "Deutsch"
        case .en: return "English"
        case .es: return "Español"
        case .fr: return "Français"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .ptBR: return "Português (Brasil)"
        case .ru: return "Русский"
        case .zh: return "中文"
        }
    }

    public var englishName: String {
        switch self {
        case .system: return "Match iOS language"
        case .de: return "German"
        case .en: return "English"
        case .es: return "Spanish"
        case .fr: return "French"
        case .ja: return "Japanese"
        case .ko: return "Korean"
        case .ptBR: return "Portuguese (Brazil)"
        case .ru: return "Russian"
        case .zh: return "Chinese"
        }
    }
}

// MARK: - General Domain Models (Account, Navigation, Keyboard/Voice, Decision/Follow-up)

public struct SettingsWebSessionItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let deviceLabel: String
    public let locationSummary: String
    public let lastActiveLabel: String
    public let isCurrentSession: Bool

    public init(
        id: String,
        deviceLabel: String,
        locationSummary: String,
        lastActiveLabel: String,
        isCurrentSession: Bool = false
    ) {
        self.id = id
        self.deviceLabel = deviceLabel
        self.locationSummary = locationSummary
        self.lastActiveLabel = lastActiveLabel
        self.isCurrentSession = isCurrentSession
    }
}

public struct AccountDeletionStep: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let status: String

    public init(id: String, label: String, status: String) {
        self.id = id
        self.label = label
        self.status = status
    }
}

public struct SettingsSuiteAccountProfile: Sendable, Equatable {
    public let isSignedIn: Bool
    public let displayName: String
    public let email: String
    public let authProviderLabel: String
    public let accountID: String
    public let planTierLabel: String
    public let relayHostLabel: String
    public let meshBound: Bool
    public let activeRunsCount: Int
    public let deletionPending: Bool
    public let activeSessions: [SettingsWebSessionItem]
    public let deletionSteps: [AccountDeletionStep]

    public init(
        isSignedIn: Bool,
        displayName: String,
        email: String,
        authProviderLabel: String,
        accountID: String,
        planTierLabel: String,
        relayHostLabel: String,
        meshBound: Bool,
        activeRunsCount: Int = 0,
        deletionPending: Bool = false,
        activeSessions: [SettingsWebSessionItem] = [],
        deletionSteps: [AccountDeletionStep] = []
    ) {
        self.isSignedIn = isSignedIn
        self.displayName = displayName
        self.email = email
        self.authProviderLabel = authProviderLabel
        self.accountID = accountID
        self.planTierLabel = planTierLabel
        self.relayHostLabel = relayHostLabel
        self.meshBound = meshBound
        self.activeRunsCount = activeRunsCount
        self.deletionPending = deletionPending
        self.activeSessions = activeSessions
        self.deletionSteps = deletionSteps
    }

    public var maskedAccountID: String {
        guard accountID.count > 8 else { return "••••••••" }
        let prefix = accountID.prefix(4)
        let suffix = accountID.suffix(4)
        return "\(prefix)••••\(suffix)"
    }
}

/// Typed confirmation state for irreversible Account Deletion (App Store 5.1.1(v) parity).
public struct AccountDeletionFormState: Sendable, Equatable {
    public static let requiredPhrase = "DELETE ACCOUNT"

    public var acknowledged: Bool
    public var typedEmail: String
    public var typedPhrase: String
    public var isSubmitting: Bool

    public init(
        acknowledged: Bool = false,
        typedEmail: String = "",
        typedPhrase: String = "",
        isSubmitting: Bool = false
    ) {
        self.acknowledged = acknowledged
        self.typedEmail = typedEmail
        self.typedPhrase = typedPhrase
        self.isSubmitting = isSubmitting
    }

    public func emailMatches(expectedEmail: String, isRetryMode: Bool) -> Bool {
        let expected = expectedEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isRetryMode, !expected.isEmpty else { return true }
        return typedEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(expected) == .orderedSame
    }

    public var phraseMatches: Bool {
        typedPhrase == Self.requiredPhrase
    }

    public func canSubmit(profile: SettingsSuiteAccountProfile) -> Bool {
        guard profile.isSignedIn || profile.deletionPending else { return false }
        guard !isSubmitting, acknowledged, phraseMatches else { return false }
        return emailMatches(expectedEmail: profile.email, isRetryMode: profile.deletionPending)
    }
}

public struct SettingsNavigationTabItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let sfSymbol: String
    public let isHidden: Bool

    public init(id: String, title: String, sfSymbol: String, isHidden: Bool = false) {
        self.id = id
        self.title = title
        self.sfSymbol = sfSymbol
        self.isHidden = isHidden
    }
}

public enum SettingsProjectGroupingMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case byRepository = "By repository"
    case byFolder = "By folder"
    case flat = "Flat list"

    public var id: String { rawValue }
}

public enum SettingsReturnKeyBehavior: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case send = "Send message"
    case newline = "Insert new line"

    public var id: String { rawValue }

    public var detail: String {
        switch self {
        case .send:
            return "Return sends the message. Shift-Return inserts a new line."
        case .newline:
            return "Return inserts a new line. Command-Return sends the message."
        }
    }
}

public enum SettingsVoiceInputMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case holdToTalk = "Hold to talk"
    case tapToToggle = "Tap to toggle"
    case autoSilenceStop = "Auto-stop on silence"

    public var id: String { rawValue }
}

public enum SettingsFollowUpBehavior: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case queue = "Queue until finished"
    case steer = "Steer active turn"

    public var id: String { rawValue }

    public var detail: String {
        switch self {
        case .queue:
            return "Waits for the current turn to settle before sending your follow-up."
        case .steer:
            return "Delivers your message into the active turn so the agent can adjust."
        }
    }
}

public enum SettingsToolCallVisibility: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case compactSummary = "Compact work log"
    case expandedDetails = "Full commands & edits"
    case finalAnswersOnly = "Final answers only"

    public var id: String { rawValue }
}

// MARK: - Agents & Integrations Models

public enum SettingsProviderKind: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case codex
    case claude
    case cursor
    case grok
    case antigravity
    case openCode = "opencode"
    case pi

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex: return "Codex"
        case .claude: return "Claude"
        case .cursor: return "Cursor"
        case .grok: return "Grok"
        case .antigravity: return "Antigravity"
        case .openCode: return "OpenCode"
        case .pi: return "Pi"
        }
    }

    public var vendorLabel: String {
        switch self {
        case .codex: return "OpenAI"
        case .claude: return "Anthropic"
        case .cursor: return "Cursor"
        case .grok: return "xAI"
        case .antigravity: return "Google"
        case .openCode: return "OpenCode"
        case .pi: return "Pi"
        }
    }

    public var badgeGlyph: String {
        switch self {
        case .codex: return "Cx"
        case .claude: return "Cl"
        case .cursor: return "Cu"
        case .grok: return "G"
        case .antigravity: return "A"
        case .openCode: return "OC"
        case .pi: return "Pi"
        }
    }
}

public enum SettingsProviderAuthState: String, Sendable, Equatable, Hashable {
    case signedIn
    case needsSignIn
    case rateLimited

    /// Per `PHIL-02`, signed-in healthy rows stay quiet unless an exception occurs.
    public var exceptionLabel: String? {
        switch self {
        case .signedIn: return nil
        case .needsSignIn: return "Needs sign-in"
        case .rateLimited: return "Rate limited"
        }
    }
}

public struct SettingsProviderAccountItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: SettingsProviderKind
    public let accountLabel: String
    public let defaultModelLabel: String
    public let authState: SettingsProviderAuthState

    public init(
        id: SettingsProviderKind,
        accountLabel: String,
        defaultModelLabel: String,
        authState: SettingsProviderAuthState
    ) {
        self.id = id
        self.accountLabel = accountLabel
        self.defaultModelLabel = defaultModelLabel
        self.authState = authState
    }
}

public struct SettingsBackupModelEntry: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let provider: SettingsProviderKind
    public let modelName: String
    public let isEnabled: Bool

    public init(id: String, provider: SettingsProviderKind, modelName: String, isEnabled: Bool = true) {
        self.id = id
        self.provider = provider
        self.modelName = modelName
        self.isEnabled = isEnabled
    }
}

public enum SettingsBotProactiveCadence: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case off = "Off"
    case digestDaily = "Daily digest"
    case smartInterrupt = "Urgent check-ins"

    public var id: String { rawValue }
}

public enum SettingsBotAlertLevel: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case approvalsOnly = "Approvals only"
    case needsYou = "Needs you & mentions"
    case allReplies = "All bot replies"

    public var id: String { rawValue }
}

public enum SettingsChannelPlatform: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case slack
    case discord
    case telegram

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .slack: return "Slack"
        case .discord: return "Discord"
        case .telegram: return "Telegram"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .slack: return "number.square"
        case .discord: return "bubble.left.and.text.bubble.right"
        case .telegram: return "paperplane"
        }
    }
}

public struct SettingsChannelConnectionItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: SettingsChannelPlatform
    public let isConnected: Bool
    public let workspaceLabel: String
    public let transportSummary: String

    public init(
        id: SettingsChannelPlatform,
        isConnected: Bool,
        workspaceLabel: String,
        transportSummary: String
    ) {
        self.id = id
        self.isConnected = isConnected
        self.workspaceLabel = workspaceLabel
        self.transportSummary = transportSummary
    }
}

public enum SettingsConnectorAccessLevel: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case askEveryTime = "Ask every time"
    case standingGrant = "Standing grant"
    case disabled = "Disabled"

    public var id: String { rawValue }
}

public struct SettingsConnectorItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let categoryLabel: String
    public let accessLevel: SettingsConnectorAccessLevel
    public let enforcesDraftToSend: Bool

    public init(
        id: String,
        name: String,
        categoryLabel: String,
        accessLevel: SettingsConnectorAccessLevel,
        enforcesDraftToSend: Bool = false
    ) {
        self.id = id
        self.name = name
        self.categoryLabel = categoryLabel
        self.accessLevel = accessLevel
        self.enforcesDraftToSend = enforcesDraftToSend
    }
}

public struct SettingsPendingToolApproval: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let approvalHash: String
    public let connectorName: String
    public let actionTitle: String
    public let summary: String
    public let requestedByLabel: String
    public let isDraftToSend: Bool
    public let draftFrom: String?
    public let draftRecipients: [String]
    public let draftCc: [String]
    public let draftBcc: [String]
    public let draftSubject: String?
    public let draftBodyPreview: String?
    public let draftAttachments: [String]

    public init(
        id: String,
        approvalHash: String,
        connectorName: String,
        actionTitle: String,
        summary: String,
        requestedByLabel: String,
        isDraftToSend: Bool = false,
        draftFrom: String? = nil,
        draftRecipients: [String] = [],
        draftCc: [String] = [],
        draftBcc: [String] = [],
        draftSubject: String? = nil,
        draftBodyPreview: String? = nil,
        draftAttachments: [String] = []
    ) {
        self.id = id
        self.approvalHash = approvalHash
        self.connectorName = connectorName
        self.actionTitle = actionTitle
        self.summary = summary
        self.requestedByLabel = requestedByLabel
        self.isDraftToSend = isDraftToSend
        self.draftFrom = draftFrom
        self.draftRecipients = draftRecipients
        self.draftCc = draftCc
        self.draftBcc = draftBcc
        self.draftSubject = draftSubject
        self.draftBodyPreview = draftBodyPreview
        self.draftAttachments = draftAttachments
    }

    public var hasValidApprovalHash: Bool {
        !approvalHash.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasCompleteDraftPreview: Bool {
        guard isDraftToSend else { return true }
        let hasFrom = !(draftFrom?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasRecipients = draftRecipients.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let hasSubject = !(draftSubject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasBody = !(draftBodyPreview?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasFrom && hasRecipients && hasSubject && hasBody
    }

    /// Approve is fail-closed unless an immutable non-empty hash (and full draft preview for Draft-to-Send) is present.
    public var canApprove: Bool {
        hasValidApprovalHash && hasCompleteDraftPreview
    }
}

public struct SettingsScheduledTaskItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let scheduleLabel: String
    public let hostLabel: String
    public let lastRunSummary: String
    public let isEnabled: Bool
    public let isPaused: Bool

    public init(
        id: String,
        title: String,
        scheduleLabel: String,
        hostLabel: String,
        lastRunSummary: String,
        isEnabled: Bool,
        isPaused: Bool = false
    ) {
        self.id = id
        self.title = title
        self.scheduleLabel = scheduleLabel
        self.hostLabel = hostLabel
        self.lastRunSummary = lastRunSummary
        self.isEnabled = isEnabled
        self.isPaused = isPaused
    }
}

public enum SettingsMemoryRetentionPolicy: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case keepForever = "Keep indefinitely"
    case ninetyDays = "90 days"
    case thirtyDays = "30 days"
    case sessionOnly = "Session only"

    public var id: String { rawValue }
}

public enum SettingsMemoryCaptureScope: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case workspaceAndBot = "Threads & GOAT Bot"
    case botOnly = "GOAT Bot only"
    case manualOnly = "Manual saves only"

    public var id: String { rawValue }
}

public enum SettingsMemoryConflictStrategy: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case askBeforeOverwrite = "Ask before overwriting"
    case preferNewest = "Prefer newest fact"
    case keepBoth = "Keep both revisions"

    public var id: String { rawValue }
}

public enum SettingsMemoryModelOption: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case autoFast = "Automatic (Fast)"
    case claudeSonnet = "Claude Sonnet 4.6"
    case gptAstra = "GPT-6.3 Astra"
    case geminiNeon = "Gemini 4 Neon"

    public var id: String { rawValue }
}

// MARK: - Machines & System Models

public struct SettingsEnvironmentHostItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let roleLabel: String
    public let routeLabel: String
    public let latencyMillis: Int?
    public let isOnline: Bool
    public let isHubNode: Bool

    public init(
        id: String,
        name: String,
        roleLabel: String,
        routeLabel: String,
        latencyMillis: Int?,
        isOnline: Bool,
        isHubNode: Bool
    ) {
        self.id = id
        self.name = name
        self.roleLabel = roleLabel
        self.routeLabel = routeLabel
        self.latencyMillis = latencyMillis
        self.isOnline = isOnline
        self.isHubNode = isHubNode
    }
}

public struct SettingsMeshDeviceItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let platformLabel: String
    public let lastSeenLabel: String
    public let isCurrentDevice: Bool
    public let isRevoked: Bool

    public init(
        id: String,
        name: String,
        platformLabel: String,
        lastSeenLabel: String,
        isCurrentDevice: Bool = false,
        isRevoked: Bool = false
    ) {
        self.id = id
        self.name = name
        self.platformLabel = platformLabel
        self.lastSeenLabel = lastSeenLabel
        self.isCurrentDevice = isCurrentDevice
        self.isRevoked = isRevoked
    }
}

public enum SettingsWorkspaceEnvMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case local = "Local checkout"
    case worktree = "Isolated worktree"

    public var id: String { rawValue }
}

public enum SettingsDefaultRuntimeMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case fullAccess = "Full access"
    case workspaceWrite = "Workspace write"
    case readOnly = "Read only"

    public var id: String { rawValue }
}

public enum SettingsResponseStreamingMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case live = "Live token stream"
    case settledBlocks = "Settled blocks"

    public var id: String { rawValue }
}

/// Host-owned per-surface Remote Live Access mode (read-only on mobile per `#4818`).
public enum SettingsLiveAccessMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case off
    case view
    case control

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .off: return "Off"
        case .view: return "View only"
        case .control: return "Watch and control"
        }
    }
}

/// Per-surface live access modes reported by the paired GOAT 2 host.
public struct SettingsRemoteLiveAccessModes: Sendable, Equatable, Hashable {
    public let devices: SettingsLiveAccessMode
    public let desktop: SettingsLiveAccessMode
    public let browser: SettingsLiveAccessMode

    public init(
        devices: SettingsLiveAccessMode = .off,
        desktop: SettingsLiveAccessMode = .view,
        browser: SettingsLiveAccessMode = .off
    ) {
        self.devices = devices
        self.desktop = desktop
        self.browser = browser
    }

    public var anySurfaceShared: Bool {
        devices != .off || desktop != .off || browser != .off
    }
}

/// Read-only remote live access state mirrored from `remoteLiveAccess.logic.ts`.
/// A paired phone cannot mutate host live access (`update_settings` is LocalUiOnly).
public enum SettingsRemoteLiveAccessState: Sendable, Equatable, Hashable {
    case supported(hostName: String, modes: SettingsRemoteLiveAccessModes)
    case outdated(hostName: String)
    case unavailable(hostName: String)
    case unsupported
}

public struct SettingsEnvironmentCacheItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let environmentLabel: String
    public let offlineThreadsBytes: Int64
    public let renderCacheBytes: Int64
    public let mediaThumbnailBytes: Int64

    public init(
        id: String,
        environmentLabel: String,
        offlineThreadsBytes: Int64,
        renderCacheBytes: Int64,
        mediaThumbnailBytes: Int64
    ) {
        self.id = id
        self.environmentLabel = environmentLabel
        self.offlineThreadsBytes = offlineThreadsBytes
        self.renderCacheBytes = renderCacheBytes
        self.mediaThumbnailBytes = mediaThumbnailBytes
    }

    public var totalBytes: Int64 {
        offlineThreadsBytes + renderCacheBytes + mediaThumbnailBytes
    }
}

public enum SettingsLegalDocumentKind: String, CaseIterable, Identifiable, Sendable, Hashable {
    case privacyPolicy
    case termsOfService

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .privacyPolicy: return "Privacy Policy"
        case .termsOfService: return "Terms of Service"
        }
    }

    public var urlDisplay: String {
        switch self {
        case .privacyPolicy: return "https://goat.dev/legal/privacy"
        case .termsOfService: return "https://goat.dev/legal/terms"
        }
    }

    public var summaryText: String {
        switch self {
        case .privacyPolicy:
            return "GOAT 2 processes your source code and prompts on your paired hosts. Relay metadata is encrypted end-to-end over Pen and deleted when you unbind or delete your account."
        case .termsOfService:
            return "Use of GOAT 2 Mobile, Pen Relay, and managed connectors is governed by the GOAT Terms of Service. You retain full ownership of repositories, prompts, and generated artifacts."
        }
    }
}

public struct SettingsOpenSourceLicenseItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let packageName: String
    public let licenseType: String
    public let copyrightNotice: String

    public init(id: String, packageName: String, licenseType: String, copyrightNotice: String) {
        self.id = id
        self.packageName = packageName
        self.licenseType = licenseType
        self.copyrightNotice = copyrightNotice
    }
}

// MARK: - Complete Settings Suite Snapshot

public struct SettingsSuiteSnapshot: Sendable, Equatable {
    // Account & General
    public var account: SettingsSuiteAccountProfile
    public var appearanceMode: AppearancePreference
    public var selectedPalette: SettingsThemePaletteID
    public var syncComputerTheme: Bool
    public var fontScale: SettingsFontScalePreset
    public var locale: SettingsLocaleOption
    public var navigationTabs: [SettingsNavigationTabItem]
    public var projectGrouping: SettingsProjectGroupingMode
    public var returnKeyBehavior: SettingsReturnKeyBehavior
    public var hostPromptSuggestionsEnabled: Bool
    public var voiceInputMode: SettingsVoiceInputMode
    public var bluetoothHandsFreeEnabled: Bool
    public var notificationPrivacy: NotificationPrivacyMode
    public var decisionPushEnabled: Bool
    public var followUpBehavior: SettingsFollowUpBehavior
    public var autoSettleThreadsEnabled: Bool
    public var toolCallVisibility: SettingsToolCallVisibility

    // Agents & Integrations
    public var providerAccounts: [SettingsProviderAccountItem]
    public var backupModels: [SettingsBackupModelEntry]
    public var goatBotHomeHostID: String
    public var goatBotProactiveCadence: SettingsBotProactiveCadence
    public var goatBotAlertLevel: SettingsBotAlertLevel
    public var channels: [SettingsChannelConnectionItem]
    public var connectors: [SettingsConnectorItem]
    public var pendingToolApprovals: [SettingsPendingToolApproval]
    public var scheduledTasks: [SettingsScheduledTaskItem]
    public var memoryRetention: SettingsMemoryRetentionPolicy
    public var memoryCaptureScope: SettingsMemoryCaptureScope
    public var memoryModel: SettingsMemoryModelOption
    public var memoryConflictStrategy: SettingsMemoryConflictStrategy
    public var memoryEntryCount: Int
    public var memoryStorageBytes: Int64

    // Machines & System
    public var environments: [SettingsEnvironmentHostItem]
    public var defaultExecutionHostID: String
    public var meshDevices: [SettingsMeshDeviceItem]
    public var defaultWorkspaceEnvMode: SettingsWorkspaceEnvMode
    public var defaultRuntimeMode: SettingsDefaultRuntimeMode
    public var autoPullOnNewThread: Bool
    public var includeAgentCoAuthors: Bool
    public var responseStreamingMode: SettingsResponseStreamingMode
    public var remoteLiveAccess: SettingsRemoteLiveAccessState
    public var environmentCaches: [SettingsEnvironmentCacheItem]
    public var preservedCredentialsCount: Int
    public var lastCacheClearedLabel: String?
    public var appVersionLabel: String
    public var transportSummary: String
    public var updateStatusLabel: String?
    public var openSourceLicenses: [SettingsOpenSourceLicenseItem]

    public init(
        account: SettingsSuiteAccountProfile,
        appearanceMode: AppearancePreference = .system,
        selectedPalette: SettingsThemePaletteID = .stock,
        syncComputerTheme: Bool = true,
        fontScale: SettingsFontScalePreset = .standard,
        locale: SettingsLocaleOption = .system,
        navigationTabs: [SettingsNavigationTabItem],
        projectGrouping: SettingsProjectGroupingMode = .byRepository,
        returnKeyBehavior: SettingsReturnKeyBehavior = .send,
        hostPromptSuggestionsEnabled: Bool = true,
        voiceInputMode: SettingsVoiceInputMode = .autoSilenceStop,
        bluetoothHandsFreeEnabled: Bool = true,
        notificationPrivacy: NotificationPrivacyMode = .safeGeneric,
        decisionPushEnabled: Bool = true,
        followUpBehavior: SettingsFollowUpBehavior = .queue,
        autoSettleThreadsEnabled: Bool = true,
        toolCallVisibility: SettingsToolCallVisibility = .compactSummary,
        providerAccounts: [SettingsProviderAccountItem],
        backupModels: [SettingsBackupModelEntry],
        goatBotHomeHostID: String,
        goatBotProactiveCadence: SettingsBotProactiveCadence = .smartInterrupt,
        goatBotAlertLevel: SettingsBotAlertLevel = .needsYou,
        channels: [SettingsChannelConnectionItem],
        connectors: [SettingsConnectorItem],
        pendingToolApprovals: [SettingsPendingToolApproval],
        scheduledTasks: [SettingsScheduledTaskItem],
        memoryRetention: SettingsMemoryRetentionPolicy = .keepForever,
        memoryCaptureScope: SettingsMemoryCaptureScope = .workspaceAndBot,
        memoryModel: SettingsMemoryModelOption = .autoFast,
        memoryConflictStrategy: SettingsMemoryConflictStrategy = .askBeforeOverwrite,
        memoryEntryCount: Int = 148,
        memoryStorageBytes: Int64 = 1_840_000,
        environments: [SettingsEnvironmentHostItem],
        defaultExecutionHostID: String,
        meshDevices: [SettingsMeshDeviceItem],
        defaultWorkspaceEnvMode: SettingsWorkspaceEnvMode = .worktree,
        defaultRuntimeMode: SettingsDefaultRuntimeMode = .fullAccess,
        autoPullOnNewThread: Bool = true,
        includeAgentCoAuthors: Bool = false,
        responseStreamingMode: SettingsResponseStreamingMode = .live,
        remoteLiveAccess: SettingsRemoteLiveAccessState = .unavailable(hostName: "Paired host"),
        environmentCaches: [SettingsEnvironmentCacheItem],
        preservedCredentialsCount: Int = 3,
        lastCacheClearedLabel: String? = nil,
        appVersionLabel: String = "2.0.0 (20261219) · Nightly",
        transportSummary: String = "Rust FFI · Pen Relay v2",
        updateStatusLabel: String? = nil,
        openSourceLicenses: [SettingsOpenSourceLicenseItem]
    ) {
        self.account = account
        self.appearanceMode = appearanceMode
        self.selectedPalette = selectedPalette
        self.syncComputerTheme = syncComputerTheme
        self.fontScale = fontScale
        self.locale = locale
        self.navigationTabs = navigationTabs
        self.projectGrouping = projectGrouping
        self.returnKeyBehavior = returnKeyBehavior
        self.hostPromptSuggestionsEnabled = hostPromptSuggestionsEnabled
        self.voiceInputMode = voiceInputMode
        self.bluetoothHandsFreeEnabled = bluetoothHandsFreeEnabled
        self.notificationPrivacy = notificationPrivacy
        self.decisionPushEnabled = decisionPushEnabled
        self.followUpBehavior = followUpBehavior
        self.autoSettleThreadsEnabled = autoSettleThreadsEnabled
        self.toolCallVisibility = toolCallVisibility
        self.providerAccounts = providerAccounts
        self.backupModels = backupModels
        self.goatBotHomeHostID = goatBotHomeHostID
        self.goatBotProactiveCadence = goatBotProactiveCadence
        self.goatBotAlertLevel = goatBotAlertLevel
        self.channels = channels
        self.connectors = connectors
        self.pendingToolApprovals = pendingToolApprovals
        self.scheduledTasks = scheduledTasks
        self.memoryRetention = memoryRetention
        self.memoryCaptureScope = memoryCaptureScope
        self.memoryModel = memoryModel
        self.memoryConflictStrategy = memoryConflictStrategy
        self.memoryEntryCount = memoryEntryCount
        self.memoryStorageBytes = memoryStorageBytes
        self.environments = environments
        self.defaultExecutionHostID = defaultExecutionHostID
        self.meshDevices = meshDevices
        self.defaultWorkspaceEnvMode = defaultWorkspaceEnvMode
        self.defaultRuntimeMode = defaultRuntimeMode
        self.autoPullOnNewThread = autoPullOnNewThread
        self.includeAgentCoAuthors = includeAgentCoAuthors
        self.responseStreamingMode = responseStreamingMode
        self.remoteLiveAccess = remoteLiveAccess
        self.environmentCaches = environmentCaches
        self.preservedCredentialsCount = preservedCredentialsCount
        self.lastCacheClearedLabel = lastCacheClearedLabel
        self.appVersionLabel = appVersionLabel
        self.transportSummary = transportSummary
        self.updateStatusLabel = updateStatusLabel
        self.openSourceLicenses = openSourceLicenses
    }

    public var totalVolatileCacheBytes: Int64 {
        environmentCaches.reduce(0) { $0 + $1.totalBytes }
    }

    public var connectedChannelsCount: Int {
        channels.filter(\.isConnected).count
    }

    public var providersNeedingAttentionCount: Int {
        providerAccounts.filter { $0.authState != .signedIn }.count
    }

    public var activeScheduledTasksCount: Int {
        scheduledTasks.filter { $0.isEnabled && !$0.isPaused }.count
    }

    public var onlineEnvironmentsCount: Int {
        environments.filter(\.isOnline).count
    }

    public var activeMeshDevicesCount: Int {
        meshDevices.filter { !$0.isRevoked }.count
    }

    public func hubValueSummary(for route: SettingsSuiteRoute) -> String? {
        switch route {
        case .account:
            if account.deletionPending { return "Deletion pending" }
            return account.isSignedIn ? account.planTierLabel : "Signed out"
        case .accountDelete:
            return nil
        case .appearance:
            return selectedPalette == .stock && appearanceMode == .system
                ? nil
                : "\(appearanceMode.rawValue) · \(selectedPalette.displayName)"
        case .language:
            return locale.nativeDisplayName
        case .navigationAndGrouping:
            return projectGrouping == .byRepository ? nil : projectGrouping.rawValue
        case .keyboardAndVoice:
            return returnKeyBehavior == .send ? nil : returnKeyBehavior.rawValue
        case .decisionInboxAndFollowUps:
            return followUpBehavior == .queue ? nil : followUpBehavior.rawValue
        case .providerAccounts:
            return providersNeedingAttentionCount > 0
                ? "\(providersNeedingAttentionCount) alerts"
                : "\(providerAccounts.count)"
        case .goatBot:
            return environments.first(where: { $0.id == goatBotHomeHostID })?.name
        case .channels:
            return connectedChannelsCount > 0 ? "\(connectedChannelsCount) linked" : nil
        case .connectors:
            return pendingToolApprovals.isEmpty ? nil : "\(pendingToolApprovals.count) pending"
        case .scheduledTasks:
            return activeScheduledTasksCount > 0 ? "\(activeScheduledTasksCount) active" : nil
        case .memoryV2:
            return "\(memoryEntryCount)"
        case .environments:
            return "\(onlineEnvironmentsCount)/\(environments.count) online"
        case .serverControls:
            if case .supported(_, let modes) = remoteLiveAccess, modes.anySurfaceShared {
                return "Live access shared"
            }
            return nil
        case .clientStorage:
            return StorageCacheBreakdown.formatBytes(totalVolatileCacheBytes)
        case .aboutAndLegal:
            return updateStatusLabel
        }
    }

    public static func sample() -> SettingsSuiteSnapshot {
        SettingsSuiteSnapshot(
            account: SettingsSuiteAccountProfile(
                isSignedIn: true,
                displayName: "Jun Park",
                email: "jun@goat.dev",
                authProviderLabel: "Apple",
                accountID: "acct_9f2a4c8d1e7b",
                planTierLabel: "Ultra",
                relayHostLabel: "mbp-hub.goat.mesh",
                meshBound: true,
                activeRunsCount: 1,
                deletionPending: false,
                activeSessions: [
                    SettingsWebSessionItem(
                        id: "sess-ios-1",
                        deviceLabel: "iPhone 17 Pro",
                        locationSummary: "Seoul, KR · Native iOS",
                        lastActiveLabel: "Active now",
                        isCurrentSession: true
                    ),
                    SettingsWebSessionItem(
                        id: "sess-mac-2",
                        deviceLabel: "MacBook Pro (Hub)",
                        locationSummary: "Seoul, KR · Desktop App",
                        lastActiveLabel: "2m ago"
                    ),
                    SettingsWebSessionItem(
                        id: "sess-web-3",
                        deviceLabel: "Safari on iPad",
                        locationSummary: "Seoul, KR · Web",
                        lastActiveLabel: "3h ago"
                    ),
                ]
            ),
            navigationTabs: [
                SettingsNavigationTabItem(id: "bots", title: "Bots", sfSymbol: "text.bubble"),
                SettingsNavigationTabItem(id: "threads", title: "Threads", sfSymbol: "bubble.left.and.bubble.right"),
                SettingsNavigationTabItem(id: "inbox", title: "Inbox", sfSymbol: "tray"),
                SettingsNavigationTabItem(id: "library", title: "Library", sfSymbol: "books.vertical"),
                SettingsNavigationTabItem(id: "usage", title: "Usage", sfSymbol: "chart.bar", isHidden: true),
            ],
            providerAccounts: [
                SettingsProviderAccountItem(id: .codex, accountLabel: "jun@goat.dev", defaultModelLabel: "GPT-6.3 Astra", authState: .signedIn),
                SettingsProviderAccountItem(id: .claude, accountLabel: "jun@goat.dev", defaultModelLabel: "Claude Opus 4.6", authState: .signedIn),
                SettingsProviderAccountItem(id: .cursor, accountLabel: "jun@goat.dev", defaultModelLabel: "Cursor Agent", authState: .signedIn),
                SettingsProviderAccountItem(id: .grok, accountLabel: "Not signed in", defaultModelLabel: "Grok 5", authState: .needsSignIn),
                SettingsProviderAccountItem(id: .antigravity, accountLabel: "Google Workspace", defaultModelLabel: "Gemini 4 Neon", authState: .signedIn),
                SettingsProviderAccountItem(id: .openCode, accountLabel: "Local CLI", defaultModelLabel: "OpenCode", authState: .signedIn),
                SettingsProviderAccountItem(id: .pi, accountLabel: "API Key", defaultModelLabel: "Pi 3", authState: .rateLimited),
            ],
            backupModels: [
                SettingsBackupModelEntry(id: "bk-1", provider: .claude, modelName: "Claude Sonnet 4.6"),
                SettingsBackupModelEntry(id: "bk-2", provider: .codex, modelName: "GPT-6.1 Terra"),
                SettingsBackupModelEntry(id: "bk-3", provider: .antigravity, modelName: "Gemini 4 Flash"),
            ],
            goatBotHomeHostID: "env-mbp-hub",
            channels: [
                SettingsChannelConnectionItem(
                    id: .slack,
                    isConnected: true,
                    workspaceLabel: "GOAT Engineering",
                    transportSummary: "Socket Mode · 4 channels"
                ),
                SettingsChannelConnectionItem(
                    id: .discord,
                    isConnected: true,
                    workspaceLabel: "goat-labs",
                    transportSummary: "Gateway · DM + mentions"
                ),
                SettingsChannelConnectionItem(
                    id: .telegram,
                    isConnected: false,
                    workspaceLabel: "Not connected",
                    transportSummary: "Link via bot token or deep link"
                ),
            ],
            connectors: [
                SettingsConnectorItem(id: "conn-github", name: "GitHub", categoryLabel: "Source Control", accessLevel: .standingGrant),
                SettingsConnectorItem(id: "conn-linear", name: "Linear", categoryLabel: "Issue Tracking", accessLevel: .standingGrant),
                SettingsConnectorItem(id: "conn-gmail", name: "Gmail", categoryLabel: "Google Workspace", accessLevel: .askEveryTime, enforcesDraftToSend: true),
                SettingsConnectorItem(id: "conn-notion", name: "Notion", categoryLabel: "Docs & Wiki", accessLevel: .askEveryTime),
                SettingsConnectorItem(id: "conn-figma", name: "Figma", categoryLabel: "Design", accessLevel: .disabled),
            ],
            pendingToolApprovals: [
                SettingsPendingToolApproval(
                    id: "appr-draft-1",
                    approvalHash: "sha256:9c4d2e7a8b1f0e3d",
                    connectorName: "Gmail",
                    actionTitle: "Email Draft-to-Send approval",
                    summary: "Send weekly release note draft (enforced even at Full Access).",
                    requestedByLabel: "GOAT Bot · Release Coordinator",
                    isDraftToSend: true,
                    draftFrom: "jun@goat.dev",
                    draftRecipients: ["team@goat.dev", "releases@goat.dev"],
                    draftCc: ["ops@goat.dev"],
                    draftBcc: ["archive@goat.dev"],
                    draftSubject: "GOAT 2 Weekly Release Notes (2026-12-19)",
                    draftBodyPreview: "Highlights: Native iOS Settings Suite, Recessed Precision parity, and Pen relay stability improvements.",
                    draftAttachments: ["release-notes-2026-12-19.pdf"]
                ),
            ],
            scheduledTasks: [
                SettingsScheduledTaskItem(
                    id: "task-morning",
                    title: "Morning PR & CI Digest",
                    scheduleLabel: "Weekdays · 08:30 KST",
                    hostLabel: "MacBook Pro (Hub)",
                    lastRunSummary: "Ran 2h ago · 4 PRs summarized",
                    isEnabled: true
                ),
                SettingsScheduledTaskItem(
                    id: "task-disk",
                    title: "Build Mac Disk Hygiene Sweep",
                    scheduleLabel: "Daily · 03:00 KST",
                    hostLabel: "Mac Studio",
                    lastRunSummary: "Ran 4h ago · 459 GB free",
                    isEnabled: true,
                    isPaused: true
                ),
                SettingsScheduledTaskItem(
                    id: "task-webhook",
                    title: "Release Tag Webhook Listener",
                    scheduleLabel: "Webhook trigger",
                    hostLabel: "lidge-AI",
                    lastRunSummary: "Disabled",
                    isEnabled: false
                ),
            ],
            environments: [
                SettingsEnvironmentHostItem(
                    id: "env-mbp-hub",
                    name: "MacBook Pro (Hub)",
                    roleLabel: "Hub · Home Voter",
                    routeLabel: "Tailscale Direct",
                    latencyMillis: 12,
                    isOnline: true,
                    isHubNode: true
                ),
                SettingsEnvironmentHostItem(
                    id: "env-mac-studio",
                    name: "Mac Studio",
                    roleLabel: "Build Host",
                    routeLabel: "Direct LAN",
                    latencyMillis: 3,
                    isOnline: true,
                    isHubNode: false
                ),
                SettingsEnvironmentHostItem(
                    id: "env-lidge",
                    name: "lidge-AI",
                    roleLabel: "Linux CI Runner",
                    routeLabel: "Pen Relay",
                    latencyMillis: 48,
                    isOnline: false,
                    isHubNode: false
                ),
            ],
            defaultExecutionHostID: "env-mbp-hub",
            meshDevices: [
                SettingsMeshDeviceItem(
                    id: "dev-iphone-17",
                    name: "Jun's iPhone 17 Pro",
                    platformLabel: "iOS 26 · Paired via Pen",
                    lastSeenLabel: "Active now",
                    isCurrentDevice: true
                ),
                SettingsMeshDeviceItem(
                    id: "dev-ipad-pro",
                    name: "Jun's iPad Pro",
                    platformLabel: "iPadOS 26 · Paired via Pen",
                    lastSeenLabel: "45m ago"
                ),
                SettingsMeshDeviceItem(
                    id: "dev-pixel-9",
                    name: "QA Pixel 9",
                    platformLabel: "Android 16 · Paired via Pen",
                    lastSeenLabel: "3d ago"
                ),
            ],
            remoteLiveAccess: .supported(
                hostName: "MacBook Pro (Hub)",
                modes: SettingsRemoteLiveAccessModes(devices: .view, desktop: .off, browser: .off)
            ),
            environmentCaches: [
                SettingsEnvironmentCacheItem(
                    id: "env-mbp-hub",
                    environmentLabel: "MacBook Pro (Hub)",
                    offlineThreadsBytes: 14_200_000,
                    renderCacheBytes: 6_400_000,
                    mediaThumbnailBytes: 4_850_000
                ),
                SettingsEnvironmentCacheItem(
                    id: "env-mac-studio",
                    environmentLabel: "Mac Studio",
                    offlineThreadsBytes: 8_100_000,
                    renderCacheBytes: 2_300_000,
                    mediaThumbnailBytes: 1_250_000
                ),
            ],
            openSourceLicenses: [
                SettingsOpenSourceLicenseItem(id: "lic-swift", packageName: "Swift Standard Library", licenseType: "Apache-2.0", copyrightNotice: "Copyright Apple Inc. and the Swift project authors"),
                SettingsOpenSourceLicenseItem(id: "lic-uniffi", packageName: "UniFFI-rs", licenseType: "MPL-2.0", copyrightNotice: "Copyright Mozilla Corporation"),
                SettingsOpenSourceLicenseItem(id: "lic-sqlite", packageName: "SQLite", licenseType: "Public Domain", copyrightNotice: "Hipp, Wyrick & Company, Inc."),
            ]
        )
    }
}

// MARK: - Destructive Confirmations & Fail-Closed Error Domain

public enum PendingSettingsSuiteConfirmation: Identifiable, Sendable, Equatable {
    case signOut(email: String)
    case unbindMesh(hostLabel: String)
    case revokeWebSession(sessionID: String, deviceLabel: String)
    case revokeMeshDevice(deviceID: String, deviceName: String)
    case clearEnvironmentCache(environmentID: String, label: String)
    case clearAllClientCaches
    case disconnectChannel(platform: SettingsChannelPlatform, workspaceLabel: String)
    case resetBotMemory
    case resetMemoryV2

    public var id: String {
        switch self {
        case .signOut(let email): return "sign-out:\(email)"
        case .unbindMesh(let host): return "unbind-mesh:\(host)"
        case .revokeWebSession(let id, _): return "revoke-session:\(id)"
        case .revokeMeshDevice(let id, _): return "revoke-device:\(id)"
        case .clearEnvironmentCache(let id, _): return "clear-env-cache:\(id)"
        case .clearAllClientCaches: return "clear-all-caches"
        case .disconnectChannel(let platform, _): return "disconnect-channel:\(platform.rawValue)"
        case .resetBotMemory: return "reset-bot-memory"
        case .resetMemoryV2: return "reset-memory-v2"
        }
    }

    public var title: String {
        switch self {
        case .signOut: return "Sign out of GOAT?"
        case .unbindMesh: return "Unbind mesh from account?"
        case .revokeWebSession(_, let label): return "Revoke \(label)?"
        case .revokeMeshDevice(_, let name): return "Revoke \(name)?"
        case .clearEnvironmentCache(_, let label): return "Clear cache for \(label)?"
        case .clearAllClientCaches: return "Clear all client caches?"
        case .disconnectChannel(let platform, _): return "Disconnect \(platform.displayName)?"
        case .resetBotMemory: return "Reset GOAT Bot memory?"
        case .resetMemoryV2: return "Clear Memory V2 store?"
        }
    }

    public var message: String {
        switch self {
        case .signOut(let email):
            return "Sign out of \(email) on this device? Local projects and thread history stay on your paired computer, while cloud relay disconnects."
        case .unbindMesh(let host):
            return "Detach this mesh from your GOAT account on \(host)? Local files stay intact, but other machines will stop syncing."
        case .revokeWebSession(_, let label):
            return "Sign out \(label) immediately. It will require fresh authentication to reconnect."
        case .revokeMeshDevice(_, let name):
            return "\(name) will lose Pen relay access until you restore trust from Environments & Devices."
        case .clearEnvironmentCache(_, let label):
            return "Removes offline threads, render caches, and thumbnails for \(label). Saved credentials and connections stay intact."
        case .clearAllClientCaches:
            return "Removes offline caches for every environment. Saved connections, credentials, and app preferences stay intact."
        case .disconnectChannel(let platform, let workspace):
            return "Disconnect \(platform.displayName) (\(workspace)) from GOAT Bot? Messages will stop routing immediately."
        case .resetBotMemory:
            return "Clears GOAT Bot's working session memory on the home computer. Thread transcripts remain unchanged."
        case .resetMemoryV2:
            return "Removes stored Memory V2 entries from the active host. This action cannot be undone."
        }
    }

    public var confirmButtonTitle: String {
        switch self {
        case .signOut: return "Sign Out"
        case .unbindMesh: return "Unbind Mesh"
        case .revokeWebSession: return "Revoke Session"
        case .revokeMeshDevice: return "Revoke Device"
        case .clearEnvironmentCache: return "Clear Cache"
        case .clearAllClientCaches: return "Clear All Caches"
        case .disconnectChannel: return "Disconnect"
        case .resetBotMemory: return "Reset Memory"
        case .resetMemoryV2: return "Clear Memory"
        }
    }
}

public enum SettingsSuiteError: Error, Sendable, Equatable, LocalizedError {
    case coreBindingNotAttached(operation: String)
    case validationFailed(message: String)
    case offline(message: String)
    case operationFailed(message: String)

    public var errorDescription: String? {
        switch self {
        case .coreBindingNotAttached(let operation):
            return "GOAT native core bridge is not attached for \(operation)."
        case .validationFailed(let message):
            return message
        case .offline(let message):
            return message
        case .operationFailed(let message):
            return message
        }
    }
}

// MARK: - Protocol-Backed Service Boundary

public protocol SettingsSuiteServiceProtocol: Sendable {
    func loadSnapshot() async throws -> SettingsSuiteSnapshot
    func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async throws -> SettingsSuiteSnapshot
    func setSyncComputerTheme(_ enabled: Bool) async throws -> SettingsSuiteSnapshot
    func setFontScale(_ scale: SettingsFontScalePreset) async throws -> SettingsSuiteSnapshot
    func setLocale(_ locale: SettingsLocaleOption) async throws -> SettingsSuiteSnapshot
    func moveNavigationTab(id: String, direction: Int) async throws -> SettingsSuiteSnapshot
    func toggleNavigationTabVisibility(id: String) async throws -> SettingsSuiteSnapshot
    func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async throws -> SettingsSuiteSnapshot
    func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async throws -> SettingsSuiteSnapshot
    func setHostPromptSuggestions(_ enabled: Bool) async throws -> SettingsSuiteSnapshot
    func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async throws -> SettingsSuiteSnapshot
    func setDecisionAndFollowUp(
        privacy: NotificationPrivacyMode,
        decisionPush: Bool,
        followUp: SettingsFollowUpBehavior,
        autoSettle: Bool,
        toolVisibility: SettingsToolCallVisibility
    ) async throws -> SettingsSuiteSnapshot
    func signInProvider(_ provider: SettingsProviderKind) async throws -> SettingsSuiteSnapshot
    func moveBackupModel(id: String, direction: Int) async throws -> SettingsSuiteSnapshot
    func updateGoatBot(
        homeHostID: String,
        proactiveCadence: SettingsBotProactiveCadence,
        alertLevel: SettingsBotAlertLevel
    ) async throws -> SettingsSuiteSnapshot
    func resetBotMemory() async throws -> SettingsSuiteSnapshot
    func connectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot
    func disconnectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot
    func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async throws -> SettingsSuiteSnapshot
    func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async throws -> SettingsSuiteSnapshot
    func setScheduledTaskEnabled(taskID: String, enabled: Bool) async throws -> SettingsSuiteSnapshot
    func setScheduledTaskPaused(taskID: String, paused: Bool) async throws -> SettingsSuiteSnapshot
    func runScheduledTaskNow(taskID: String) async throws -> SettingsSuiteSnapshot
    func updateMemoryV2(
        retention: SettingsMemoryRetentionPolicy,
        captureScope: SettingsMemoryCaptureScope,
        model: SettingsMemoryModelOption,
        conflictStrategy: SettingsMemoryConflictStrategy
    ) async throws -> SettingsSuiteSnapshot
    func clearMemoryV2() async throws -> SettingsSuiteSnapshot
    func setDefaultExecutionHost(hostID: String) async throws -> SettingsSuiteSnapshot
    func revokeMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot
    func restoreMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot
    func updateServerControls(
        workspaceMode: SettingsWorkspaceEnvMode,
        runtimeMode: SettingsDefaultRuntimeMode,
        autoPull: Bool,
        includeCoAuthors: Bool,
        streamingMode: SettingsResponseStreamingMode
    ) async throws -> SettingsSuiteSnapshot
    func clearEnvironmentCache(environmentID: String) async throws -> SettingsSuiteSnapshot
    func clearAllClientCaches() async throws -> SettingsSuiteSnapshot
    func checkForAppUpdate() async throws -> SettingsSuiteSnapshot
    func revokeWebSession(sessionID: String) async throws -> SettingsSuiteSnapshot
    func signOutAccount() async throws -> SettingsSuiteSnapshot
    func signBackInAccount() async throws -> SettingsSuiteSnapshot
    func unbindMesh() async throws -> SettingsSuiteSnapshot
    func deleteAccount(confirmEmail: String, confirmPhrase: String) async throws -> SettingsSuiteSnapshot
}

/// Honest fail-closed service before native UniFFI host bindings are wired.
public struct UnconfiguredSettingsSuiteService: SettingsSuiteServiceProtocol {
    public init() {}

    public func loadSnapshot() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "loadSnapshot")
    }
    public func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "updateAppearance")
    }
    public func setSyncComputerTheme(_ enabled: Bool) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setSyncComputerTheme")
    }
    public func setFontScale(_ scale: SettingsFontScalePreset) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setFontScale")
    }
    public func setLocale(_ locale: SettingsLocaleOption) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setLocale")
    }
    public func moveNavigationTab(id: String, direction: Int) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "moveNavigationTab")
    }
    public func toggleNavigationTabVisibility(id: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "toggleNavigationTabVisibility")
    }
    public func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setProjectGrouping")
    }
    public func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setReturnKeyBehavior")
    }
    public func setHostPromptSuggestions(_ enabled: Bool) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setHostPromptSuggestions")
    }
    public func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setVoiceSettings")
    }
    public func setDecisionAndFollowUp(
        privacy: NotificationPrivacyMode,
        decisionPush: Bool,
        followUp: SettingsFollowUpBehavior,
        autoSettle: Bool,
        toolVisibility: SettingsToolCallVisibility
    ) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setDecisionAndFollowUp")
    }
    public func signInProvider(_ provider: SettingsProviderKind) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "signInProvider")
    }
    public func moveBackupModel(id: String, direction: Int) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "moveBackupModel")
    }
    public func updateGoatBot(
        homeHostID: String,
        proactiveCadence: SettingsBotProactiveCadence,
        alertLevel: SettingsBotAlertLevel
    ) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "updateGoatBot")
    }
    public func resetBotMemory() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "resetBotMemory")
    }
    public func connectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "connectChannel")
    }
    public func disconnectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "disconnectChannel")
    }
    public func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setConnectorAccess")
    }
    public func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "resolveToolApproval")
    }
    public func setScheduledTaskEnabled(taskID: String, enabled: Bool) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setScheduledTaskEnabled")
    }
    public func setScheduledTaskPaused(taskID: String, paused: Bool) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setScheduledTaskPaused")
    }
    public func runScheduledTaskNow(taskID: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "runScheduledTaskNow")
    }
    public func updateMemoryV2(
        retention: SettingsMemoryRetentionPolicy,
        captureScope: SettingsMemoryCaptureScope,
        model: SettingsMemoryModelOption,
        conflictStrategy: SettingsMemoryConflictStrategy
    ) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "updateMemoryV2")
    }
    public func clearMemoryV2() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "clearMemoryV2")
    }
    public func setDefaultExecutionHost(hostID: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "setDefaultExecutionHost")
    }
    public func revokeMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "revokeMeshDevice")
    }
    public func restoreMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "restoreMeshDevice")
    }
    public func updateServerControls(
        workspaceMode: SettingsWorkspaceEnvMode,
        runtimeMode: SettingsDefaultRuntimeMode,
        autoPull: Bool,
        includeCoAuthors: Bool,
        streamingMode: SettingsResponseStreamingMode
    ) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "updateServerControls")
    }
    public func clearEnvironmentCache(environmentID: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "clearEnvironmentCache")
    }
    public func clearAllClientCaches() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "clearAllClientCaches")
    }
    public func checkForAppUpdate() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "checkForAppUpdate")
    }
    public func revokeWebSession(sessionID: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "revokeWebSession")
    }
    public func signOutAccount() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "signOutAccount")
    }
    public func signBackInAccount() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "signBackInAccount")
    }
    public func unbindMesh() async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "unbindMesh")
    }
    public func deleteAccount(confirmEmail: String, confirmPhrase: String) async throws -> SettingsSuiteSnapshot {
        throw SettingsSuiteError.coreBindingNotAttached(operation: "deleteAccount")
    }
}

/// Deterministic actor-backed service for interactive previews, snapshots, and unit tests.
public actor PreviewSettingsSuiteService: SettingsSuiteServiceProtocol {
    private var state: SettingsSuiteSnapshot
    private var injectedMutationError: SettingsSuiteError?

    public init(initial: SettingsSuiteSnapshot = .sample()) {
        self.state = initial
    }

    public func setInjectedMutationError(_ error: SettingsSuiteError?) {
        self.injectedMutationError = error
    }

    private func ensureNoInjectedError() throws {
        if let injectedMutationError {
            throw injectedMutationError
        }
    }

    public func loadSnapshot() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        return state
    }

    public func updateAppearance(mode: AppearancePreference, palette: SettingsThemePaletteID) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.appearanceMode = mode
        state.selectedPalette = palette
        return state
    }

    public func setSyncComputerTheme(_ enabled: Bool) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.syncComputerTheme = enabled
        return state
    }

    public func setFontScale(_ scale: SettingsFontScalePreset) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.fontScale = scale
        return state
    }

    public func setLocale(_ locale: SettingsLocaleOption) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.locale = locale
        return state
    }

    public func moveNavigationTab(id: String, direction: Int) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        guard let index = state.navigationTabs.firstIndex(where: { $0.id == id }) else {
            return state
        }
        let target = index + direction
        guard state.navigationTabs.indices.contains(target) else { return state }
        state.navigationTabs.swapAt(index, target)
        return state
    }

    public func toggleNavigationTabVisibility(id: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        guard let index = state.navigationTabs.firstIndex(where: { $0.id == id }) else { return state }
        let current = state.navigationTabs[index]
        let visibleCount = state.navigationTabs.filter { !$0.isHidden }.count
        if !current.isHidden && visibleCount <= 1 {
            throw SettingsSuiteError.validationFailed(message: "At least one workspace tab must remain visible.")
        }
        state.navigationTabs[index] = SettingsNavigationTabItem(
            id: current.id,
            title: current.title,
            sfSymbol: current.sfSymbol,
            isHidden: !current.isHidden
        )
        return state
    }

    public func setProjectGrouping(_ mode: SettingsProjectGroupingMode) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.projectGrouping = mode
        return state
    }

    public func setReturnKeyBehavior(_ behavior: SettingsReturnKeyBehavior) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.returnKeyBehavior = behavior
        return state
    }

    public func setHostPromptSuggestions(_ enabled: Bool) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.hostPromptSuggestionsEnabled = enabled
        return state
    }

    public func setVoiceSettings(mode: SettingsVoiceInputMode, bluetoothHandsFree: Bool) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.voiceInputMode = mode
        state.bluetoothHandsFreeEnabled = bluetoothHandsFree
        return state
    }

    public func setDecisionAndFollowUp(
        privacy: NotificationPrivacyMode,
        decisionPush: Bool,
        followUp: SettingsFollowUpBehavior,
        autoSettle: Bool,
        toolVisibility: SettingsToolCallVisibility
    ) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.notificationPrivacy = privacy
        state.decisionPushEnabled = decisionPush
        state.followUpBehavior = followUp
        state.autoSettleThreadsEnabled = autoSettle
        state.toolCallVisibility = toolVisibility
        return state
    }

    public func signInProvider(_ provider: SettingsProviderKind) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.providerAccounts = state.providerAccounts.map { item in
            guard item.id == provider else { return item }
            return SettingsProviderAccountItem(
                id: item.id,
                accountLabel: "jun@goat.dev",
                defaultModelLabel: item.defaultModelLabel,
                authState: .signedIn
            )
        }
        return state
    }

    public func moveBackupModel(id: String, direction: Int) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        guard let index = state.backupModels.firstIndex(where: { $0.id == id }) else { return state }
        let target = index + direction
        guard state.backupModels.indices.contains(target) else { return state }
        state.backupModels.swapAt(index, target)
        return state
    }

    public func updateGoatBot(
        homeHostID: String,
        proactiveCadence: SettingsBotProactiveCadence,
        alertLevel: SettingsBotAlertLevel
    ) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.goatBotHomeHostID = homeHostID
        state.goatBotProactiveCadence = proactiveCadence
        state.goatBotAlertLevel = alertLevel
        return state
    }

    public func resetBotMemory() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.memoryEntryCount = max(0, state.memoryEntryCount - 12)
        return state
    }

    public func connectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.channels = state.channels.map { item in
            guard item.id == platform else { return item }
            let workspace = platform == .telegram ? "@goat_ops_bot" : (item.workspaceLabel == "Not connected" ? "GOAT Workspace" : item.workspaceLabel)
            return SettingsChannelConnectionItem(
                id: platform,
                isConnected: true,
                workspaceLabel: workspace,
                transportSummary: platform == .telegram ? "Bot API · Direct messages" : item.transportSummary
            )
        }
        return state
    }

    public func disconnectChannel(_ platform: SettingsChannelPlatform) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.channels = state.channels.map { item in
            guard item.id == platform else { return item }
            return SettingsChannelConnectionItem(
                id: platform,
                isConnected: false,
                workspaceLabel: "Not connected",
                transportSummary: "Disconnected"
            )
        }
        return state
    }

    public func setConnectorAccess(connectorID: String, level: SettingsConnectorAccessLevel) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.connectors = state.connectors.map { item in
            guard item.id == connectorID else { return item }
            return SettingsConnectorItem(
                id: item.id,
                name: item.name,
                categoryLabel: item.categoryLabel,
                accessLevel: level,
                enforcesDraftToSend: item.enforcesDraftToSend
            )
        }
        return state
    }

    public func resolveToolApproval(approvalID: String, approvalHash: String, approved: Bool) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        let trimmedHash = approvalHash.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let existing = state.pendingToolApprovals.first(where: { $0.id == approvalID }) else {
            throw SettingsSuiteError.validationFailed(message: "Tool approval request no longer exists.")
        }
        if approved {
            guard !trimmedHash.isEmpty, existing.hasValidApprovalHash, existing.approvalHash == trimmedHash else {
                throw SettingsSuiteError.validationFailed(message: "Approval payload hash is missing or changed since preview.")
            }
            guard existing.hasCompleteDraftPreview else {
                throw SettingsSuiteError.validationFailed(message: "Draft-to-Send approval cannot be approved without recipients, subject, and preview.")
            }
        } else if existing.hasValidApprovalHash && existing.approvalHash != trimmedHash {
            throw SettingsSuiteError.validationFailed(message: "Approval payload changed since preview. Refresh before denying.")
        }
        state.pendingToolApprovals.removeAll { $0.id == approvalID }
        return state
    }

    public func setScheduledTaskEnabled(taskID: String, enabled: Bool) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.scheduledTasks = state.scheduledTasks.map { task in
            guard task.id == taskID else { return task }
            return SettingsScheduledTaskItem(
                id: task.id,
                title: task.title,
                scheduleLabel: task.scheduleLabel,
                hostLabel: task.hostLabel,
                lastRunSummary: enabled ? task.lastRunSummary : "Disabled",
                isEnabled: enabled,
                isPaused: enabled ? task.isPaused : false
            )
        }
        return state
    }

    public func setScheduledTaskPaused(taskID: String, paused: Bool) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.scheduledTasks = state.scheduledTasks.map { task in
            guard task.id == taskID else { return task }
            return SettingsScheduledTaskItem(
                id: task.id,
                title: task.title,
                scheduleLabel: task.scheduleLabel,
                hostLabel: task.hostLabel,
                lastRunSummary: paused ? "Paused" : "Active",
                isEnabled: task.isEnabled,
                isPaused: paused
            )
        }
        return state
    }

    public func runScheduledTaskNow(taskID: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.scheduledTasks = state.scheduledTasks.map { task in
            guard task.id == taskID else { return task }
            return SettingsScheduledTaskItem(
                id: task.id,
                title: task.title,
                scheduleLabel: task.scheduleLabel,
                hostLabel: task.hostLabel,
                lastRunSummary: "Ran just now · Succeeded",
                isEnabled: true,
                isPaused: false
            )
        }
        return state
    }

    public func updateMemoryV2(
        retention: SettingsMemoryRetentionPolicy,
        captureScope: SettingsMemoryCaptureScope,
        model: SettingsMemoryModelOption,
        conflictStrategy: SettingsMemoryConflictStrategy
    ) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.memoryRetention = retention
        state.memoryCaptureScope = captureScope
        state.memoryModel = model
        state.memoryConflictStrategy = conflictStrategy
        return state
    }

    public func clearMemoryV2() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.memoryEntryCount = 0
        state.memoryStorageBytes = 0
        return state
    }

    public func setDefaultExecutionHost(hostID: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.defaultExecutionHostID = hostID
        return state
    }

    public func revokeMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.meshDevices = state.meshDevices.map { device in
            guard device.id == deviceID else { return device }
            return SettingsMeshDeviceItem(
                id: device.id,
                name: device.name,
                platformLabel: device.platformLabel,
                lastSeenLabel: "Revoked",
                isCurrentDevice: device.isCurrentDevice,
                isRevoked: true
            )
        }
        return state
    }

    public func restoreMeshDevice(deviceID: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.meshDevices = state.meshDevices.map { device in
            guard device.id == deviceID else { return device }
            return SettingsMeshDeviceItem(
                id: device.id,
                name: device.name,
                platformLabel: device.platformLabel,
                lastSeenLabel: "Restored just now",
                isCurrentDevice: device.isCurrentDevice,
                isRevoked: false
            )
        }
        return state
    }

    public func updateServerControls(
        workspaceMode: SettingsWorkspaceEnvMode,
        runtimeMode: SettingsDefaultRuntimeMode,
        autoPull: Bool,
        includeCoAuthors: Bool,
        streamingMode: SettingsResponseStreamingMode
    ) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.defaultWorkspaceEnvMode = workspaceMode
        state.defaultRuntimeMode = runtimeMode
        state.autoPullOnNewThread = autoPull
        state.includeAgentCoAuthors = includeCoAuthors
        state.responseStreamingMode = streamingMode
        return state
    }

    public func clearEnvironmentCache(environmentID: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.environmentCaches = state.environmentCaches.map { cache in
            guard cache.id == environmentID else { return cache }
            return SettingsEnvironmentCacheItem(
                id: cache.id,
                environmentLabel: cache.environmentLabel,
                offlineThreadsBytes: 0,
                renderCacheBytes: 0,
                mediaThumbnailBytes: 0
            )
        }
        state.lastCacheClearedLabel = "Cleared just now"
        return state
    }

    public func clearAllClientCaches() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.environmentCaches = state.environmentCaches.map { cache in
            SettingsEnvironmentCacheItem(
                id: cache.id,
                environmentLabel: cache.environmentLabel,
                offlineThreadsBytes: 0,
                renderCacheBytes: 0,
                mediaThumbnailBytes: 0
            )
        }
        state.lastCacheClearedLabel = "All caches cleared just now"
        return state
    }

    public func checkForAppUpdate() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.updateStatusLabel = "Up to date"
        return state
    }

    public func revokeWebSession(sessionID: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        let remaining = state.account.activeSessions.filter { $0.id != sessionID }
        state.account = SettingsSuiteAccountProfile(
            isSignedIn: state.account.isSignedIn,
            displayName: state.account.displayName,
            email: state.account.email,
            authProviderLabel: state.account.authProviderLabel,
            accountID: state.account.accountID,
            planTierLabel: state.account.planTierLabel,
            relayHostLabel: state.account.relayHostLabel,
            meshBound: state.account.meshBound,
            activeRunsCount: state.account.activeRunsCount,
            deletionPending: state.account.deletionPending,
            activeSessions: remaining,
            deletionSteps: state.account.deletionSteps
        )
        return state
    }

    public func signOutAccount() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.account = SettingsSuiteAccountProfile(
            isSignedIn: false,
            displayName: state.account.displayName,
            email: state.account.email,
            authProviderLabel: state.account.authProviderLabel,
            accountID: state.account.accountID,
            planTierLabel: state.account.planTierLabel,
            relayHostLabel: state.account.relayHostLabel,
            meshBound: state.account.meshBound,
            activeRunsCount: 0,
            deletionPending: false,
            activeSessions: [],
            deletionSteps: []
        )
        return state
    }

    public func signBackInAccount() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        let sampleAccount = SettingsSuiteSnapshot.sample().account
        state.account = SettingsSuiteAccountProfile(
            isSignedIn: true,
            displayName: state.account.displayName,
            email: state.account.email,
            authProviderLabel: state.account.authProviderLabel,
            accountID: state.account.accountID,
            planTierLabel: state.account.planTierLabel,
            relayHostLabel: state.account.relayHostLabel,
            meshBound: true,
            activeRunsCount: 0,
            deletionPending: false,
            activeSessions: sampleAccount.activeSessions,
            deletionSteps: []
        )
        return state
    }

    public func unbindMesh() async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        state.account = SettingsSuiteAccountProfile(
            isSignedIn: false,
            displayName: state.account.displayName,
            email: state.account.email,
            authProviderLabel: state.account.authProviderLabel,
            accountID: state.account.accountID,
            planTierLabel: state.account.planTierLabel,
            relayHostLabel: state.account.relayHostLabel,
            meshBound: false,
            activeRunsCount: 0,
            deletionPending: state.account.deletionPending,
            activeSessions: [],
            deletionSteps: state.account.deletionSteps
        )
        return state
    }

    public func deleteAccount(confirmEmail: String, confirmPhrase: String) async throws -> SettingsSuiteSnapshot {
        try ensureNoInjectedError()
        guard confirmPhrase == AccountDeletionFormState.requiredPhrase else {
            throw SettingsSuiteError.validationFailed(
                message: "Type \"\(AccountDeletionFormState.requiredPhrase)\" exactly to confirm account deletion."
            )
        }
        let expected = state.account.email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !state.account.deletionPending && !expected.isEmpty &&
            confirmEmail.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(expected) != .orderedSame {
            throw SettingsSuiteError.validationFailed(
                message: "Entered email does not match \(expected)."
            )
        }

        state.account = SettingsSuiteAccountProfile(
            isSignedIn: false,
            displayName: state.account.displayName,
            email: state.account.email,
            authProviderLabel: state.account.authProviderLabel,
            accountID: state.account.accountID,
            planTierLabel: "Deleted",
            relayHostLabel: state.account.relayHostLabel,
            meshBound: false,
            activeRunsCount: 0,
            deletionPending: false,
            activeSessions: [],
            deletionSteps: [
                AccountDeletionStep(id: "cloud_account", label: "Cloud account", status: "Done"),
                AccountDeletionStep(id: "relay", label: "Relay access", status: "Done"),
                AccountDeletionStep(id: "push_tokens", label: "Push tokens", status: "Done"),
                AccountDeletionStep(id: "mesh_unbind", label: "Mesh binding", status: "Done"),
                AccountDeletionStep(id: "local_logout", label: "Local session", status: "Done"),
            ]
        )
        return state
    }
}
