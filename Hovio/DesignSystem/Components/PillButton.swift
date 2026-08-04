import SwiftUI

/// A leading icon on a pill. The login screen is the only place these appear.
enum PillIcon {
    case symbol(String)
    /// An asset-catalog image, rendered unmodified — the Google mark must not be
    /// recoloured or template-tinted (§4.1).
    case asset(String)
}

enum PillStyle {
    /// `brand` background, `onBrand` label, no border.
    case filled
    /// `surface` background, 1pt `border` stroke, `ink` label.
    case outline
    /// No fill, no border, `ink` label. "Continue with Email".
    case bare
    /// An explicit pair, for the black Apple button.
    case solid(background: Color, foreground: Color)

    var background: Color {
        switch self {
        case .filled: .brand
        case .outline: .surface
        case .bare: .clear
        case .solid(let background, _): background
        }
    }

    var foreground: Color {
        switch self {
        case .filled: .onBrand
        case .outline, .bare: .ink
        case .solid(_, let foreground): foreground
        }
    }

    var strokeWidth: CGFloat {
        if case .outline = self { 1 } else { 0 }
    }
}

/// The primary control, DESIGN.md §3.
///
/// Full width minus the screen padding, height 56, radius 28, label centred.
///
/// The layout here is load-bearing, not stylistic — see §7. The previous build
/// shipped pills where only the glyphs were tappable, because in SwiftUI a
/// view's hit region is its *content*, not its visual background. Three things
/// prevent that, and all three must stay:
///   1. the frames live **inside** the label closure, so the label fills the
///      pill rather than sitting small inside an empty frame;
///   2. `.contentShape` comes **after** the background and overlay, matching the
///      visual shape;
///   3. a custom `ButtonStyle`, never the default.
struct PillButton: View {
    let title: String
    var style: PillStyle = .filled
    var icon: PillIcon?
    var height: CGFloat = Sizing.pillHeight
    /// Swaps the label for a spinner in place. The pill keeps its exact shape
    /// and nothing else moves (§4.1a state 2).
    var isLoading = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            label
                .background(shape.fill(style.background))
                .overlay(shape.stroke(Color.border, lineWidth: style.strokeWidth))
                .contentShape(shape)
        }
        .buttonStyle(.pressable)
        // Disabled controls render at 40% throughout the app (§4.1, §4.2).
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var label: some View {
        ZStack {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(style.foreground)
            } else {
                // Centred in the *full* button width rather than offset by the
                // icon, so a stack of these reads as optically aligned (§4.1).
                Text(title)
                    .font(.hovio.body)
                    .foregroundStyle(style.foreground)
            }
        }
        // The frames come first and the icon overlay second, and that order is
        // the whole trick: anchored to the un-stretched label, `.leading` means
        // the left edge of the *text*, which drops the icon on top of the words.
        // Stretched first, it means the left edge of the pill.
        .frame(maxWidth: .infinity)
        // `minHeight`, not a fixed height: at the largest Dynamic Type sizes a
        // long label would otherwise be clipped by the frame instead of the
        // pill growing to fit it (§2 requires no pill clips its label).
        .frame(minHeight: height)
        .overlay(alignment: .leading) {
            if let icon, !isLoading {
                iconView(icon)
                    .frame(width: 20, height: 20)
                    .padding(.leading, 20)
            }
        }
    }

    @ViewBuilder
    private func iconView(_ icon: PillIcon) -> some View {
        switch icon {
        case .symbol(let name):
            // Sized by font, not `.resizable()` — SF Symbols carry optical
            // weight that resizing throws away, which shows badly on apple.logo.
            Image(systemName: name)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(style.foreground)
        case .asset(let name):
            Image(name)
                .resizable()
                .scaledToFit()
        }
    }
}
