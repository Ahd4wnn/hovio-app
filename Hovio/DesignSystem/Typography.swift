import SwiftUI

/// The type scale, DESIGN.md §2. Nine styles, two families.
///
/// **Instrument Serif** — display. Wordmark, companion names, session titles,
/// chat speaker labels, and the entire profile screen.
/// **Outfit** — UI. Onboarding headings, button labels, body copy, tab labels.
///
/// `Font.custom` is never called from a view; every style is named here. The
/// strings below are PostScript names (verified against each TTF's `name` table
/// at bundle time — they are what `Font.custom` matches, and they are not always
/// the filename, though here they happen to agree).
///
/// Namespaced under `hovio` rather than declared as bare statics on `Font`
/// because `Font.body` and `Font.caption` already exist in SwiftUI — flat
/// statics would shadow them and make every unqualified call site ambiguous.
extension Font {
    enum hovio {
        // MARK: Serif — Instrument Serif
        //
        // Instrument Serif ships Regular and Italic only. **There is no bold.**
        // Every serif style here is Regular weight; never apply `.bold()` to one
        // or iOS will synthesise a smeared faux-bold. Where a mockup looks
        // heavier, that's optical size, not weight.

        /// "Your Companion", "Your Name".
        static let displayLarge = Font.custom(Serif.regular, size: 34, relativeTo: .largeTitle)
        /// "Kai." — the full stop is part of the rendering.
        static let displayMedium = Font.custom(Serif.regular, size: 30, relativeTo: .title)
        /// History session titles, profile rows.
        static let titleSerif = Font.custom(Serif.regular, size: 19, relativeTo: .title3)
        /// "You:", "Kai:" above chat messages.
        static let speakerLabel = Font.custom(Serif.regular, size: 12, relativeTo: .caption)

        /// The italic cut, for the "Your *Companion*" wordmark only.
        static let displayLargeItalic = Font.custom(Serif.italic, size: 34, relativeTo: .largeTitle)

        // MARK: UI — Outfit

        /// "What brings you here?"
        static let headingLarge = Font.custom(UI.bold, size: 28, relativeTo: .title)
        /// "Onboarding", "Recent Sessions".
        static let headingSmall = Font.custom(UI.semiBold, size: 15, relativeTo: .headline)
        /// Chat text, button labels.
        static let body = Font.custom(UI.regular, size: 15, relativeTo: .body)
        /// Companion taglines.
        static let bodyEmphasis = Font.custom(UI.medium, size: 15, relativeTo: .body)
        /// Helper text, timestamps.
        static let caption = Font.custom(UI.regular, size: 12, relativeTo: .caption)

        private enum Serif {
            static let regular = "InstrumentSerif-Regular"
            static let italic = "InstrumentSerif-Italic"
        }

        private enum UI {
            static let regular = "Outfit-Regular"
            static let medium = "Outfit-Medium"
            static let semiBold = "Outfit-SemiBold"
            static let bold = "Outfit-Bold"
        }
    }
}
