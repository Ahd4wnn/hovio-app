import SwiftUI

/// The one input field style, DESIGN.md §4.4: height 52, radius 26, 1pt border,
/// placeholder in `inkSecondary`. Reused by onboarding 3, the email sheet and
/// the waitlist sheet.
struct HovioTextField: View {
    let placeholder: String
    @Binding var text: String
    var alignment: TextAlignment = .center
    /// Renders as a `SecureField` with a trailing reveal toggle (§4.1a).
    var isSecure = false

    @State private var isRevealed = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Sizing.fieldRadius, style: .continuous)
    }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            field
                .font(.hovio.body)
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(alignment)
                .frame(maxWidth: .infinity)

            if isSecure {
                Button {
                    isRevealed.toggle()
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.inkSecondary)
                        // The glyph is small; the target is not (§7.5).
                        .frame(width: Sizing.minTapTarget, height: Sizing.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(isRevealed ? "Hide password" : "Show password")
            }
        }
        .padding(.leading, Spacing.lg)
        .padding(.trailing, isSecure ? Spacing.xs : Spacing.lg)
        .frame(height: Sizing.fieldHeight)
        .background(shape.fill(Color.surface))
        .overlay(shape.stroke(Color.border, lineWidth: 1))
    }

    @ViewBuilder
    private var field: some View {
        let prompt = Text(placeholder).foregroundColor(Color.inkSecondary)
        if isSecure && !isRevealed {
            SecureField("", text: $text, prompt: prompt)
        } else {
            TextField("", text: $text, prompt: prompt)
        }
    }
}
