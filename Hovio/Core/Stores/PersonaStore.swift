import Foundation

/// The five companions, fetched once and cached.
///
/// Both the onboarding carousel and the profile switcher sheet read from here,
/// so changing companion mid-session doesn't refetch.
@MainActor
@Observable
final class PersonaStore {
    static let shared = PersonaStore()

    private(set) var personas: [Persona] = []
    private(set) var isLoading = false

    private init() {}

    func loadIfNeeded() async {
        guard personas.isEmpty, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        personas = (try? await APIClient.get("personas", as: [Persona].self)) ?? []
    }

    func persona(slug: String?) -> Persona? {
        guard let slug else { return nil }
        return personas.first { $0.slug == slug }
    }
}
