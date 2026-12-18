import Foundation

/// Fail-closed secret redactor for Diagnostics telemetry and exported support bundles.
///
/// Guarantees that raw Authorization headers (Bearer, Basic, Token, Digest, ApiKey, DPoP, custom),
/// JWTs, cookies, API keys, pair codes, signatures, passwords, single-token and user:pass URL
/// userinfo, wrapped/percent-encoded pairing links, vendor/GOAT tokens (`tskey-`, `AIza`, `sk-`,
/// `ghp_`, `goat_`), and full or truncated PEM private keys NEVER appear in displayed logs or
/// copied/exported diagnostics bundles.
///
/// All regular expressions are pre-compiled once as static constants. If any pattern ever fails to
/// compile, the engine fails closed rather than leaking raw text.
public enum DiagnosticsRedactor {
    public static let redactionMarker = "[REDACTED]"
    public static let failClosedRedactionMarker = "[REDACTED_REDACTION_ENGINE_FAILURE]"
    public static let defaultExportFilename = "goat2-diagnostics-redacted.txt"

    /// Pre-compiled redaction rule that fails closed if `regex` is `nil`.
    public struct CompiledRedactionRule: @unchecked Sendable {
        public let pattern: String
        public let replacement: String
        public let options: NSRegularExpression.Options
        internal let regex: NSRegularExpression?

        public init(
            pattern: String,
            replacement: String,
            options: NSRegularExpression.Options = []
        ) {
            self.pattern = pattern
            self.replacement = replacement
            self.options = options
            self.regex = try? NSRegularExpression(pattern: pattern, options: options)
        }

        public var isCompiled: Bool { regex != nil }
    }

    /// Pre-compiled residual secret detector that fails closed if `regex` is `nil`.
    public struct CompiledResidualPattern: @unchecked Sendable {
        public let pattern: String
        public let options: NSRegularExpression.Options
        internal let regex: NSRegularExpression?

        public init(
            pattern: String,
            options: NSRegularExpression.Options = []
        ) {
            self.pattern = pattern
            self.options = options
            self.regex = try? NSRegularExpression(pattern: pattern, options: options)
        }

        public var isCompiled: Bool { regex != nil }
    }

    private static let secretKeyAlternation =
        "access[_-]?token|refresh[_-]?token|auth[_-]?token|id[_-]?token|pairing[_-]?token|pairing[_-]?code|pair[_-]?code|client[_-]?secret|api[_-]?key|x-api-key|x-auth-token|private[_-]?key|signing[_-]?key|session[_-]?id|password|passwd|secret|token|cookie|session|sid|credential|dpop|jwt|authorization|proxy-authorization|auth|pen|signature|sig|code|key"

    private static let vendorTokenAlternation =
        #"(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{10,}|github_pat_[A-Za-z0-9_]{12,}|sk-[A-Za-z0-9_-]{12,}|AIza[0-9A-Za-z_-]{20,}|tskey-[A-Za-z0-9_-]{8,}|goat_(?:live|test|tok|pat|key|sec|auth|sess|pair)[A-Za-z0-9_-]{4,}|goat_[A-Za-z0-9_-]{12,}|xox[bpa]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}"#

