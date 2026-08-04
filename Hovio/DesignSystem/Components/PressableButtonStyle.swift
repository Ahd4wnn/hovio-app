import SwiftUI

/// The press state for every button in the app, DESIGN.md §8.0b.
///
/// 0.97 while the finger is down, released with `Motion.snappy`. Applied as a
/// shared style, never re-implemented per view.
///
/// This stands in for the `.buttonStyle(.plain)` that §7.3 requires: the point
/// of that rule is to stop the *default* style adding its own hit-testing and
/// press effects that fight custom backgrounds. Any custom `ButtonStyle` does
/// that, and this one also gives us the press scale for free.
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : Motion.snappy, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}
