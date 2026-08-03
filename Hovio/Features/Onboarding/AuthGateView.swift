import SwiftUI

// TEMP: remove when OAuth lands — the real §9 sign-up screen (companion
// preview row, disabled Apple/Google buttons, help link) comes in step 5.
// This view exists only to prove the email/password flow end-to-end.
struct AuthGateView: View {
    @State private var auth = AuthManager.shared
    @State private var email = ""
    @State private var password = ""
    @State private var isSigningUp = false

    var body: some View {
        VStack(spacing: 16) {
            Text("Hovio").font(.largeTitle.bold())

            TextField("Email", text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .textContentType(.username)
                .accessibilityLabel("Email")

            SecureField("Password", text: $password)
                .textContentType(isSigningUp ? .newPassword : .password)
                .accessibilityLabel("Password")

            Button(isSigningUp ? "Sign up" : "Sign in") {
                Task {
                    if isSigningUp {
                        await auth.signUp(email: email, password: password)
                    } else {
                        await auth.signIn(email: email, password: password)
                    }
                }
            }
            .disabled(auth.isLoading || email.isEmpty || password.isEmpty)

            Button(isSigningUp ? "Already have an account? Sign in" : "Need an account? Sign up") {
                isSigningUp.toggle()
            }
            .font(.footnote)

            if let message = auth.lastMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .textFieldStyle(.roundedBorder)
    }
}

#Preview {
    AuthGateView()
}
