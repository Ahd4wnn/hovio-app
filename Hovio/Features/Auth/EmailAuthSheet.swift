import SwiftUI
import UIKit

/// DESIGN.md §4.1a — the email sheet, presented over the login screen with the
/// video still playing behind it.
struct EmailAuthSheet: View {
    private enum Mode { case signUp, logIn }
    private enum Field { case email, password }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var auth = AuthManager.shared
    @State private var mode: Mode = .signUp
    @State private var email = ""
    @State private var password = ""
    @State private var resendSeconds = 0
    @State private var confirmationAdvanced = false
    @FocusState private var focused: Field?

    var body: some View {
        Group {
            if auth.awaitingConfirmation {
                confirmation
            } else {
                form
            }
        }
        .padding(Spacing.screen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.surface)
        .presentationDetents([.height(420)])
        .presentationCornerRadius(Sizing.pillRadius)
        .presentationDragIndicator(.visible)
        .hovioAnimation(Motion.fade, value: auth.awaitingConfirmation)
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if signedIn { dismiss() }
        }
    }

    // MARK: - State 1: the form

    private var form: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Continue with email")
                .font(.hovio.headingLarge)
                .foregroundStyle(Color.ink)

            // Two pills, not a system Picker (§4.1a).
            HStack(spacing: Spacing.xs) {
                SelectablePill(title: "Sign up", isSelected: mode == .signUp,
                               height: Sizing.compactPillHeight) { switchTo(.signUp) }
                SelectablePill(title: "Log in", isSelected: mode == .logIn,
                               height: Sizing.compactPillHeight) { switchTo(.logIn) }
            }
            .padding(.bottom, Spacing.xs)

            HovioTextField(placeholder: "Email", text: $email, alignment: .leading)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.emailAddress)
                // `.username`, not `.emailAddress`: it's the account field, and
                // pairing username+password is what makes iOS offer a *saved*
                // credential rather than treating this as a fresh signup.
                .textContentType(.username)
                .focused($focused, equals: .email)
                .submitLabel(.next)
                .onSubmit { focused = .password }
            fieldError(.email)

            HovioTextField(placeholder: "Password", text: $password,
                           alignment: .leading, isSecure: true)
                // `.newPassword` on sign up and `.password` on log in, so the
                // keychain offers to save and to autofill respectively.
                .textContentType(mode == .signUp ? .newPassword : .password)
                // Forces a fresh view identity when the mode flips. Without it
                // SwiftUI reuses the same backing UITextField, which caches the
                // content type it was born with — so switching to Log in left it
                // on `.newPassword` and iOS kept offering a strong password.
                .id(mode)
                .focused($focused, equals: .password)
                .submitLabel(.go)
                .onSubmit(submit)
            fieldError(.password)

            if mode == .signUp && auth.failure?.field != .password {
                Text("At least 8 characters")
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
            }

            if let failure = auth.failure, failure.field == nil {
                Text(failure.message)
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
            }

            Spacer(minLength: Spacing.xs)

            PillButton(title: "Continue", isLoading: auth.isLoading, action: submit)
                .disabled(!isValid || auth.isLoading)
        }
        .hovioAnimation(Motion.smooth, value: mode)
        .hovioAnimation(Motion.smooth, value: auth.failure)
        .task {
            // Focus on present; the sheet lifts above the keyboard.
            try? await Task.sleep(for: .milliseconds(350))
            focused = .email
        }
    }

    @ViewBuilder
    private func fieldError(_ field: AuthFailure.Field) -> some View {
        if let failure = auth.failure, failure.field == field {
            // Inline `caption`, never an alert (§4.1a).
            Text(failure.message)
                .font(.hovio.caption)
                .foregroundStyle(Color.inkSecondary)
                .transition(.opacity)
        }
    }

    // MARK: - State 3: confirmation sent

    private var confirmation: some View {
        VStack(spacing: Spacing.sm) {
            Spacer(minLength: 0)

            Image(systemName: confirmationAdvanced ? "checkmark.circle.fill" : "envelope.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.brand)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: confirmationAdvanced)
                .scaleEffect(reduceMotion || confirmationAdvanced ? 1 : 0.6)

            Text("Check your inbox")
                .font(.hovio.headingSmall)
                .foregroundStyle(Color.ink)

            Text("We sent a confirmation link to \(email). Tap it to finish setting up your account.")
                .font(.hovio.caption)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)

            Spacer(minLength: Spacing.xs)

            PillButton(title: "Open Mail") {
                if let url = URL(string: "message://"), UIApplication.shared.canOpenURL(url) {
                    UIApplication.shared.open(url)
                }
            }

            Button {
                resendSeconds = 60
                Task { await auth.resendConfirmation(email: email) }
            } label: {
                Text(resendSeconds > 0 ? "Resend in \(resendSeconds)s" : "Resend")
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
                    .frame(height: Sizing.minTapTarget)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            // Supabase rate-limits confirmation email — a second tap inside the
            // window produces a server error, not a second email.
            .disabled(resendSeconds > 0)
            .opacity(resendSeconds > 0 ? 0.4 : 1)
        }
        .task {
            resendSeconds = 60
            guard !reduceMotion else {
                // Same information, none of the motion: the checkmark is simply
                // already there.
                confirmationAdvanced = true
                return
            }
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(Motion.arrival) { confirmationAdvanced = true }
        }
        .task(id: resendSeconds) {
            guard resendSeconds > 0 else { return }
            try? await Task.sleep(for: .seconds(1))
            resendSeconds -= 1
        }
    }

    // MARK: - Actions

    private var isValid: Bool {
        isValidEmail(email) && password.count >= 8
    }

    private func switchTo(_ newMode: Mode) {
        guard mode != newMode else { return }
        mode = newMode
        auth.clearFailure()
    }

    private func submit() {
        guard isValid else { return }
        focused = nil
        Task {
            if mode == .signUp {
                await auth.signUp(email: email, password: password)
                // "That email already has an account" — put them where they can
                // act on it rather than making them find the toggle.
                if auth.failure == .emailAlreadyRegistered { mode = .logIn }
            } else {
                await auth.signIn(email: email, password: password)
            }
        }
    }

    /// Deliberately loose: one `@`, a dot in the domain, no spaces. Anything
    /// stricter rejects addresses that are perfectly valid, and the server is
    /// the real authority.
    private func isValidEmail(_ value: String) -> Bool {
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty else { return false }
        let domain = parts[1]
        return domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".")
            && !value.contains(" ")
    }
}

#Preview {
    Color.surface.sheet(isPresented: .constant(true)) { EmailAuthSheet() }
}
