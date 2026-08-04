import SwiftUI
import UIKit

/// Message arrival, DESIGN.md §8.1 — the core moment of the product.
///
/// Each character reveals on its own schedule (see `ChatMessage.append`), fading
/// up from transparent and *warming from `brand` green to `ink`* as it settles.
/// The result is a soft leading edge with a green wash trailing just behind it,
/// which makes the reply feel like it's being spoken rather than pasted.
///
/// Not a fixed-speed typewriter: the schedule is derived from the stream, so it
/// can never fall behind the way a constant-rate reveal does.
///
/// Cost is bounded. Characters past the colour window are fully settled and
/// render as a single run, so a long message is one attributed run plus a short
/// tail — not one run per character.
struct StreamingText: View {
    let message: ChatMessage

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Opacity ramp. §8.1 caps this at 350ms — longer feels laggy.
    private static let fadeWindow: TimeInterval = 0.35
    /// Colour ramp, deliberately longer so the green tail stays visible after
    /// the character is already readable.
    private static let colorWindow: TimeInterval = 0.70
    /// Hard cap on per-character work (§8.10).
    private static let maxTrackedCharacters = 300

    var body: some View {
        if message.isStreaming && !reduceMotion && !message.characterArrivals.isEmpty {
            TimelineView(.animation) { context in
                Text(attributed(at: context.date))
            }
        } else {
            // Reduce Motion renders each chunk at full opacity as it arrives,
            // and a finished message has nothing left to reveal.
            Text(message.text)
                .foregroundStyle(Color.ink)
        }
    }

    private func attributed(at now: Date) -> AttributedString {
        let characters = Array(message.text)
        let arrivals = message.characterArrivals
        guard !characters.isEmpty else { return AttributedString() }

        // Everything before this index has finished both ramps.
        let tailStart = max(0, characters.count - Self.maxTrackedCharacters)
        var settledUntil = tailStart
        while settledUntil < characters.count {
            let arrival = settledUntil < arrivals.count ? arrivals[settledUntil] : now
            if now.timeIntervalSince(arrival) < Self.colorWindow { break }
            settledUntil += 1
        }

        var result = AttributedString(String(characters[0..<settledUntil]))
        result.foregroundColor = .ink

        for index in settledUntil..<characters.count {
            let arrival = index < arrivals.count ? arrivals[index] : now
            let age = now.timeIntervalSince(arrival)
            // Not yet revealed — scheduled slightly ahead of real time.
            guard age > 0 else { continue }

            let opacity = min(1, age / Self.fadeWindow)
            let warmth = min(1, age / Self.colorWindow)

            var run = AttributedString(String(characters[index]))
            run.foregroundColor = Self.blend(warmth).opacity(opacity)
            result += run
        }
        return result
    }

    /// `brand` → `ink`, interpolated in sRGB.
    ///
    /// Components are resolved from the asset catalog once rather than written
    /// as hex here, so the palette stays the single source of truth.
    private static func blend(_ t: Double) -> Color {
        Color(
            red: from.r + (to.r - from.r) * t,
            green: from.g + (to.g - from.g) * t,
            blue: from.b + (to.b - from.b) * t
        )
    }

    private static let from = components(of: .brand)
    private static let to = components(of: .ink)

    private static func components(of color: Color) -> (r: Double, g: Double, b: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
    }
}
