import SwiftUI

/// Onboarding 1's concern pills, and the sign up / log in toggle at reduced
/// height. DESIGN.md §3, §4.2, §4.1a.
///
/// Same geometry as `PillButton`. Unselected is the outline variant, selected
/// is filled, and the transition animates **colour and opacity only** — nothing
/// scales on selection (§8.0b). Scaling a pill on tap is a small toy-like
/// gesture that undercuts the tone of the app.
struct SelectablePill: View {
    let title: String
    let isSelected: Bool
    var height: CGFloat = Sizing.pillHeight
    let action: () -> Void

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.hovio.body)
                .foregroundStyle(isSelected ? Color.onBrand : Color.ink)
                .frame(maxWidth: .infinity)
                // Grows rather than clips at the largest type sizes (§2).
                .frame(minHeight: height)
                .background(shape.fill(isSelected ? Color.brand : Color.surface))
                .overlay(shape.stroke(Color.border, lineWidth: isSelected ? 0 : 1))
                .contentShape(shape)
        }
        .buttonStyle(.pressable)
        .hovioAnimation(Motion.snappy, value: isSelected)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
