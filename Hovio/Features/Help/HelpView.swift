import SwiftUI
import UIKit

/// DESIGN.md §6 — serif and profile-like, reachable **without an account**.
///
/// Both endpoints behind this screen are deliberately unauthenticated. Someone
/// in crisis at 2am must never hit a signup wall to reach a crisis line
/// (HOVIO.md §9). Treat that as a hard requirement, not a nicety.
struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var crisisLine: CrisisLine?
    @State private var about: String?
    @State private var didLoad = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let crisisLine {
                    crisisSection(crisisLine)
                }

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("What Hovio is")
                        .font(.hovio.titleSerif)
                        .foregroundStyle(Color.ink)
                    Text(about ?? Self.fallbackAbout)
                        .font(.hovio.body)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.vertical, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.surface)
        .safeAreaInset(edge: .top) {
            ScreenHeader(title: "Help") { dismiss() }
                .padding(.top, Spacing.xs)
                .background(Color.surface)
        }
        .hovioAnimation(Motion.fade, value: didLoad)
        .task(load)
    }

    @ViewBuilder
    private func crisisSection(_ line: CrisisLine) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if line.available, let name = line.name, let phone = line.phone {
                Text("If you need to talk to someone now")
                    .font(.hovio.titleSerif)
                    .foregroundStyle(Color.ink)

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.hovio.body)
                        .foregroundStyle(Color.ink)
                    if let hours = line.hours {
                        Text(hours)
                            .font(.hovio.caption)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    if let note = line.note {
                        Text(note)
                            .font(.hovio.caption)
                            .foregroundStyle(Color.inkSecondary)
                    }
                }

                PillButton(title: "Call \(phone)") {
                    if let url = line.dialURL { UIApplication.shared.open(url) }
                }
            } else {
                // No verified line for this country. Say so plainly rather than
                // guessing a number — a wrong number in a crisis is worse than
                // an honest fallback (HOVIO.md §8).
                Text("If you need to talk to someone now")
                    .font(.hovio.titleSerif)
                    .foregroundStyle(Color.ink)
                Text(line.message ?? Self.fallbackCrisis)
                    .font(.hovio.body)
                    .foregroundStyle(Color.inkSecondary)
                PillButton(title: "Find a helpline") {
                    if let url = URL(string: "https://findahelpline.com") {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
    }

    @Sendable
    private func load() async {
        let country = Locale.current.region?.identifier
        async let line = try? APIClient.get(
            "help/crisis-line",
            query: country.map { [URLQueryItem(name: "country_code", value: $0)] } ?? [],
            authenticated: false,
            as: CrisisLine.self
        )
        async let info = try? APIClient.get("help", authenticated: false, as: HelpInfo.self)

        crisisLine = await line ?? CrisisLine(
            available: false, countryCode: country, name: nil,
            phone: nil, hours: nil, note: nil, message: nil
        )
        about = await info?.about
        didLoad = true
    }

    /// Shown if the API can't be reached. This screen must say something useful
    /// offline — that's the whole point of it.
    private static let fallbackAbout = """
        Hovio is someone to talk to. It listens, it remembers what you tell it, \
        and it's free.

        It is not therapy, and the companions are not therapists, counsellors or \
        doctors. They don't diagnose and they won't discuss medication. If you \
        want clinical help, a professional is the right place for it.
        """

    private static let fallbackCrisis = """
        We don't have a verified crisis line for your country yet. \
        findahelpline.com lists services by country. If you're in immediate \
        danger, contact your local emergency services.
        """
}

#Preview {
    HelpView().preferredColorScheme(.light)
}