    private static let compiledRules: [CompiledRedactionRule] = [
        // 1a. Complete PEM private key blocks (multiline, case-insensitive)
        CompiledRedactionRule(
            pattern: #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----"#,
            replacement: "[REDACTED_PRIVATE_KEY]",
            options: [.caseInsensitive]
        ),
        // 1b. Truncated PEM private key blocks missing an END marker
        CompiledRedactionRule(
            pattern: #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*$"#,
            replacement: "[REDACTED_PRIVATE_KEY]",
            options: [.caseInsensitive]
        ),
        // 2a. URL userinfo credentials with user:pass (scheme://user:pass@host)
        CompiledRedactionRule(
            pattern: #"([a-zA-Z][a-zA-Z0-9+.-]*://)([^/\s:@]+):([^/\s@]+)@"#,
            replacement: "$1[REDACTED]:[REDACTED]@",
            options: []
        ),
        // 2b. Single-token URL userinfo credentials (scheme://token@host)
        CompiledRedactionRule(
            pattern: #"([a-zA-Z][a-zA-Z0-9+.-]*://)(?!\[REDACTED\](?::\[REDACTED\])?@)([^/\s:@]+)@"#,
            replacement: "$1[REDACTED]@",
            options: []
        ),
        // 3. Wrapped pairingUrl at any percent-encoding depth (mirrors v1 fatal-error-log.ts)
        CompiledRedactionRule(
            pattern: #"((?:\b|%(?:25)*(?:3F|26|23|3B|20))pairing[_-]?url(?:=|%(?:25)*3D))[^\s&"'`]+"#,
            replacement: "$1[REDACTED]",
            options: [.caseInsensitive]
        ),
        // 4a. Quoted Authorization / Proxy-Authorization JSON or key-value fields (any scheme)
        CompiledRedactionRule(
            pattern: #"(["']?(?:proxy-)?authorization["']?\s*[:=]\s*)(["'])[^"'\r\n]*\2"#,
            replacement: "$1$2[REDACTED]$2",
            options: [.caseInsensitive]
        ),
        // 4b. Unquoted Authorization / Proxy-Authorization headers (Bearer, Basic, Token, Digest, ApiKey, AWS4, custom)
        CompiledRedactionRule(
            pattern: #"(\b(?:proxy-)?authorization\s*[:=]\s*)[^\r\n]+"#,
            replacement: "$1[REDACTED]",
            options: [.caseInsensitive]
        ),
        // 5. Standalone Bearer / Basic / DPoP / ApiKey credentials (including %20-encoded space)
        CompiledRedactionRule(
            pattern: #"\b(bearer|basic|dpop|apikey)(?:\s+|%(?:25)*20)(?!\[REDACTED\])[A-Za-z0-9._~+/=-]{4,}"#,
            replacement: "$1 [REDACTED]",
            options: [.caseInsensitive]
        ),
        // 6a. Quoted Cookie / Set-Cookie fields
        CompiledRedactionRule(
            pattern: #"(["']?(?:set-)?cookie["']?\s*[:=]\s*)(["'])[^"'\r\n]*\2"#,
            replacement: "$1$2[REDACTED]$2",
            options: [.caseInsensitive]
        ),
        // 6b. Unquoted Cookie / Set-Cookie headers
        CompiledRedactionRule(
            pattern: #"\b((?:set-)?cookie\s*[:=]\s*)[^\r\n]+"#,
            replacement: "$1[REDACTED]",
            options: [.caseInsensitive]
        ),
        // 7. Quoted JSON / key-value secret fields (includes code, pair_code, pairCode, sig, signature, key, etc.)
        CompiledRedactionRule(
            pattern: #"(["']?\b(?:\#(secretKeyAlternation))\b["']?\s*[:=]\s*)(["'])[^"'\r\n]*\2"#,
            replacement: "$1$2[REDACTED]$2",
            options: [.caseInsensitive]
        ),
        // 8. Unquoted key-value, JSON numbers, & URL query params including multi-depth %3F/%26/%23/%3B/%20 & %3D
        CompiledRedactionRule(
            pattern: #"((?:\b|["']|%(?:25)*(?:3F|26|23|3B|20))(?:\#(secretKeyAlternation))\b["']?(?:\s*[:=]\s*|%(?:25)*3D))(?:(?!%(?:25)*(?:26|23))[^\s&;,#"'\r\n\}\]])+"#,
            replacement: "$1[REDACTED]",
            options: [.caseInsensitive]
        ),
        // 9. Vendor & platform token prefixes (matched without fragile leading \b so %3D/%20 prefixes cannot bypass)
        CompiledRedactionRule(
            pattern: vendorTokenAlternation,
            replacement: "[REDACTED]",
            options: []
        ),
        // 10. Three-part JWT strings (matched without fragile leading \b)
        CompiledRedactionRule(
            pattern: #"eyJ[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{4,}"#,
            replacement: "[REDACTED]",
            options: []
        ),
    ]

