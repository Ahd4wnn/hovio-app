import SwiftUI

/// One concern option. The slug is what lands in `profiles.concern_types`; the
/// waitlist sheet reuses the same vocabulary (§6).
struct Concern: Identifiable, Hashable {
    let slug: String
    let label: String
    var id: String { slug }

    static let all: [Concern] = [
        Concern(slug: "stress", label: "Stress"),
        Concern(slug: "sleep", label: "Sleep"),
        Concern(slug: "relationships", label: "Relationships"),
        Concern(slug: "work_or_study", label: "Work or study"),
        Concern(slug: "feeling_low", label: "Feeling low"),
        Concern(slug: "just_want_to_talk", label: "Just want to talk"),
    ]
}

@MainActor
@Observable
final class OnboardingViewModel {
    enum Step: Int, CaseIterable { case concerns, companion, name }

    var step: Step = .concerns
    var selectedConcerns: Set<String> = []
    var centredIndex = 0
    var displayName = ""
    var isSaving = false

    private let profiles = ProfileStore.shared
    private let personaStore = PersonaStore.shared

    var personas: [Persona] { personaStore.personas }
    var centredPersona: Persona? {
        personas.indices.contains(centredIndex) ? personas[centredIndex] : nil
    }

    /// Picks up where the user left off. Someone who quits partway through
    /// comes back to the setup screens — never to sign-up, and never stranded
    /// with `onboarding_completed = false` and no way forward (HOVIO.md §9).
    func start() async {
        await personaStore.loadIfNeeded()
        guard let profile = profiles.profile else { return }
        selectedConcerns = Set(profile.concernTypes ?? [])
        if let slug = profile.defaultPersona,
           let index = personas.firstIndex(where: { $0.slug == slug }) {
            centredIndex = index
        }
        displayName = profile.displayName ?? ""

        if profile.defaultPersona != nil {
            step = .name
        } else if !selectedConcerns.isEmpty {
            step = .companion
        }
    }

    func advanceFromConcerns() async {
        await save(ProfileUpdate(concernTypes: Array(selectedConcerns).sorted()))
        step = .companion
    }

    func advanceFromCompanion() async {
        guard let persona = centredPersona else { return }
        await save(ProfileUpdate(defaultPersona: persona.slug))
        step = .name
    }

    /// Skippable — an empty name leaves `display_name` null and still completes
    /// onboarding (§4.4).
    func finish() async {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        await save(ProfileUpdate(
            displayName: trimmed.isEmpty ? nil : trimmed,
            onboardingCompleted: true
        ))
    }

    func back() {
        guard let previous = Step(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    private func save(_ change: ProfileUpdate) async {
        isSaving = true
        defer { isSaving = false }
        await profiles.update(change)
    }
}

/// The three setup screens. Under 60 seconds end to end (HOVIO.md §9).
///
/// The header and the Continue button stay fixed; only the middle content
/// moves, sliding 24pt and crossfading (§8.6). Finishing does **not** get a
/// celebration — no confetti, no success screen. It transitions directly into
/// chat, because nothing here is an achievement.
struct OnboardingFlow: View {
    @State private var model = OnboardingViewModel()

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Onboarding", onBack: backAction)
                .padding(.top, Spacing.xs)

            ZStack {
                switch model.step {
                case .concerns:
                    ConcernsView(model: model).transition(slide)
                case .companion:
                    CompanionPickerView(model: model).transition(slide)
                case .name:
                    NameView(model: model).transition(slide)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.surface)
        .hovioAnimation(Motion.gentle, value: model.step)
        .task { await model.start() }
    }

    /// No chevron on the first screen — there's nothing behind it (§4.2).
    private var backAction: (() -> Void)? {
        guard model.step != .concerns else { return nil }
        return { model.back() }
    }

    private var slide: AnyTransition {
        .asymmetric(
            insertion: .offset(x: 24).combined(with: .opacity),
            removal: .offset(x: -24).combined(with: .opacity)
        )
    }
}
