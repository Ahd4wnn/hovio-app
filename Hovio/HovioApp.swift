import SwiftUI

@main
struct HovioApp: App {
    @State private var auth = AuthManager.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if auth.isSignedIn {
                    SignedInPlaceholderView()
                } else {
                    AuthGateView()
                }
            }
        }
    }
}

/// Step 1 only proves auth end-to-end. Chat/onboarding/history land in
/// later build steps.
private struct SignedInPlaceholderView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Signed in").font(.title2.bold())
            Button("Sign out") {
                Task { await AuthManager.shared.signOut() }
            }
        }
    }
}
