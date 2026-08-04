import SwiftUI

/// Liquid Glass, DESIGN.md §3.
///
/// The **only** `#available(iOS 26)` branch in the app — the whole point of
/// putting it in a modifier is that the branch exists in exactly one place. The
/// app targets iOS 17 (§1.5: a large share of the India and Gulf user base is on
/// older hardware), so everything below 26 gets a material fallback.
///
/// Glass belongs to the functional layer only. The tab bar is the one surface
/// that qualifies — never message bubbles, cards, history rows, or any content.
/// And never stack glass on glass: the active tab's green pill is a *solid*
/// fill sitting on this bar, because glass cannot sample glass and layering the
/// two produces mud.
struct GlassSurface: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            // Applied after all layout and visual modifiers — order matters here.
            content.glassEffect(.regular, in: Capsule())
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.border, lineWidth: 1))
        }
    }
}

extension View {
    func glassSurface() -> some View { modifier(GlassSurface()) }
}
