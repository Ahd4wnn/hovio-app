import SwiftUI

/// DESIGN.md §6 — country, region, concern multi-select, budget band, email.
/// Reuses `SelectablePill` and `HovioTextField` rather than inventing controls.
struct WaitlistSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var country = Locale.current.region?.identifier ?? ""
    @State private var region = ""
    @State private var concerns: Set<String> = []
    @State private var budget: String?
    @State private var email = ""
    @State private var isSending = false
    @State private var didJoin = false
    @State private var errorText: String?

    private let budgetBands = ["Under ₹500", "₹500–1500", "₹1500+", "Not sure yet"]

    var body: some View {
        NavigationStack {
            ScrollView {
                if didJoin {
                    confirmation
                } else {
                    form
                }
            }
            .background(Color.surface)
            .safeAreaInset(edge: .top) {
                ScreenHeader(title: "Therapist waitlist") { dismiss() }
                    .padding(.top, Spacing.xs)
                    .background(Color.surface)
            }
        }
        .hovioAnimation(Motion.fade, value: didJoin)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text("""
                Therapist sessions aren't live yet. Tell us where you are and \
                we'll message you when someone matching you is available.
                """)
                .font(.hovio.body)
                .foregroundStyle(Color.inkSecondary)

            field("Country", text: $country)
            field("Region or city", text: $region)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                label("What would you want help with?")
                ForEach(Concern.all) { concern in
                    SelectablePill(
                        title: concern.label,
                        isSelected: concerns.contains(concern.slug),
                        height: Sizing.compactPillHeight
                    ) {
                        if concerns.contains(concern.slug) {
                            concerns.remove(concern.slug)
                        } else {
                            concerns.insert(concern.slug)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: Spacing.xs) {
                label("What could you spend per session?")
                ForEach(budgetBands, id: \.self) { band in
                    SelectablePill(
                        title: band,
                        isSelected: budget == band,
                        height: Sizing.compactPillHeight
                    ) {
                        budget = budget == band ? nil : band
                    }
                }
            }

            VStack(alignment: .leading, spacing: Spacing.xs) {
                label("Where should we reach you?")
                HovioTextField(placeholder: "Email", text: $email, alignment: .leading)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
            }

            if let errorText {
                Text(errorText)
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
            }

            PillButton(title: "Join the waitlist", isLoading: isSending, action: submit)
                .disabled(isSending)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.vertical, Spacing.lg)
    }

    private var confirmation: some View {
        VStack(spacing: Spacing.sm) {
            Text("You're on the list")
                .font(.hovio.titleSerif)
                .foregroundStyle(Color.ink)
            Text("We'll message you when a therapist matching you is available.")
                .font(.hovio.body)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
            PillButton(title: "Done") { dismiss() }
                .padding(.top, Spacing.md)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.vertical, Spacing.xl)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.hovio.headingSmall)
            .foregroundStyle(Color.ink)
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        HovioTextField(placeholder: placeholder, text: text, alignment: .leading)
    }

    private func submit() {
        isSending = true
        errorText = nil
        Task {
            defer { isSending = false }
            struct Body: Encodable {
                let country_code: String?
                let region: String?
                let concern_types: [String]?
                let budget_band: String?
                let contact_email: String?
            }
            do {
                _ = try await APIClient.post(
                    "waitlist",
                    body: Body(
                        country_code: country.isEmpty ? nil : country,
                        region: region.isEmpty ? nil : region,
                        concern_types: concerns.isEmpty ? nil : Array(concerns).sorted(),
                        budget_band: budget,
                        contact_email: email.isEmpty ? nil : email
                    ),
                    as: [String: String].self
                )
                didJoin = true
            } catch {
                errorText = "Couldn't save that. Check your connection and try again."
            }
        }
    }
}
