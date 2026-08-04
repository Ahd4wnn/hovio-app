import SwiftUI

/// DESIGN.md §4.1 — the app's entry point. Not a splash screen, not a carousel.
struct LoginView: View {
    @State private var auth = AuthManager.shared
    @State private var showEmailSheet = false
    @State private var showHelp = false

    var body: some View {
        ZStack(alignment: .bottom) {
            VideoBackgroundView(
                videoResourceName: "login-bg",
                videoResourceExtension: "mp4",
                posterImageName: "LoginPoster"
            )

            // The wordmark is `ink` on a bright sky, so the scrim that keeps it
            // legible is a light one — a dark scrim would fight dark text. The
            // bottom of the video is covered by the sheet anyway.
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.55), location: 0),
                    .init(color: .white.opacity(0.10), location: 0.32),
                    .init(color: .clear, location: 0.55),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            GeometryReader { proxy in
                VStack(spacing: Spacing.md) {
                    Image("LogoMark")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 48)

                    wordmark
                }
                .frame(maxWidth: .infinity)
                .position(x: proxy.size.width / 2, y: proxy.size.height * 0.26)
            }
            .ignoresSafeArea()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Hovio — your companion")

            bottomSheet
        }
        .hovioAnimation(Motion.smooth, value: auth.failure)
        .sheet(isPresented: $showEmailSheet) {
            EmailAuthSheet()
        }
        .sheet(isPresented: $showHelp) {
            HelpView()
        }
    }

    /// "Your *Companion*" — one `Text`, two cuts. Concatenated rather than two
    /// views so the baseline and tracking stay continuous across the italic.
    private var wordmark: Text {
        Text("Your ").font(.hovio.displayLarge)
            + Text("Companion").font(.hovio.displayLargeItalic)
    }

    private var bottomSheet: some View {
        VStack(spacing: Spacing.sm) {
            PillButton(
                title: "Continue with Google",
                style: .outline,
                icon: .asset("GoogleG")
            ) {
                Task { await auth.signInWithProvider(.google) }
            }
            .disabled(auth.isLoading)

            PillButton(
                title: "Continue with Apple",
                style: .solid(background: .black, foreground: .white),
                icon: .symbol("apple.logo")
            ) {
                Task { await auth.signInWithProvider(.apple) }
            }
            .disabled(auth.isLoading)

            // Permanent, not a stopgap — email stays as the third option
            // alongside the two providers (§9a).
            PillButton(title: "Continue with Email", style: .bare, icon: .symbol("envelope")) {
                showEmailSheet = true
            }
            .disabled(auth.isLoading)

            if let failure = auth.failure, !showEmailSheet {
                Text(failure.message)
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }

            // Must reach a crisis line without an account, always. Someone at
            // 2am never hits a signup wall (§4.1, HOVIO.md §9).
            Button {
                showHelp = true
            } label: {
                Text("Need help right now?")
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
                    .frame(height: Sizing.minTapTarget)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.top, Spacing.lg)
        .background {
            UnevenRoundedRectangle(
                topLeadingRadius: Sizing.pillRadius,
                topTrailingRadius: Sizing.pillRadius,
                style: .continuous
            )
            .fill(Color.surface)
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

#Preview {
    LoginView().preferredColorScheme(.light)
}
