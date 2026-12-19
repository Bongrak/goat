import Foundation
#if os(iOS)
import AuthenticationServices
import UIKit

@MainActor
final class SettingsChannelAuthorization: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func authorize(_ url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] url, error in
                Task { @MainActor in
                    self?.session = nil
                    if let url { continuation.resume(returning: url) }
                    else { continuation.resume(throwing: error ?? GoatCoreError.rpcFailure(message: "Authentication cancelled")) }
                }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() {
                self.session = nil
                continuation.resume(throwing: GoatCoreError.rpcFailure(message: "Could not open authentication"))
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }
}
#else
@MainActor
final class SettingsChannelAuthorization {
    func authorize(_ url: URL, callbackScheme: String) async throws -> URL {
        throw GoatCoreError.rpcFailure(message: "System authentication unavailable")
    }
}
#endif
