import Foundation

// Wave 12E-iOS prompt links. RED-FIRST SKELETON: API only; the implementation lands in the next commit.

public struct LinkedPrompt: Sendable, Equatable, Hashable {
    public let text: String
    public let hiddenCharacters: Int

    public init(text: String, hiddenCharacters: Int) {
        self.text = text
        self.hiddenCharacters = hiddenCharacters
    }
}

public struct PromptLinkRepository: Sendable, Equatable, Hashable {
    public let owner: String
    public let name: String

    public init(owner: String, name: String) {
        self.owner = owner
        self.name = name
    }

    public var fullName: String { "\(owner)/\(name)" }
}

public struct PromptLinkPullRequest: Sendable, Equatable, Hashable {
    public let repository: PromptLinkRepository
    public let number: Int

    public init(repository: PromptLinkRepository, number: Int) {
        self.repository = repository
        self.number = number
    }

    public var url: String { "" }
}

public enum NewThreadLink: Sendable, Equatable {
    case new(prompt: LinkedPrompt, repository: PromptLinkRepository?, provider: String?, model: String?)
    case pullRequest(PromptLinkPullRequest, prompt: LinkedPrompt?)
}

public struct PromptLinkError: Error, Sendable, Equatable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }
}

public enum PromptLinkTarget: Sendable, Equatable {
    case newThread(NewThreadLink)
    case threadPrompt(environmentID: String, threadID: String, prompt: LinkedPrompt?)
    case threadReference(threadID: String)
}

public enum PromptLinkResolution: Sendable, Equatable {
    case resolved(PromptLinkTarget)
    case failed(message: String)
    case notHandled
}

public enum PromptLinkDraftAction: String, Sendable, Equatable {
    case fill
    case keep
    case ask
}

public enum PromptLinksResolver {
    public static let maxPromptLength = 8_000
    public static let legacyHostedOrigin = "https://app.t3.codes"
    public static let productionScheme = "goat2"
    public static let threadLinkProtocols = ["goat-thread", "t3-thread"]
    public static let promptLinkParamKeys = ["prompt", "repo", "pr", "provider", "model"]
    public static let noticeTitle = "Prompt from a link"

    public static func sanitize(_ raw: String) -> LinkedPrompt { LinkedPrompt(text: raw, hiddenCharacters: 0) }
    public static func parseRepository(_ value: String) -> PromptLinkRepository? { nil }
    public static func parsePullRequest(_ value: String) -> PromptLinkPullRequest? { nil }
    public static func parseNewThreadLink(query: String) -> Result<NewThreadLink, PromptLinkError> { .failure(PromptLinkError("")) }
    public static func parseThreadLinkPrompt(query: String) -> Result<LinkedPrompt?, PromptLinkError> { .success(nil) }
    public static func withoutPromptLinkParams(query: String) -> String { query }
    public static func searchFromParams(_ params: [String: [String]], keys: [String] = promptLinkParamKeys) -> String? { nil }
    public static func buildNewThreadLink(prompt: String, repository: PromptLinkRepository? = nil, provider: String? = nil, model: String? = nil, origin: String? = nil) -> String { "" }
    public static func appPath(_ value: String, hostedAppURL: String? = nil) -> String? { nil }
    public static func deepLink(appPath: String, scheme: String = productionScheme) -> String { "" }
    public static func parseThreadLinkHref(_ href: String) -> String? { nil }
    public static func formatThreadLink(threadID: String, label: String, href: String? = nil) -> String { "" }
    public static func trimBareURL(_ candidate: String) -> String { candidate }
    public static func safeExternalURL(_ raw: String) -> String? { nil }
    public static func resolve(_ link: String, hostedAppURL: String? = nil) -> PromptLinkResolution { .notHandled }
    public static func notice(hiddenCharacters: Int, modelUnavailable: Bool = false, pullRequestUnavailable: Int? = nil) -> String { "" }
    public static func draftAction(currentText: String, prompt: String) -> PromptLinkDraftAction { .fill }
}
