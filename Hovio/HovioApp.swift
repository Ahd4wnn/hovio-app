import SwiftUI

@main
struct HovioApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                // Light mode only for v1 (DESIGN.md §1.4). Locked here rather
                // than left to the system — the design has no dark variant.
                .preferredColorScheme(.light)
                // Dynamic Type is supported up to accessibilityLarge (§2);
                // beyond that the pills clip their labels.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}

/// Routes between auth, onboarding and the tab bar.
///
/// Quitting mid-onboarding must land back on the setup screens, never on
/// sign-up and never stranded with `onboarding_completed = false` and no way
/// forward (HOVIO.md §9).
struct RootView: View {
    @State private var auth = AuthManager.shared
    @State private var profiles = ProfileStore.shared

    var body: some View {
        Group {
            if !auth.isSignedIn {
                LoginView()
            } else if let profile = profiles.profile {
                if profile.onboardingCompleted {
                    RootTabView()
                } else {
                    OnboardingFlow()
                }
            } else {
                // No skeleton loader — the app is fast enough that one would
                // just flash (§8.9).
                Color.surface.ignoresSafeArea()
            }
        }
        .hovioAnimation(Motion.gentle, value: auth.isSignedIn)
        .hovioAnimation(Motion.gentle, value: profiles.profile?.onboardingCompleted)
        .task(id: auth.isSignedIn) {
            if auth.isSignedIn {
                await profiles.load()
            } else {
                profiles.clear()
            }
        }
    }
}
