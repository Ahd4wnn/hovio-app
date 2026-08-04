import AuthenticationServices
import Foundation
import Supabase

/// What went wrong, in terms the UI can render.
///
/// DESIGN.md §4.1a: errors appear as `caption` text beneath the offending
/// field, never as an alert, and **a raw Supabase error string is never shown
/// to the user**. Mapping happens here so no view has to know what Supabase is.
enum AuthFailure: Equatable {
    case emailAlreadyRegistered
    case wrongPassword
    case emailNotConfirmed
    case weakPassword
    case invalidEmail
    case rateLimited
    case network
    case unknown

    /// Which field the message belongs under. `nil` sits beneath the form.
    enum Field { case email, password }

    var field: Field? {
        switch self {
        case .emailAlreadyRegistered, .emailNotConfirmed, .invalidEmail: .email
        case .wrongPassword, .weakPassword: .password
        case .rateLimited, .network, .unknown: nil
        }
    }

    var message: String {
        switch self {
        case .emailAlreadyRegistered: "That email already has an account. Try logging in."
        case .wrongPassword: "That password doesn't match. Try again or reset it."
        case .emailNotConfirmed: "Confirm your email first — check your inbox."
        case .weakPassword: "Pick a longer password — at least 8 characters."
        case .invalidEmail: "That doesn't look like an email address."
        case .rateLimited: "Too many attempts. Give it a minute and try again."
        case .network: "Couldn't connect. Check your connection and try again."
        case .unknown: "Something went wrong. Try again in a moment."
        }
    }
}

/// Provider-agnostic auth surface. Backed by Supabase email/password for now
/// (Apple Developer enrollment is pending — see HOVIO.md §9a). Swapping in
/// Sign in with Apple / Google later touches only this file.
@MainActor
@Observable
final class AuthManager {
    static let shared = AuthManager()

    private(set) var currentSession: Session?
    private(set) var isLoading = false
    private(set) var failure: AuthFailure?
    /// Set after a sign-up that Supabase answered without a session, meaning a
    /// confirmation email is on its way. Drives the sheet's state 3.
    private(set) var awaitingConfirmation = false

    private let client: SupabaseClient
    private let sessionKey = "hovio.session"
    private let appleSignIn = AppleSignInCoordinator()
    /// Completes once the Keychain session has been handed to the Supabase
    /// client. Awaited before any token is issued.
    private var restoreTask: Task<Void, Never>?

    private init() {
        client = SupabaseClient(supabaseURL: AppConfig.supabaseURL, supabaseKey: AppConfig.supabaseAnonKey)
        restoreSession()
    }

    var isSignedIn: Bool { currentSession != nil }

    /// A token that is actually valid *now*.
    ///
    /// Supabase access tokens last about an hour. Reading the cached one
    /// straight off the restored session meant every call started failing once
    /// it expired, with nothing to recover it — so the app sat on a blank
    /// screen until reinstall. `client.auth.session` refreshes when needed;
    /// the result is written back to the Keychain so the next cold start begins
    /// from a fresh token.
    ///
    /// If the refresh token itself is dead — revoked, or the account deleted —
    /// there is nothing left to recover, so sign out and let the user back in
    /// rather than retrying forever.
    var accessToken: String? {
        get async {
            // Never ask for a token before the restored session has reached the
            // client (see `restoreSession`).
            await restoreTask?.value
            do {
                let session = try await client.auth.session
                if session.accessToken != currentSession?.accessToken {
                    persist(session)
                }
                return session.accessToken
            } catch {
                await signOut()
                return nil
            }
        }
    }

    func clearFailure() { failure = nil }

    /// Must match a URL in Supabase → Authentication → URL Configuration →
    /// Redirect URLs, and the `hovio` scheme registered in `Info.plist`.
    static let oauthRedirect = URL(string: "hovio://login-callback")!

    // MARK: - OAuth

