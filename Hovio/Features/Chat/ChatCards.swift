import SwiftUI
import UIKit

/// Shared outline card shell for the three inline chat cards (§6).
private struct OutlineCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: Sizing.cardRadius, style: .continuous)
                .fill(Color.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Sizing.cardRadius, style: .continuous)
                .stroke(Color.border, lineWidth: 1)
        )
    }
}

/// DESIGN.md §6 — calm and plain. **No red, no warning icons, no alarm styling.**
///
/// It also has no entrance animation, deliberately (§8.9). This card appears
/// when someone is in distress; it should simply be there, instantly. A card
/// that swoops in performs concern rather than offering it.
struct CrisisCard: View {
    let line: CrisisLine

    var body: some View {
        OutlineCard {
            if line.available, let name = line.name, let phone = line.phone {
                Text(name)
                    .font(.hovio.bodyEmphasis)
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
                PillButton(title: "Call \(phone)") {
                    if let url = line.dialURL { UIApplication.shared.open(url) }
                }
            } else {
                Text(line.message ?? """
                    We don't have a verified line for your country yet. \
                    findahelpline.com lists services by country.
                    """)
                    .font(.hovio.body)
                    .foregroundStyle(Color.ink)
                PillButton(title: "Find a helpline") {
                    if let url = URL(string: "https://findahelpline.com") {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
    }
}

/// Appears when the model calls `offer_therapist` (HOVIO.md §7).
struct WaitlistCard: View {
    let onJoin: () -> Void

    var body: some View {
        OutlineCard {
            Text("""
                Therapist sessions aren't live yet. Tell us where you are and \
                we'll message you when someone matching you is available. \
                Sessions will be paid — therapists set their own rates, and \
                you'll see the price before anything is booked.
                """)
                .font(.hovio.body)
                .foregroundStyle(Color.ink)
            PillButton(title: "Join the waitlist", action: onJoin)
        }
    }
}

/// A breathing or 5-4-3-2-1 exercise the model asked us to render.
struct GroundingCard: View {
    let exercise: GroundingExercise

    var body: some View {
        OutlineCard {
            Text(exercise.title)
                .font(.hovio.bodyEmphasis)
                .foregroundStyle(Color.ink)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(Array(exercise.steps.enumerated()), id: \.offset) { _, step in
                    Text(step)
                        .font(.hovio.body)
                        .foregroundStyle(Color.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
