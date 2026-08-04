import SwiftUI

/// Centred title with an optional back chevron, DESIGN.md §3.
///
/// The chevron glyph is small but its tap target is a full 44×44 — expand the
/// frame, never the icon (§7.5). The chat header is the exception to this
/// component and builds its own two-line block (§4.5).
struct ScreenHeader: View {
    let title: String
    var onBack: (() -> Void)?

    var body: some View {
        Text(title)
            .font(.hovio.headingSmall)
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity)
            .frame(height: Sizing.minTapTarget)
            .overlay(alignment: .leading) {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Color.ink)
                            .frame(width: Sizing.minTapTarget, height: Sizing.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Back")
                }
            }
            .padding(.horizontal, Spacing.screen)
            .accessibilityAddTraits(.isHeader)
    }
}
