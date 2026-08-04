import SwiftUI
import UIKit

/// DESIGN.md §4.7 — entirely serif.
struct ProfileView: View {
    @State private var profiles = ProfileStore.shared
    @State private var showSwitcher = false
    @State private var showWaitlist = false
    @State private var showHelp = false
    @State private var deleteStage = 0

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.lg) {
                VStack(spacing: 2) {
                    Text(profiles.profile?.displayName ?? "Your Name")
                        .font(.hovio.displayLarge)
                        .foregroundStyle(Color.ink)
                    Text(joinedLine)
                        .font(.hovio.caption)
                        .foregroundStyle(Color.inkSecondary)
                }

                Image("ProfileCard")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: Sizing.cardRadius + 4, style: .continuous))

                VStack(spacing: 0) {
                    row("Change AI Personality") { showSwitcher = true }
                    row("Join Waitlist for Hovio") { showWaitlist = true }
                    row("Privacy Policy") {
                        if let url = URL(string: "https://tryhovio.com/privacy") {
                            UIApplication.shared.open(url)
                        }
                    }
                    row("Help") { showHelp = true }
                    // Destructive, and confirmed twice (§4.7, HOVIO.md §9).
                    row(deleteStage == 0 ? "Delete Everything" : "Tap again to confirm",
                        isDestructive: true) {
                        if deleteStage == 0 {
                            deleteStage = 1
                        } else {
                            Task { await deleteEverything() }
                        }
                    }
                }
                .padding(.top, Spacing.xs)

                Spacer(minLength: Spacing.xl)

                VStack(spacing: 2) {
                    Text("HOVIO - PHASE 1")
                    Text("V 1.0.0")
                }
                .font(.hovio.caption)
                .foregroundStyle(Color.inkSecondary)
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.vertical, Spacing.md)
        }
        .background(Color.surface)
        .safeAreaInset(edge: .top) {
            ScreenHeader(title: "Your Profile")
                .padding(.top, Spacing.xs)
                .background(Color.surface)
        }
        .hovioAnimation(Motion.smooth, value: deleteStage)
        .sheet(isPresented: $showSwitcher) { CompanionSwitcherSheet() }
        .sheet(isPresented: $showWaitlist) { WaitlistSheet() }
        .sheet(isPresented: $showHelp) { HelpView() }
    }

    private var joinedLine: String {
        // `created_at` isn't returned by GET /account/profile, so this is the
        // best we can say until the endpoint exposes it.
        "Joined Hovio"
    }

    private func row(
        _ title: String,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.hovio.titleSerif)
                    .foregroundStyle(isDestructive ? Color.red : Color.ink)
                Spacer()
                Image(systemName: "arrow.right")
                    .font(.system(size: 16))
                    .foregroundStyle(isDestructive ? Color.red : Color.ink)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.border)
                    .frame(height: 1)
            }
        }
        .buttonStyle(.pressable)
    }

    private func deleteEverything() async {
        struct Confirm: Encodable { let confirm: Bool }
        _ = try? await APIClient.delete("account", body: Confirm(confirm: true), as: [String: Bool].self)
        await AuthManager.shared.signOut()
    }
}

/// DESIGN.md §5 — the companion switcher lives here, not in the chat header.
struct CompanionSwitcherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var personas = PersonaStore.shared
    @State private var profiles = ProfileStore.shared
    @State private var centredIndex = 0

    var body: some View {
        VStack(spacing: Spacing.lg) {
            ScreenHeader(title: "Change AI Personality") { dismiss() }
                .padding(.top, Spacing.md)

            CompanionCarousel(personas: personas.personas, centredIndex: $centredIndex)

            if personas.personas.indices.contains(centredIndex) {
                let persona = personas.personas[centredIndex]
                VStack(spacing: 2) {
                    Text("\(persona.name).")
                        .font(.hovio.displayMedium)
                        .foregroundStyle(Color.ink)
                    Text(persona.tagline)
                        .font(.hovio.headingSmall)
                        .foregroundStyle(Color.ink)
                    // An example of how they actually speak — the tagline
                    // describes them, this shows them.
                    Text("\u{201C}\(persona.sampleLine)\u{201D}")
                        .font(.hovio.body)
                        .foregroundStyle(Color.ink)
                }
                .padding(.horizontal, Spacing.screen)
                .multilineTextAlignment(.center)
                .id(persona.slug)
                .transition(.opacity)
                .hovioAnimation(Motion.fade, value: persona.slug)
            }

            Spacer()

            PillButton(title: "Use this companion") {
                guard personas.personas.indices.contains(centredIndex) else { return }
                let slug = personas.personas[centredIndex].slug
                Task {
                    await profiles.update(ProfileUpdate(defaultPersona: slug))
                    dismiss()
                }
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.lg)
        }
        .background(Color.surface)
        .task {
            await personas.loadIfNeeded()
            if let slug = profiles.profile?.defaultPersona,
               let index = personas.personas.firstIndex(where: { $0.slug == slug }) {
                centredIndex = index
            }
        }
    }
}