    private static let compiledResidualPatterns: [CompiledResidualPattern] = [
        CompiledResidualPattern(pattern: #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----"#, options: [.caseInsensitive]),
        CompiledResidualPattern(pattern: #"eyJ[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{4,}"#, options: []),
        CompiledResidualPattern(
            pattern: #"\b(?:proxy-)?authorization["']?\s*[:=]\s*["']?(?!\[REDACTED\])[^\s"'\r\n]+"#,
            options: [.caseInsensitive]
        ),
        CompiledResidualPattern(
            pattern: #"\b(?:bearer|basic|dpop|apikey)(?:\s+|%(?:25)*20)(?!\[REDACTED\])[A-Za-z0-9._~+/=-]{4,}"#,
            options: [.caseInsensitive]
        ),
        CompiledResidualPattern(pattern: #"(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{10,}"#, options: []),
        CompiledResidualPattern(pattern: #"github_pat_[A-Za-z0-9_]{12,}"#, options: []),
        CompiledResidualPattern(pattern: #"sk-[A-Za-z0-9_-]{12,}"#, options: []),
        CompiledResidualPattern(pattern: #"AIza[0-9A-Za-z_-]{20,}"#, options: []),
        CompiledResidualPattern(pattern: #"tskey-[A-Za-z0-9_-]{8,}"#, options: []),
        CompiledResidualPattern(
            pattern: #"goat_(?:live|test|tok|pat|key|sec|auth|sess|pair)[A-Za-z0-9_-]{4,}|goat_[A-Za-z0-9_-]{12,}"#,
            options: []
        ),
        CompiledResidualPattern(pattern: #"xox[bpa]-[A-Za-z0-9-]{10,}"#, options: []),
        CompiledResidualPattern(pattern: #"AKIA[0-9A-Z]{16}"#, options: []),
        CompiledResidualPattern(
            pattern: #"[a-zA-Z][a-zA-Z0-9+.-]*://(?!\[REDACTED\](?::\[REDACTED\])?@)[^/\s@]+@"#,
            options: []
        ),
    ]

    /// True if any pre-compiled static redaction or residual pattern failed to compile.
    public static let hasCompilationFailure: Bool =
        compiledRules.contains(where: { !$0.isCompiled })
            || compiledResidualPatterns.contains(where: { !$0.isCompiled })

    public static var compiledRuleCount: Int { compiledRules.count }
    public static var compiledResidualPatternCount: Int { compiledResidualPatterns.count }

    /// Deterministically scrubs all sensitive values from arbitrary text.
    /// Fails closed if any pre-compiled pattern failed to compile.
    public static func redact(_ rawText: String) -> String {
        redact(rawText, using: compiledRules)
    }

    /// Evaluates redaction using an explicit pre-compiled rule set; fails closed if any rule failed compilation.
    public static func redact(_ rawText: String, using rules: [CompiledRedactionRule]) -> String {
        guard !rules.contains(where: { !$0.isCompiled }) else {
            return failClosedRedactionMarker
        }
        var current = rawText
        for rule in rules {
            guard let regex = rule.regex else {
                return failClosedRedactionMarker
            }
            let range = NSRange(current.startIndex..<current.endIndex, in: current)
            current = regex.stringByReplacingMatches(
                in: current,
                options: [],
                range: range,
                withTemplate: rule.replacement
            )
        }
        return current
    }

    /// Returns `true` if `text` still contains a high-confidence unredacted credential pattern,
    /// or if any residual pattern failed to compile (fail-closed).
    public static func containsResidualSecret(_ text: String) -> Bool {
        containsResidualSecret(text, using: compiledResidualPatterns)
    }

    /// Evaluates residual secret detection using an explicit pattern set; fails closed if any pattern failed compilation.
    public static func containsResidualSecret(
        _ text: String,
        using patterns: [CompiledResidualPattern]
    ) -> Bool {
        guard !patterns.contains(where: { !$0.isCompiled }) else {
            return true
        }
        for entry in patterns {
            guard let regex = entry.regex else {
                return true
            }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if regex.firstMatch(in: text, options: [], range: range) != nil {
                return true
            }
        }
        return false
    }

    /// Redacts and verifies that zero high-confidence raw secrets survive; fails closed otherwise.
    public static func safeRedactedExport(_ rawText: String) throws -> String {
        try safeRedactedExport(
            rawText,
            usingRules: compiledRules,
            residualPatterns: compiledResidualPatterns
        )
    }

    /// Testable fail-closed export pipeline verifying compilation health, redaction, and residual scan.
    public static func safeRedactedExport(
        _ rawText: String,
        usingRules rules: [CompiledRedactionRule],
        residualPatterns: [CompiledResidualPattern]
    ) throws -> String {
        guard !rules.contains(where: { !$0.isCompiled }),
              !residualPatterns.contains(where: { !$0.isCompiled }) else {
            throw M4CServiceError.redactionFailed(
                reason: "Diagnostics export blocked: redaction engine regex compilation failed (fail-closed)."
            )
        }
        let scrubbed = redact(rawText, using: rules)
        if scrubbed == failClosedRedactionMarker || containsResidualSecret(scrubbed, using: residualPatterns) {
            throw M4CServiceError.redactionFailed(
                reason: "Diagnostics export blocked: residual credential pattern detected after redaction."
            )
        }
        return scrubbed
    }

    /// Sanitizes an export filename to strict safe ASCII characters with no path traversal,
    /// percent-encoded traversal, query/fragment smuggling, or embedded credentials.
    public static func sanitizeFilename(_ rawFilename: String) -> String {
        guard !hasCompilationFailure else {
            return defaultExportFilename
        }
        let lowered = rawFilename.lowercased()
        if lowered.contains("%2e") || lowered.contains("%2f") || lowered.contains("%5c") {
            return defaultExportFilename
        }
        // Strip query/fragment before taking filename component so ?token=... never leaks into filename
        let withoutQuery = rawFilename
            .split(whereSeparator: { $0 == "?" || $0 == "#" })
            .first
            .map(String.init) ?? ""
        let base = withoutQuery
            .replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/")
            .last
            .map(String.init) ?? ""
        let scrubbed = redact(base)
        if scrubbed == failClosedRedactionMarker || containsResidualSecret(scrubbed) {
            return defaultExportFilename
        }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
        let filtered = String(scrubbed.unicodeScalars.filter { allowed.contains($0) })
        let trimmed = filtered.trimmingCharacters(in: CharacterSet(charactersIn: ".-"))
        if trimmed.isEmpty
            || filtered.hasPrefix(".")
            || filtered.contains("..")
            || filtered.hasSuffix(".") {
            return defaultExportFilename
        }
        return String(filtered.prefix(96))
    }
}
