import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

/// Bridges `ASAuthorizationController`'s delegate callbacks into async/await.
///
/// Used instead of SwiftUI's `SignInWithAppleButton` because DESIGN.md §4.1
/// specifies the button's own styling — black `PillButton`, height 56, radius
/// 28 — and the system button doesn't allow that. Driving the controller
/// directly keeps the visual design and stays within Apple's HIG rules.
@MainActor
final class AppleSignInCoordinator: NSObject {
    struct Credential {
        let idToken: String
        /// The *raw* nonce. Apple receives its SHA-256; Supabase needs the
        /// original to verify the `nonce` claim inside the ID token.
        let nonce: String
        let fullName: PersonNameComponents?
    }

    private var continuation: CheckedContinuation<Credential, Error>?
    private var rawNonce: String?

    func signIn() async throws -> Credential {
        let nonce = Self.randomNonce()
        rawNonce = nonce

        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    // MARK: - Nonce

    /// Ties the ID token to this specific request so a token captured elsewhere
    /// can't be replayed against us.
    private static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        return String(bytes.map { charset[Int($0) % charset.count] })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        defer { continuation = nil }
        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8),
            let nonce = rawNonce
        else {
            continuation?.resume(throwing: ASAuthorizationError(.failed))
            return
        }
        continuation?.resume(
            returning: Credential(idToken: idToken, nonce: nonce, fullName: credential.fullName)
        )
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        defer { continuation = nil }
        continuation?.resume(throwing: error)
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        return scene?.keyWindow ?? ASPresentationAnchor()
    }
}
