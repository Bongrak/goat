import Foundation

/// Parses repository change-request URLs into in-app `GoatRoute.pullRequest` destinations
/// matching RN `useOpenPullRequest.ts:26-42` / `pullRequestNavigation.ts`. Never falls back to Safari.
public enum ThreadGitPullRequestRouting {
    public struct ParsedChangeRequest: Sendable, Equatable, Hashable {
        public let repository: String
        public let number: Int

        public init(repository: String, number: Int) {
            self.repository = repository
            self.number = number
        }
    }

    /// Parses GitHub (`/owner/repo/pull/123`), GitLab (`/group/.../repo/-/merge_requests/123`),
    /// and Bitbucket (`/workspace/repo/pull-requests/123`) URLs into `(repository, number)`.
    public static func parseChangeRequestURL(_ rawURL: String) -> ParsedChangeRequest? {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { return nil }

        let segments = url.path
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        guard segments.count >= 4 else { return nil }

        // GitLab: /<group>[/<subgroup>...]/<repo>/-/merge_requests/<number>
        if let dashIndex = segments.firstIndex(of: "-"),
           dashIndex >= 2,
           dashIndex + 2 < segments.count,
           segments[dashIndex + 1] == "merge_requests",
           let number = Int(segments[dashIndex + 2]),
           number > 0 {
            let repo = segments[0..<dashIndex].joined(separator: "/")
            return ParsedChangeRequest(repository: repo, number: number)
        }

        // GitHub: /<owner>/<repo>/pull/<number>
        // Bitbucket: /<workspace>/<repo>/pull-requests/<number>
        if (segments[2] == "pull" || segments[2] == "pull-requests"),
           let number = Int(segments[3]),
           number > 0 {
            return ParsedChangeRequest(repository: "\(segments[0])/\(segments[1])", number: number)
        }

        return nil
    }

    /// Resolves the in-app `.pullRequest` route for the current branch's open PR or a linked PR URL.
    public static func route(
        thread: GoatThreadRef,
        status: ThreadGitStatusSnapshot?,
        urlOverride: String? = nil,
        repositoryOverride: String? = nil,
        numberOverride: Int? = nil,
        projectIdOverride: String? = nil
    ) -> GoatRoute? {
        let projectId = (projectIdOverride ?? status?.pr?.projectId ?? status?.projectId)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let projectId, !projectId.isEmpty else { return nil }

        if let repositoryOverride, !repositoryOverride.isEmpty,
           let numberOverride, numberOverride > 0 {
            return .pullRequest(
                environmentId: thread.environmentId,
                projectId: projectId,
                repository: repositoryOverride,
                number: numberOverride
            )
        }

        let candidateURL: String?
        if let urlOverride {
            candidateURL = urlOverride
        } else {
            guard status?.pr?.state == "open" else { return nil }
            if let repo = status?.pr?.repository?.trimmingCharacters(in: .whitespacesAndNewlines),
               !repo.isEmpty,
               let num = status?.pr?.number,
               num > 0 {
                return .pullRequest(
                    environmentId: thread.environmentId,
                    projectId: projectId,
                    repository: repo,
                    number: num
                )
            }
            candidateURL = status?.pr?.url
        }

        guard let candidateURL, let parsed = parseChangeRequestURL(candidateURL) else {
            return nil
        }
        return .pullRequest(
            environmentId: thread.environmentId,
            projectId: projectId,
            repository: parsed.repository,
            number: parsed.number
        )
    }

    /// Returns `true` only when `.pullRequest` is registered and can draw the resolved route.
    @MainActor
    public static func canOpen(route: GoatRoute?, navigator: GoatNavigator?) -> Bool {
        guard let route, let navigator else { return false }
        return navigator.registry.canDraw(route)
    }

    /// Returns `true` when `error` is `GoatCoreError.coreBindingNotAttached` (P7T2a-08).
    public static func isUnattachedClientError(_ error: any Error) -> Bool {
        if case .coreBindingNotAttached = error as? GoatCoreError {
            return true
        }
        return false
    }
}
