import SwiftUI

/// DESIGN.md §4.4 — "Good, what should I call you?"
struct NameView: View {
    @Bindable var model: OnboardingViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 2) {
                Text("Good, what should I call you?")
                    .font(.hovio.headingLarge)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.center)
                Text("Give a nickname to yourself")
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
            }
            .padding(.bottom, Spacing.lg)

            HovioTextField(placeholder: "Enter Your Name", text: $model.displayName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .textContentType(.nickname)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit { Task { await model.finish() } }

            Spacer()
            Spacer()

            // Skippable: an empty field still finishes onboarding and leaves
            // `display_name` null (§4.4).
            PillButton(title: "Finish") {
                isFocused = false
                Task { await model.finish() }
            }
            .disabled(model.isSaving)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.lg)
    }
}
