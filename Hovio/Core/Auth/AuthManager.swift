import Foundation
import Supabase

/// Provider-agnostic auth surface. Backed by Supabase email/password for now
/// (Apple Developer enrollment is pending — see HOVIO.md §9a). Swapping in
/// Sign in with Apple / Google later touches only this file.
@MainActor
@Observable
final class AuthManager {
    static let shared = AuthManager()

    private(set) var currentSession: Session?
    private(set) var isLoading = false
    private(set) var lastMessage: String?

    private let client: SupabaseClient
    private let sessionKey = "hovio.session"

    private init() {
        client = SupabaseClient(supabaseURL: AppConfig.supabaseURL, supabaseKey: AppConfig.supabaseAnonKey)
        restoreSession()
    }

    var isSignedIn: Bool { currentSession != nil }

    // TEMP: remove when OAuth lands — email/password is the stand-in provider until then.
    func signUp(email: String, password: String) async {
        isLoading = true
        lastMessage = nil
        defer { isLoading = false }
        do {
            let response = try await client.auth.signUp(email: email, password: password)
            if let session = response.session {
                await handleNewSession(session)
            } else {
                lastMessage = "Check your email to confirm your account, then sign in."
            }
        } catch {
            lastMessage = error.localizedDescription
        }
    }

    // TEMP: remove when OAuth lands — email/password is the stand-in provider until then.
    func signIn(email: String, password: String) async {
        isLoading = true
        lastMessage = nil
        defer { isLoading = false }
        do {
            let session = try await client.auth.signIn(email: email, password: password)
            await handleNewSession(session)
        } catch {
            lastMessage = error.localizedDescription
        }
    }

    func signOut() async {
        try? await client.auth.signOut()
        currentSession = nil
        KeychainStore.delete(forKey: sessionKey)
    }

    // MARK: - Session persistence + backend provisioning

    private func restoreSession() {
        guard let data = KeychainStore.load(forKey: sessionKey) else { return }
        currentSession = try? JSONDecoder().decode(Session.self, from: data)
    }

    private func handleNewSession(_ session: Session) async {
        currentSession = session
        if let data = try? JSONEncoder().encode(session) {
            KeychainStore.save(data, forKey: sessionKey)
        }
        await provisionBackend(session: session)
    }

    private func provisionBackend(session: Session) async {
        var request = URLRequest(url: AppConfig.apiBaseURL.appendingPathComponent("auth/provision"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["country_code": Locale.current.region?.identifier]
        request.httpBody = try? JSONEncoder().encode(body)
        _ = try? await URLSession.shared.data(for: request)
    }
}
