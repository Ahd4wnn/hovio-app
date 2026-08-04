import SwiftUI

/// The entire animation vocabulary, DESIGN.md §8.0.
///
/// **No view may contain a literal animation curve.** Not `.spring(response:)`,
/// not `.easeInOut(duration:)`, not `.default`. If something genuinely needs a
/// new curve it gets added here and used by name. Smoothness comes from every
/// animation in the app sharing one small set of curves — inconsistency is what
/// reads as janky, even when each individual animation is fine.
///
/// `smooth`, `snappy` and `gentle` are spring-based and therefore
/// *interruptible*: tap again mid-animation and the spring retargets from its
/// current position and velocity. An `easeInOut` cannot — it snaps, and that
/// snap is the most common source of "this feels cheap". `fade` is reserved for
/// pure opacity, where interruption doesn't apply.
///
/// `.smooth` is the non-bouncing preset and never overshoots. `.bouncy` is not
/// used anywhere in this app.
enum Motion {
    /// Default. Almost everything uses this.
    static let smooth = Animation.smooth(duration: 0.30)
    /// Discrete state changes — selection, toggles, taps.
    static let snappy = Animation.snappy(duration: 0.22)
    /// Larger movements — screen content, carousel, sheets.
    static let gentle = Animation.smooth(duration: 0.45)
    /// Content appearing or disappearing.
    static let fade = Animation.easeInOut(duration: 0.20)
    /// The typing indicator's opacity breath (§8.2). Slow on purpose — it
    /// should read as considering rather than typing. Callers add the repeat
    /// and the per-dot stagger.
    static let breath = Animation.easeInOut(duration: 0.8)
    /// The email-confirmation flourish, and only that (§4.1a, §8.8). It is the
    /// one moment in the app that earns a spring with a little life in it,
    /// because it sits outside the emotional core of the product.
    static let arrival = Animation.spring(response: 0.4, dampingFraction: 0.7)
}

extension View {
    /// Applies `animation` only when Reduce Motion is off.
    ///
    /// §8 requires every animation in the app to be *disabled*, not softened —
    /// there is no "reduced" version that still moves. Routing animations through
    /// here keeps that decision in one place instead of scattering
    /// `@Environment(\.accessibilityReduceMotion)` checks through every view.
    func hovioAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(ReduceMotionAwareAnimation(animation: animation, value: value))
    }
}

private struct ReduceMotionAwareAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}
