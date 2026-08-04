import SwiftUI

/// DESIGN.md §4.3 — "Okke, who do you want to talk to?"
///
/// This screen sells the product, so it gets the most design attention
/// (HOVIO.md §9). The carousel itself lives in `CompanionCarousel`.
struct CompanionPickerView: View {
    @Bindable var model: OnboardingViewModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                Text("Okke, who do you want to talk to?")
                    .font(.hovio.headingLarge)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.center)
                Text("Select your companion's personality")
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.xl)

            CompanionCarousel(personas: model.personas, centredIndex: $model.centredIndex)

            detail
                .padding(.horizontal, Spacing.screen)
                .padding(.top, Spacing.lg)

            Spacer()

            Text("Swipe to select*")
                .font(.hovio.caption)
                .foregroundStyle(Color.inkSecondary)
                .padding(.bottom, Spacing.xs)

            PillButton(title: "Continue") {
                Task { await model.advanceFromCompanion() }
            }
            .disabled(model.centredPersona == nil || model.isSaving)
            .padding(.horizontal, Spacing.screen)
        }
        .padding(.bottom, Spacing.lg)
    }

    /// Crossfades with the centred orb rather than sliding — sliding text
    /// alongside rotating circles is too much movement at once (§8.5).
    @ViewBuilder
    private var detail: some View {
        if let persona = model.centredPersona {
            VStack(spacing: 2) {
                // The full stop is part of the rendering (§4.3).
                Text("\(persona.name).")
                    .font(.hovio.displayMedium)
                    .foregroundStyle(Color.ink)
                Text(persona.tagline)
                    .font(.hovio.headingSmall)
                    .foregroundStyle(Color.ink)
                Text("\u{201C}\(persona.sampleLine)\u{201D}")
                    .font(.hovio.body)
                    .foregroundStyle(Color.ink)
            }
            .multilineTextAlignment(.center)
            .id(persona.slug)
            .transition(.opacity)
            .hovioAnimation(Motion.fade, value: persona.slug)
        }
    }
}
