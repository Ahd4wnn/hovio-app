import Foundation

/// The signed-in user's profile. Root routing reads `onboardingCompleted` from
/// here to decide between the setup screens and the tab bar.
@MainActor
@Observable
final class ProfileStore {
    static let shared = ProfileStore()

    private(set) var profile: Profile?
    private(set) var isLoading = false
    private(set) var loadFailed = false

    private init() {}

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        loadFailed = false
        defer { isLoading = false }
        do {
            profile = try await APIClient.get("account/profile", as: Profile.self)
        } catch {
            loadFailed = true
        }
    }

    /// Sends only the keys being changed. The server drops `null`s, so omitted
    /// fields stay as they are — but a field also can't be cleared this way.
    @discardableResult
    func update(_ change: ProfileUpdate) async -> Bool {
        do {
            profile = try await APIClient.patch("account/profile", body: change, as: Profile.self)
            return true
        } catch {
            return false
        }
    }

    func clear() {
        profile = nil
        loadFailed = false
    }
}