    /// Native Sign in with Apple, App Store guideline 4.8's preferred route.
    ///
    /// Goes through `ASAuthorizationController` rather than the browser flow, so
    /// the user gets the system sheet and Face ID instead of a web page. The ID
    /// token is exchanged with Supabase directly.
    ///
    /// Apple private-relay addresses (`@privaterelay.appleid.com`) arrive as
    /// ordinary emails and are stored as-is — nothing here special-cases them.
    ///
    /// Requires the Apple provider in Supabase to list the **bundle ID**
    /// (`com.hovio.app`) as an authorized client. That's separate from the
    /// Services ID the web flow uses.
    func signInWithApple() async {
        isLoading = true
        failure = nil
        defer { isLoading = false }
        do {
            let credential = try await appleSignIn.signIn()
            let session = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(
                    provider: .apple,
                    idToken: credential.idToken,
                    nonce: credential.nonce
                )
            )
            await handleNewSession(session)

            // Apple only ever sends the name on the *first* authorization, so
            // capture it now or it's gone for good.
            if let name = credential.fullName,
               let formatted = Self.displayName(from: name) {
                await ProfileStore.shared.update(ProfileUpdate(displayName: formatted))
            }
        } catch {
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            failure = Self.map(error)
        }
    }

    private static func displayName(from components: PersonNameComponents) -> String? {
        let formatted = PersonNameComponentsFormatter.localizedString(
            from: components, style: .default
        ).trimmingCharacters(in: .whitespaces)
        return formatted.isEmpty ? nil : formatted
    }

    /// Google, through the browser flow.
    ///
    /// Deliberately not the native Google SDK: `ASWebAuthenticationSession`
    /// needs no extra package, which keeps HOVIO.md §2's two-dependency rule
    /// intact for no meaningful loss.
    func signInWithProvider(_ provider: Provider) async {
        isLoading = true
        failure = nil
        defer { isLoading = false }
        do {
            let session = try await client.auth.signInWithOAuth(
                provider: provider,
                redirectTo: Self.oauthRedirect
            ) { session in
                // Don't reuse Safari's cookie jar: a shared device should not
                // silently sign in as whoever used it last.
                session.prefersEphemeralWebBrowserSession = true
            }
            await handleNewSession(session)
        } catch {
            // The user backing out of the browser sheet is a cancellation, not
            // a failure — showing an error for it would be wrong.
            if (error as NSError).code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                return
            }
            failure = Self.map(error)
        }
    }

    // TEMP: email/password is the stand-in provider until OAuth lands (§9a).
    // The sheet itself is permanent — only the provider behind it changes.
    func signUp(email: String, password: String) async {
        isLoading = true
        failure = nil
        defer { isLoading = false }
        do {
            let response = try await client.auth.signUp(email: email, password: password)
            if let session = response.session {
                // Confirmation is disabled on the project — straight in.
                await handleNewSession(session)
            } else {
                awaitingConfirmation = true
            }
        } catch {
            failure = Self.map(error)
        }
    }

    // TEMP: remove when OAuth lands (§9a).
    func signIn(email: String, password: String) async {
        isLoading = true
        failure = nil
        defer { isLoading = false }
        do {
            let session = try await client.auth.signIn(email: email, password: password)
            await handleNewSession(session)
        } catch {
            failure = Self.map(error)
        }
    }

    /// Supabase rate-limits confirmation email; the UI gates this behind a 60s
    /// countdown so a second tap produces a second email rather than an error.
    func resendConfirmation(email: String) async {
        do {
            try await client.auth.resend(email: email, type: .signup)
        } catch {
            failure = Self.map(error)
        }
    }

    func signOut() async {
        try? await client.auth.signOut()
        currentSession = nil
        awaitingConfirmation = false
        KeychainStore.delete(forKey: sessionKey)
    }

    // MARK: - Error mapping

    private static func map(_ error: Error) -> AuthFailure {
        if let authError = error as? AuthError {
            switch authError.errorCode {
            case .emailExists, .userAlreadyExists: return .emailAlreadyRegistered
            case .invalidCredentials: return .wrongPassword
            case .emailNotConfirmed: return .emailNotConfirmed
            case .weakPassword: return .weakPassword
            case .validationFailed: return .invalidEmail
            case .overEmailSendRateLimit, .overRequestRateLimit: return .rateLimited
            default: return .unknown
            }
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut,
                 .cannotFindHost, .cannotConnectToHost:
                return .network
            default:
                return .unknown
            }
        }
        return .unknown
    }

    // MARK: - Session persistence + backend provisioning

    private func restoreSession() {
        guard let data = KeychainStore.load(forKey: sessionKey),
              let session = try? JSONDecoder().decode(Session.self, from: data)
        else { return }
        currentSession = session

        // Hand the restored tokens back to the Supabase client. Without this it
        // starts up with no session of its own and cannot refresh anything —
        // which is what left expired tokens unrecoverable.
        //
        // Held as a task rather than fired and forgotten: the first API call
        // happens the moment the root view appears, and if it beat this the
        // client would have no session yet, throw, and sign the user out.
        restoreTask = Task {
            _ = try? await client.auth.setSession(
                accessToken: session.accessToken,
                refreshToken: session.refreshToken
            )
        }
    }

    private func persist(_ session: Session) {
        currentSession = session
        if let data = try? JSONEncoder().encode(session) {
            KeychainStore.save(data, forKey: sessionKey)
        }
    }

    private func handleNewSession(_ session: Session) async {
        persist(session)
        awaitingConfirmation = false
        await provisionBackend()
    }

    /// Creates the per-user DEK server-side. Every encrypted endpoint 409s until
    /// this has run, so `APIClient` also retries through it on a 409.
    func provisionBackend() async {
        guard let token = await accessToken else { return }
        var request = URLRequest(url: AppConfig.apiBaseURL.appendingPathComponent("auth/provision"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["country_code": Locale.current.region?.identifier]
        request.httpBody = try? JSONEncoder().encode(body)
        _ = try? await URLSession.shared.data(for: request)
    }
}
