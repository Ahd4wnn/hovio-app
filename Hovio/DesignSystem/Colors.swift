import SwiftUI

/// The palette, DESIGN.md §2. Six tokens, no more.
///
/// Every value lives in the asset catalog — a hex literal must never appear in
/// a view. Light-only for v1 (§1.4); the root pins `.preferredColorScheme(.light)`,
/// so these colour sets deliberately carry no Dark Appearance variant.
extension Color {
    /// Primary buttons, selected states, user bubbles, active tab.
    static let brand = Color("Brand")
    /// Headings and primary text.
    static let ink = Color("Ink")
    /// Subtitles, timestamps, helper text.
    static let inkSecondary = Color("InkSecondary")
    /// Screen background and unselected pills.
    static let surface = Color("Surface")
    /// Unselected pill borders, tab bar border, input borders. `brand` at 25%.
    static let border = Color("Border")
    /// Text and icons sitting on `brand`.
    static let onBrand = Color("OnBrand")
}
