import CoreGraphics

/// Spacing, radii and fixed sizes, DESIGN.md §2.
enum Spacing {
    /// Screen horizontal padding. Every screen, no exceptions.
    static let screen: CGFloat = 24

    // Vertical rhythm.
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 40
}

/// Component geometry that several views share and must agree on.
enum Sizing {
    static let pillHeight: CGFloat = 56
    static let pillRadius: CGFloat = 28

    /// The sign up / log in toggle reuses `SelectablePill` at this height (§4.1a).
    static let compactPillHeight: CGFloat = 40

    static let fieldHeight: CGFloat = 52
    static let fieldRadius: CGFloat = 26

    /// History thumbnails and inline chat cards.
    static let cardRadius: CGFloat = 12

    static let tabBarHeight: CGFloat = 64
    static let tabBarInset: CGFloat = 16
    static let tabBarBottomGap: CGFloat = 12

    /// Minimum tap target. Expand the frame, never the icon (§7.5).
    static let minTapTarget: CGFloat = 44
}
