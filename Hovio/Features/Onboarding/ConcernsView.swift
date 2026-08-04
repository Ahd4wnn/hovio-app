import SwiftUI

/// DESIGN.md §4.2 — "What brings you here?"
struct ConcernsView: View {
    @Bindable var model: OnboardingViewModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: Spacing.xs) {
                Text("What brings you here?")
                    .font(.hovio.headingLarge)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.center)
                Text("You may select one, or more")
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
            }
            .padding(.bottom, Spacing.md)

            VStack(spacing: Spacing.xs) {
                ForEach(Concern.all) { concern in
                    SelectablePill(
                        title: concern.label,
                        isSelected: model.selectedConcerns.contains(concern.slug)
                    ) {
                        if model.selectedConcerns.contains(concern.slug) {
                            model.selectedConcerns.remove(concern.slug)
                        } else {
                            model.selectedConcerns.insert(concern.slug)
                        }
                    }
                }
            }

            // The pills sit in the vertical centre. The generous empty space
            // above and below is intentional — do not fill it (§4.2).
            Spacer()
            Spacer()

            PillButton(title: "Continue") {
                Task { await model.advanceFromConcerns() }
            }
            .disabled(model.selectedConcerns.isEmpty || model.isSaving)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.lg)
    }
}
