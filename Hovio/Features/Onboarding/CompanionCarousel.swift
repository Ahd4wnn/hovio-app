import SwiftUI

/// The circular companion carousel, DESIGN.md §4.3.
///
/// The five orbs travel along a circular arc, not a straight line. The centred
/// orb sits at the apex; its neighbours curve away and downward on either side,
/// like beads on a wheel turning behind the screen. Each orb rotates *with* the
/// arc — the gradients are directional, so rotating them is what makes the wheel
/// read as a physical object rather than sliding tiles.
///
/// Extracted as its own view because the profile's "Change AI Personality" sheet
/// reuses it verbatim (§6).
struct CompanionCarousel: View {
    let personas: [Persona]
    @Binding var centredIndex: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Continuous position in *index* units. 1.5 means halfway between the
    /// second and third orb.
    @State private var scrollPosition: Double = 0
    @State private var dragStart: Double?

    // §4.3 geometry.
    private let pathRadius: CGFloat = 420
    private let angularSpacing: Double = 24 * .pi / 180
    private let centredDiameter: CGFloat = 155
    private let apexY: CGFloat = 90

    private var containerHeight: CGFloat { 210 }

    var body: some View {
        Group {
            if reduceMotion {
                reducedMotionRow
            } else {
                arc
            }
        }
        .frame(height: containerHeight)
        .sensoryFeedback(.selection, trigger: centredIndex)
        .onChange(of: centredIndex) { _, new in
            // Keeps a tap or an external change (the switcher sheet opening on
            // the current companion) in step with the wheel.
            guard dragStart == nil, scrollPosition.rounded() != Double(new) else { return }
            withAnimation(reduceMotion ? nil : Motion.gentle) { scrollPosition = Double(new) }
        }
    }

    // MARK: - The arc

    private var arc: some View {
        GeometryReader { proxy in
            let centre = CGPoint(x: proxy.size.width / 2, y: apexY + pathRadius)

            ZStack {
                ForEach(Array(personas.enumerated()), id: \.element.slug) { index, persona in
                    let angle = (Double(index) - scrollPosition) * angularSpacing
                    let falloff = cos(min(abs(angle) * 2.4, .pi / 2))

                    Button {
                        withAnimation(Motion.gentle) { scrollPosition = Double(index) }
                        centredIndex = index
                    } label: {
                        orb(persona)
                            .frame(width: centredDiameter, height: centredDiameter)
                            // Matches the visible circle rather than its square
                            // frame, so the gaps between orbs stay draggable.
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(0.72 + 0.28 * falloff)
                    .rotationEffect(.radians(angle))
                    .opacity(0.55 + 0.45 * falloff)
                    .position(
                        x: centre.x + pathRadius * sin(angle),
                        y: centre.y - pathRadius * cos(angle)
                    )
                    .zIndex(falloff)
                    .accessibilityLabel(persona.name)
                    .accessibilityHint(persona.tagline)
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture)
        }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let start = dragStart ?? scrollPosition
                if dragStart == nil { dragStart = start }
                // Translation → angular delta → index delta. Follows the finger
                // continuously; nothing snaps mid-gesture.
                let raw = start + (-value.translation.width / pathRadius) / angularSpacing
                scrollPosition = rubberBanded(raw)
            }
            .onEnded { value in
                let start = dragStart ?? scrollPosition
                dragStart = nil
                let predicted = start
                    + (-value.predictedEndTranslation.width / pathRadius) / angularSpacing
                let landing = min(max(Int(predicted.rounded()), 0), personas.count - 1)
                withAnimation(Motion.gentle) { scrollPosition = Double(landing) }
                centredIndex = landing
            }
    }

    /// No wrap-around: the ends stop hard, with resistance rather than a wall
    /// while the finger is still down.
    private func rubberBanded(_ position: Double) -> Double {
        let upper = Double(personas.count - 1)
        if position < 0 { return position / 3 }
        if position > upper { return upper + (position - upper) / 3 }
        return position
    }

    // MARK: - Reduce Motion

    /// No arc, no rotation — a plain snapping row that keeps the scale and
    /// opacity falloff so the centred companion is still obvious (§4.3).
    private var reducedMotionRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.lg) {
                ForEach(Array(personas.enumerated()), id: \.element.slug) { index, persona in
                    let isCentred = index == centredIndex
                    Button {
                        centredIndex = index
                    } label: {
                        orb(persona)
                            .frame(width: centredDiameter, height: centredDiameter)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(isCentred ? 1 : 0.72)
                    .opacity(isCentred ? 1 : 0.55)
                    .accessibilityLabel(persona.name)
                    .accessibilityHint(persona.tagline)
                }
            }
            .padding(.horizontal, (UIScreen.main.bounds.width - centredDiameter) / 2)
            .scrollTargetLayoutCompat()
        }
        .scrollTargetBehaviorCompat()
    }

    private func orb(_ persona: Persona) -> some View {
        GradientMesh(palette: .companion(persona.slug))
    }
}

private extension View {
    /// `.scrollTargetLayout` / `.scrollTargetBehavior(.viewAligned)` are iOS 17,
    /// so these are straight pass-throughs today. They exist so the Reduce
    /// Motion path reads the same as the rest of the app rather than hiding an
    /// availability check inline.
    func scrollTargetLayoutCompat() -> some View { scrollTargetLayout() }
    func scrollTargetBehaviorCompat() -> some View { scrollTargetBehavior(.viewAligned) }
}
