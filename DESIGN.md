# HOVIO — Design Specification

This document defines the visual system. Reference screenshots live in `/design/`. **Match them 1:1.** Where this document and a screenshot disagree, the screenshot wins — ask rather than improvise.

This supersedes §9 and §10 of `HOVIO.md`.

---

## 0. Reference files

```
/design/
  loginscreen.png
  onboarding1.png      What brings you here?
  onboarding2.png      Who do you want to talk to?
  onboarding3.png      What should I call you?
  chat.png
  history.png
  profile.png
```

Open the relevant file before building each screen. Do not build from this document alone.

---

## 1. Non-negotiable rules

**1. No invention.** If something isn't in the screenshots and isn't in this document, ask. Do not add icons, dividers, shadows, gradients, animations, or "polish."

**2. No system defaults.** No default SwiftUI `Button` styling, no default `NavigationStack` bars, no default `TabView` tab bar. Every one of these is custom. Use `.buttonStyle(.plain)` everywhere and build the visuals yourself.

**3. Tap targets are the full component.** See §7. This is the single most common failure and it was wrong in the last build.

**4. Light mode only for v1.** The design is light. Do not build a dark variant. Lock it with `.preferredColorScheme(.light)` at the app root.

**5. Deployment target stays iOS 17.** The tab bar uses iOS 26 Liquid Glass with a material fallback below that (§3). Do not raise the minimum target to 26 — a large share of the India and Gulf user base is on older devices and hardware.

---

## 2. Tokens

### Colour

Pull exact hex values from Figma and correct these if they differ — the values below are read from the screenshots and are close, not authoritative.

| Token | Approx | Use |
|---|---|---|
| `brand` | `#1E3A26` | Primary buttons, selected states, user bubbles, active tab |
| `ink` | `#0D0D0D` | Headings, primary text |
| `inkSecondary` | `#6B6B6B` | Subtitles, timestamps, helper text |
| `surface` | `#FFFFFF` | Screen background, unselected pills |
| `border` | `#1E3A26` at ~25% | Unselected pill borders, tab bar border, input borders |
| `onBrand` | `#FFFFFF` | Text and icons on `brand` |

Define these in an asset catalog as named colours. Never hardcode a hex in a view.

### Typography

Two families, both Google Fonts under the SIL Open Font License — free to bundle and ship.

**Instrument Serif** — display. Wordmark, companion names, session titles, chat speaker labels, and the entire profile screen.

**Outfit** — UI. Onboarding headings, all button labels, body copy, input text, tab labels.

**Bundling:**

- Download **static** TTF instances, not the variable versions. iOS resolves variable-font weights inconsistently through `Font.custom`, and you only need four cuts.
- Files to add: `InstrumentSerif-Regular.ttf`, `InstrumentSerif-Italic.ttf`, `Outfit-Regular.ttf`, `Outfit-Medium.ttf`, `Outfit-SemiBold.ttf`, `Outfit-Bold.ttf`
- Register all six in `Info.plist` under `UIAppFonts`
- **Verify the PostScript names at runtime before styling anything** — they are what `Font.custom` matches, and they are not always the filename. Print `UIFont.familyNames` and the member names once on first launch during step 4, confirm, then delete the print.

**Important:** Instrument Serif ships **Regular and Italic only — there is no bold.** Every serif style in this app is Regular weight. If a mockup appears to show heavier serif, it's optical size, not weight. Never apply `.bold()` to a serif style; iOS will synthesise a smeared faux-bold.

| Style | Font | Size | Notes |
|---|---|---|---|
| `displayLarge` | InstrumentSerif-Regular | 34 | "Your Companion", "Your Name" |
| `displayMedium` | InstrumentSerif-Regular | 30 | "Kai." — full stop included |
| `titleSerif` | InstrumentSerif-Regular | 19 | History session titles, profile rows |
| `speakerLabel` | InstrumentSerif-Regular | 12 | "You:", "Kai:" in chat |
| `headingLarge` | Outfit-Bold | 28 | "What brings you here?" |
| `headingSmall` | Outfit-SemiBold | 15 | "Onboarding", "Recent Sessions" |
| `body` | Outfit-Regular | 15 | Chat text, button labels |
| `bodyEmphasis` | Outfit-Medium | 15 | Companion taglines |
| `caption` | Outfit-Regular | 12 | Helper text, timestamps |

Define all nine as static extensions on `Font` in `DesignSystem/Typography.swift`. Never call `Font.custom` from a view.

Mixed italics: **"Your *Companion*"** concatenates `InstrumentSerif-Regular` and `InstrumentSerif-Italic` in a single `Text`, not two views.

Dynamic Type via `.custom(_, size:relativeTo:)` up to `.accessibilityLarge`. Verify at the largest size that no pill clips its label.

### Spacing, radii, sizes

| Token | Value |
|---|---|
| Screen horizontal padding | 24 |
| Vertical rhythm | 8 / 12 / 16 / 24 / 40 |
| Pill button height | **56** |
| Pill button radius | 28 (fully rounded) |
| Input field height | 52 |
| Card radius (history thumbnail) | 12 |
| Tab bar height | 64 |
| Minimum tap target | **44 × 44** |

---

## 3. Components

### PillButton

The primary control. Two variants.

**Filled** — `brand` background, `onBrand` label, no border.
**Outline** — `surface` background, 1pt `border` stroke, `ink` label.

Both: full width minus 24pt padding each side, height 56, radius 28, label centred, `body` type.

```swift
Button(action: action) {
    Text(title)
        .font(.body)
        .foregroundStyle(isFilled ? .onBrand : .ink)
        .frame(maxWidth: .infinity)      // fill horizontally
        .frame(height: 56)               // fixed height
        .background(                     // background BEFORE contentShape
            RoundedRectangle(cornerRadius: 28)
                .fill(isFilled ? Color.brand : Color.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .stroke(Color.border, lineWidth: isFilled ? 0 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 28))   // ← the whole pill is tappable
}
.buttonStyle(.plain)
```

The `.contentShape` line is the fix for the padding-not-tappable bug. See §7.

### SelectablePill

Used on onboarding1. Same geometry as PillButton. Unselected = outline variant. Selected = filled variant. The transition is a 150ms ease; nothing else moves.

### TabBar (custom, Liquid Glass)

A floating glass pill, not a system `TabView` bar.

**Geometry:** inset 16pt from screen edges, 12pt above the home indicator, height 64, capsule shape. Three items of equal width: **History**, **New Chat**, **Me**. Icons above `caption` labels.

**Glass treatment.** iOS 26's `.glassEffect(_:in:)`. Default variant is `.regular` and the default shape is a Capsule, but pass the shape explicitly anyway.

```swift
HStack(spacing: 0) {
    ForEach(Tab.allCases) { tab in
        TabItem(tab: tab, isActive: tab == selected)
    }
}
.frame(height: 64)
.glassEffect(.regular, in: .capsule)
.padding(.horizontal, 16)
```

**Critical constraints:**

1. **Never stack glass on glass.** The active tab's green pill is a *solid* `brand` fill sitting on the glass bar — it must not carry its own `.glassEffect()`. Glass cannot sample glass; layering the two produces mud.
2. **Apply `.glassEffect()` after all layout and visual modifiers**, not before. Order matters.
3. **`GlassEffectContainer` is not needed here.** It exists to blend and morph multiple nearby glass elements; there is one glass surface in this app. Skip it.
4. **Glass belongs to the functional layer only.** The tab bar qualifies. Do not apply it to message bubbles, cards, history rows, or any content.

**Deployment target and fallback.** Liquid Glass requires iOS 26. The app targets iOS 17, so branch:

```swift
if #available(iOS 26, *) {
    bar.glassEffect(.regular, in: .capsule)
} else {
    bar.background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.border, lineWidth: 1))
}
```

Put this in one `ViewModifier` called `GlassSurface` so the branch exists in exactly one place.

**Known issue:** `.glassEffect(.regular.interactive(), in: RoundedRectangle(...))` sometimes renders as a capsule regardless of the shape passed. Since the bar is a capsule anyway this doesn't bite here, but do not fight it if it appears elsewhere.

**Accessibility.** Test with Reduce Transparency enabled — the system handles the substitution, but verify label contrast against the resulting opaque background. Do not add manual overrides unless something actually fails.

**Tap targets:** each item's region is its full equal-width column, edge to edge and top to bottom of the bar — not the icon glyph. `.contentShape(Rectangle())` per column.

### Header

Centred `headingSmall` title. Optional back chevron at leading edge, 24pt padding, **44×44 tap target** even though the glyph is smaller.

Chat header is the exception — see §4.4.

---

## 4. Screens

### 4.1 Login — `loginscreen.png`

Full-bleed looping video background, edge to edge, ignoring all safe areas. Spec in `HOVIO.md` §9.

**Foreground stack, centred horizontally, positioned in the upper third:**
- Logo mark (the green shape), ~48pt tall
- `displayLarge`: "Your *Companion*" — "Your" roman, "Companion" italic

**Bottom sheet region:** a white rounded container holding three stacked controls, 12pt gaps, 24pt padding, bottom-anchored above the safe area.

Each button carries a leading icon. **Layout:** icon at 20pt from the leading edge, vertically centred, 20×20. Label centred within the *full button width*, not offset by the icon — this keeps the three labels optically aligned in a stack.

| Button | Icon | Fill | Label |
|---|---|---|---|
| Continue with Google | Official Google "G" mark | White, 1pt `border` | `ink` |
| Continue with Apple | SF Symbol `apple.logo` | Black | White |
| Continue with Email | SF Symbol `envelope` | None, no border | `ink` |

**Google mark:** download the official asset from Google's Identity branding guidelines and add it to the asset catalog as `google-g`. Do **not** recreate it in code, recolour it, or substitute a generic SF Symbol — Google's terms require the unmodified mark, and it's a review risk.

**Apple mark:** `Image(systemName: "apple.logo")` is the sanctioned route. Sign in with Apple has its own HIG rules on button height, corner radius and permitted label text. The custom-styled version here is within them, but if the review flags it, the fallback is `SignInWithAppleButton` from `AuthenticationServices` with `.signInWithAppleButtonStyle(.black)` — it accepts a corner radius and gets close to this design.

All three are full-width, height 56, radius 28. **All three tappable across their entire area** — this screen is where the bug appeared last time.

Google and Apple are **disabled** until OAuth lands (`HOVIO.md` §9a). Render them at 40% opacity with a `caption` line beneath: `Coming soon — continue with email for now.`

Small text link at the very bottom: **Need help right now?** → `/help`, works without auth. This must be present even though it isn't prominent in the mockup.

A dark gradient scrim sits between the video and the foreground so text stays legible on bright frames.

### 4.1a Email auth sheet

Tapping **Continue with Email** presents a sheet over the login screen. The video keeps playing behind it.

**Presentation:** `.sheet` with `.presentationDetents([.height(420)])`, `.presentationCornerRadius(28)`, `.presentationDragIndicator(.visible)`. White surface, 24pt padding.

**State 1 — the form**

- `headingLarge` at 24pt: "Continue with email"
- Segmented toggle at the top: **Sign up** / **Log in**. Sign up is the default. This is a simple two-item row of pills reusing `SelectablePill` at reduced height (40), not a system `Picker`.
- Email field — `.keyboardType(.emailAddress)`, `.textContentType(.emailAddress)`, `.autocapitalization(.none)`, `.autocorrectionDisabled()`
- Password field — `SecureField`, `.textContentType(.newPassword)` on sign up and `.password` on log in, so the keychain offers to save and autofill. Include a trailing eye toggle to reveal.
- `caption` under the password field on sign up only: "At least 8 characters"
- Filled **Continue** pill, disabled at 40% until the email is syntactically valid and the password is 8+ characters
- Field styling matches onboarding3: height 52, radius 26, 1pt `border`

Focus the email field automatically on present. The sheet must lift above the keyboard, not sit behind it.

**State 2 — sending**

The Continue pill keeps its shape and swaps its label for a small white `ProgressView`. Nothing else moves. Do not overlay a full-screen spinner.

**State 3 — confirmation sent (sign up only)**

The form crossfades out over 200ms and this replaces it, centred:

```swift
Image(systemName: isConfirmed ? "checkmark.circle.fill" : "envelope.fill")
    .font(.system(size: 56))
    .foregroundStyle(Color.brand)
    .contentTransition(.symbolEffect(.replace))
    .symbolEffect(.bounce, value: animationTrigger)
```

Sequence, total ~1.4s:

1. Envelope scales in from 0.6 with `.spring(response: 0.4, dampingFraction: 0.7)`
2. `.bounce` symbol effect fires on arrival
3. After 600ms it replaces into `checkmark.circle.fill` via the symbol replace transition
4. Text fades in beneath, 200ms, staggered 80ms apart:
   - `headingSmall`: "Check your inbox"
   - `caption`, `inkSecondary`: "We sent a confirmation link to **{email}**. Tap it to finish setting up your account."
5. Two controls appear: filled pill **Open Mail** (`mailto:` via `UIApplication.open`), and a plain `caption` text button **Resend** beneath it

**Resend** is disabled for 60 seconds with a live countdown in the label ("Resend in 47s"). Supabase rate-limits confirmation emails and hammering it produces a server error rather than a second email.

**Reduce Motion:** no scale, no bounce, no symbol replace. Show the checkmark immediately and fade the text in. The information is identical; only the motion is dropped.

**Log in path** skips state 3 entirely — on success the sheet dismisses and the user lands in onboarding or chat depending on `onboarding_completed`.

**Errors** render as `caption` text in a warning tone directly beneath the offending field, never as an alert:

| Condition | Message |
|---|---|
| Email already registered (sign up) | "That email already has an account. Try logging in." — and auto-switch the toggle to Log in |
| Wrong password (log in) | "That password doesn't match. Try again or reset it." |
| Email not yet confirmed (log in) | "Confirm your email first — check your inbox." plus a **Resend** button |
| Network failure | "Couldn't connect. Check your connection and try again." |

Never surface a raw Supabase error string.

**Backend notes:**

- `supabase.auth.signUp(email:password:)` and `supabase.auth.signIn(email:password:)`
- Email confirmation must be **enabled** in the Supabase dashboard for this flow to make sense
- Set the Site URL and redirect allow-list in Supabase before testing, or the confirmation link will 404
- Deep link back into the app via a `hovio://` URL scheme once available; until then a plain hosted confirmation page is fine
- The profile and `user_keys` triggers fire on confirmed signup, not on the initial `signUp` call — verify a confirmed user has both rows before proceeding past this step

### 4.2 Onboarding 1 — `onboarding1.png`

- Header: "Onboarding", no back button (first screen after auth)
- `headingLarge` centred: "What brings you here?"
- `caption` centred: "You may select one, or more"
- Six `SelectablePill`s, 8pt gaps: Stress · Sleep · Relationships · Work or study · Feeling low · Just want to talk
- Multi-select. Bottom-anchored **Continue** (filled), disabled at 40% opacity until at least one is selected

The pills sit in the vertical centre; generous empty space above and below is intentional. Do not fill it.

### 4.3 Onboarding 2 — `onboarding2.png`

- Header with back chevron
- `headingLarge`, two lines: "Okke, who do you want to talk to?"
- `caption`: "Select your companion's personality"

**Circular carousel.** The five gradient circles travel along a circular arc, not a straight line. The centred circle sits at the apex; its neighbours curve away and downward on either side, like beads on a wheel turning behind the screen.

**Geometry:**

| Parameter | Value |
|---|---|
| Path radius | 420 |
| Arc centre | `(screenWidth / 2, apexY + 420)` — below the visible area |
| Angular spacing | 24° between adjacent items |
| Circle diameter (centred) | 155 |
| Scale at ±24° | ~0.72 |
| Opacity at ±24° | ~0.55 |

For each item, `angle = (index - scrollPosition) * 24° `, then:

```swift
let radians = angle * .pi / 180
let x = arcCentre.x + pathRadius * sin(radians)
let y = arcCentre.y - pathRadius * cos(radians)

let falloff = cos(min(abs(radians) * 2.4, .pi / 2))
let scale   = 0.72 + 0.28 * falloff
let opacity = 0.55 + 0.45 * falloff
let zIndex  = falloff
```

Apply `.rotationEffect(.degrees(angle))` to each circle as well. The gradients are directional — Kai's orange has a diagonal band — so rotating them with the arc is visible and makes the wheel read as a physical object rather than sliding tiles.

**Interaction:**

- Horizontal `DragGesture`. Convert translation to angular delta: `deltaAngle = -translation.width / pathRadius` (radians). During the drag, `scrollPosition` follows the finger continuously — no snapping mid-gesture.
- On release, use `predictedEndTranslation` to pick the landing index, clamp to `0...4`, and animate with `.spring(response: 0.45, dampingFraction: 0.8)`.
- No wrap-around. The first and last items stop hard at the ends with a slight rubber-band resistance during drag.
- Tapping any visible circle centres it with the same spring.
- `.sensoryFeedback(.selection, trigger: centredIndex)` on each change of centred item.

**Below the carousel**, updating with the centred item — crossfade the text block over 200ms, do not slide it:
- `displayMedium` serif: "Kai." — **the full stop is part of the rendering**
- `body` bold: the tagline
- `body` regular, in quotes: the sample line

Then `caption`: "Swipe to select*" and a bottom-anchored **Continue** (filled).

**Gradient assets.** Export all five circles from Figma as PNGs at 3× (`companion-maya.png` … `companion-nora.png`). Do not reproduce them with `SwiftUI.Gradient` — Figma mesh gradients will not match.

**Reduce Motion:** disable the arc animation and rotation. Fall back to a straight horizontal `ScrollView` with snapping, keeping scale and opacity falloff.

### 4.4 Onboarding 3 — `onboarding3.png`

- Header with back chevron
- `headingLarge`: "Good, what should I call you?"
- `caption`: "Give a nickname to yourself"
- Text field: height 52, radius 26, 1pt `border`, placeholder "Enter Your Name" in `inkSecondary`, centred text
- Bottom-anchored **Finish** (filled)

Skippable — if empty, proceed and leave `display_name` null. Sets `onboarding_completed = true`.

### 4.5 Chat — `chat.png`

**Header:** back chevron, then a centred two-line block — session title in `headingSmall`, date and time beneath in `caption` (`3rd August 2026 - 10:15pm`).

**Messages:**

*User* — right-aligned. `caption` serif label "You:" above the bubble, right-aligned. Bubble: `brand` fill, white text, radius 12, max width ~78% of screen, 12pt internal padding.

*Companion* — left-aligned. `caption` serif label "Kai:" above. **No bubble.** Plain `ink` text on the background, full width minus padding.

That asymmetry is deliberate — it makes the companion feel like a voice rather than a chat participant. Preserve it.

**Input row:** rounded field ("Send Message" placeholder) with a circular `brand` send button (arrow glyph) to its right, ~52pt diameter. Both sit above the tab bar.

**Cards** (crisis, waitlist, grounding) render inline in the message list — see §6.

### 4.6 History — `history.png`

- Header: "Recent Sessions"
- Rows: gradient thumbnail (~72×72, radius 12) on the left, then `titleSerif` session name and `caption` relative timestamp ("3 minutes ago", "About 2 days", "About a week")
- ~24pt vertical gap between rows
- Each thumbnail is a unique gradient. Generate deterministically from the conversation UUID so a session always shows the same image.
- **The whole row is tappable**, not just the title.
- Empty state: `caption` centred, "Your conversations will appear here."

### 4.7 Profile — `profile.png`

Entirely serif.

- Header: "Your Profile"
- `displayLarge` centred: the user's name
- `caption`: "Joined Hovio @ 31st July 2026"
- Full-width image card, radius 16, ~140pt tall
- Two rows, each with a `titleSerif` label, a trailing arrow glyph, and a 1pt divider beneath:
  - **Change AI Personality** → companion picker sheet
  - **Join Waitlist for Hovio** → waitlist sheet
- Footer, centred, `caption`, `inkSecondary`: version block

**Missing and required.** Add below the two existing rows, same styling:
- **Privacy Policy** → web view
- **Help** → `/help`
- **Delete Everything** → destructive, red label, double confirmation

These are App Store requirements, not optional. Match the existing row styling exactly.

---

## 5. Navigation

Three tabs: **History · New Chat · Me**. "New Chat" is the default on launch and opens the chat screen.

The companion switcher is **not** in the chat header in this design — it lives at Profile → Change AI Personality. Follow the design.

---

## 6. Screens with no design yet

These are required by `HOVIO.md` and are not in the Figma set. **Build them in the established system — do not invent a new visual language — and flag each one for Adon's review.**

| Screen | Notes |
|---|---|
| **Crisis card** | Inline in chat. Outline card, radius 12, `ink` text, one filled `brand` pill: "Call 14416". Calm and plain. **No red, no warning icons, no alarm styling.** |
| **Waitlist sheet** | Country, region, concern multi-select, budget band, email. Reuses `SelectablePill` and the onboarding3 field. |
| **Grounding card** | Inline in chat, outline card, short instruction text. |
| **Help screen** | Serif, profile-like. Crisis line for detected country, plus what Hovio is and isn't. Reachable pre-auth. |
| **Companion switcher sheet** | Reuse the onboarding2 carousel in a sheet. |
| **Loading / typing indicator** | Three dots in `inkSecondary`, positioned where the companion's text will appear. |
| **Error states** | Plain `caption` text inline. Never an alert dialog mid-conversation. |

---

## 7. Tap targets — read this before writing any button

The previous build shipped buttons where only the text was tappable. Here is why, and the rules that prevent it.

**Cause.** In SwiftUI, a view's hit region is its content, not its visual background — unless you say otherwise. A `Text` inside padding inside a coloured `RoundedRectangle` hits only on the glyphs. The padding is decoration; it isn't part of the shape.

**Rules, applied to every interactive element without exception:**

1. **`.contentShape()` after the background and overlay, before the tap handler.** Pass the same shape as the visual — `RoundedRectangle(cornerRadius: 28)` for pills, `Rectangle()` for rows.

2. **Size the label, not the button.** `.frame(maxWidth: .infinity)` and `.frame(height: 56)` go *inside* the `Button`'s label closure. Applying them outside leaves the label small and the frame empty.

3. **`.buttonStyle(.plain)` on every `Button`.** The default style adds its own hit-testing and press effects that fight custom backgrounds.

4. **Never `.onTapGesture` on a `Text`.** Use a `Button`. Tap gestures on text are the direct cause of this bug.

5. **Minimum 44×44 for anything tappable**, including back chevrons and tab items whose glyphs are smaller. Expand the frame, not the icon.

6. **List and carousel rows are one tap target.** Wrap the entire `HStack` in a `Button` with `.contentShape(Rectangle())` — not the title text.

**Verification, required at each checkpoint.** For every screen: tap each control 2pt inside its outer edge — top-left corner, bottom-right corner, and the middle of the padding on each side. Every one must fire. Then run the Accessibility Inspector's audit and confirm zero hit-target warnings. Report the result, screen by screen.

---

## 8. Motion

### Principle

This app is opened by people who are tired, upset, or awake at 2am. Motion here does one job: make the companion feel present and unhurried. It is not there to delight, reward, or celebrate.

The test for any animation: **does it make the app feel calmer, or does it make it feel eager?** Eager is wrong. If in doubt, cut it.

Every animation below must be disabled or reduced under `.accessibilityReduceMotion`. No exceptions, and no "reduced" version that still moves.

---

### 8.0 Motion foundation — read before writing any animation

Smoothness is not achieved by tuning individual animations. It comes from every animation in the app sharing the same small set of curves and obeying the same rules. Inconsistency is what reads as janky, even when each individual animation is fine.

**Define the whole vocabulary once**, in `DesignSystem/Motion.swift`:

```swift
enum Motion {
    /// Default. Almost everything uses this.
    static let smooth  = Animation.smooth(duration: 0.30)
    /// Discrete state changes — selection, toggles, taps.
    static let snappy  = Animation.snappy(duration: 0.22)
    /// Larger movements — screen content, carousel, sheets.
    static let gentle  = Animation.smooth(duration: 0.45)
    /// Content appearing or disappearing.
    static let fade    = Animation.easeInOut(duration: 0.20)
}
```

**No view may contain a literal animation.** No `.spring(response:...)`, no `.easeInOut(duration:)`, no `.default` inline. If a case genuinely needs a new curve, add it to `Motion` and use it by name. This single rule is most of what makes an app feel coherent.

**Springs, not easing curves.** `.smooth` and `.snappy` are spring-based and therefore **interruptible** — if the user taps again mid-animation, the spring retargets from its current position and velocity and keeps moving. An `easeInOut` cannot; it snaps. That snap is the single most common source of "this feels cheap." Reserve `.fade` for pure opacity, where interruption doesn't apply.

**`.smooth` never overshoots.** It is the non-bouncing spring preset. Do not use `.bouncy` anywhere in this app.

**Always scope with a value:**

```swift
.animation(Motion.smooth, value: isSelected)   // correct
.animation(Motion.smooth)                      // wrong — animates unrelated changes
```

The unscoped form animates every property change on that view, including ones you never intended, and is a frequent cause of unexplained drift and stutter.

**`withAnimation` always takes an explicit curve.** `withAnimation { }` uses `.default` and will be visibly out of step with everything else.

**Animate the smallest thing that works.** Prefer animating opacity and transform over layout. Layout animations invalidate the layout pass for the whole subtree; opacity and transform are composited on the GPU. Where a layout change is unavoidable — the input field growing, a card appearing in the message list — animate it deliberately and confirm it doesn't cascade into re-laying-out the entire scroll view.

**The interruptibility test, run on every animated control:** tap it five times rapidly. Every animation must flow into the next from wherever it currently is. If anything jumps, snaps, or resets to a start position, the curve is wrong or the state is being reset mid-animation.

### 8.0a The input field

The message field grows as the user types multiple lines. This is one of the most-touched interactions in the app and one of the easiest to get wrong.

- Grows from 52pt (single line) to a maximum of 120pt (roughly five lines), then scrolls internally
- Height changes animate with `Motion.smooth`, driven by the text's measured height
- The field, send button, and tab bar all move together as one unit — measure once and lay out from that single value. Animating them independently produces visible drift between them.
- The message list's bottom inset updates in the same animation transaction, so the last message stays put rather than sliding as the field grows
- Corner radius interpolates from 26 (capsule at one line) to 20 (rounded rect when tall), in the same transaction
- Keyboard appearance and dismissal use the system's own curve — do **not** wrap keyboard-driven layout in a custom animation, or it will fight the keyboard and stutter

### 8.0b Selection

Every selectable element — onboarding pills, the sign up / log in toggle, tab items, carousel circles — uses `Motion.snappy` and animates **colour and opacity only**. Nothing scales on selection. Scaling a pill on tap is a small toy-like gesture that undercuts the tone.

Press states: 0.97 scale while the finger is down, released with `Motion.snappy`. Applied via a shared `PressableButtonStyle`, never per-view.

---

### 8.1 Message arrival — the one that matters

This is the core moment of the product. Get this right before anything else.

Text arrives from the SSE stream in chunks. Do **not** render each chunk with a hard cut, and do **not** use a fixed-speed typewriter — a typewriter is slower than the stream and reads as fake.

**Technique: trailing fade-in by arrival time.**

Keep a per-character arrival timestamp as the stream fills the message. Render with `AttributedString`, setting each character's opacity as a function of how long ago it arrived:

```
opacity(c) = min(1, (now - arrivalTime(c)) / 0.35)
```

Drive `now` with a `TimelineView(.animation)`. The result is text that materialises with a soft leading edge, always keeping pace with the stream because it is driven by the stream. Characters older than 350ms are fully opaque and cost nothing.

Cap the fade window at 350ms. Longer feels laggy; shorter is invisible.

**Do not** animate layout while streaming — the message container grows as text arrives and that growth must not be animated, or the whole list judders. Wrap the height change in `withAnimation(nil)`.

**Auto-scroll:** follow the bottom of the stream, but stop following the instant the user scrolls up. Never yank them back down.

**Reduce Motion:** render each chunk at full opacity as it arrives. No fade.

### 8.2 Typing indicator

Three dots in `inkSecondary`, positioned exactly where the companion's first line will appear so the text doesn't jump when it replaces them.

**Not a bounce.** Bouncing dots read as chirpy and chatbot-like. Use a slow opacity breath:

- Each dot cycles opacity 0.25 → 1.0 → 0.25
- 1.6s per cycle, `.easeInOut`, repeating forever
- Dots staggered 0.2s apart
- No vertical movement at all

The slowness is the point. It reads as considering rather than typing.

**Reduce Motion:** static dots at 0.5 opacity.

### 8.3 Sending a message

- On send, the user's bubble scales in from 0.92 and fades from 0, using `Motion.smooth`.
- The input field clears immediately — never wait for the network. It also collapses back to 52pt in the same transaction as the bubble appearing, so the two read as one movement.
- The send button's arrow does a single `.symbolEffect(.bounce)` on tap.
- `.sensoryFeedback(.impact(weight: .light), trigger: sentCount)`

If the send fails, the bubble stays and gains a small `caption` retry affordance beneath it. It must not disappear — losing what someone typed is the worst possible failure in this app.

### 8.4 Tab bar

The active green pill **slides** between tabs rather than cutting.

```swift
@Namespace private var tabPill
// on the active item:
.matchedGeometryEffect(id: "activePill", in: tabPill)
```

Animated with `Motion.snappy`. Icon and label colours crossfade with `Motion.fade` — do not animate the colour with the spring or it lags behind the pill.

Note: the pill is a solid fill, not glass, so this is plain `matchedGeometryEffect`. Do not reach for `glassEffectID` here.

**Reduce Motion:** the pill cuts to position, colours still crossfade.

### 8.5 Companion carousel

Specified in §4.3, animated with `Motion.gentle`. The text block beneath crossfades with `Motion.fade` rather than sliding — sliding text alongside rotating circles is too much movement at once.

### 8.6 Onboarding transitions

Between onboarding screens: content slides horizontally 24pt and crossfades, using `Motion.gentle`. Subtle — the header and Continue button stay fixed, only the middle content moves.

Selection pills follow §8.0b.

**No completion celebration.** Finishing onboarding does not warrant confetti, a checkmark burst, or a success screen. It transitions directly into chat.

### 8.7 History

- Rows fade in with a 40ms stagger on first appearance only, never on return to the tab
- Tapping a row: standard push
- Thumbnails are static. Do not animate the gradients.

### 8.8 Email confirmation

Specified in §4.1a. This is the one place a small flourish is appropriate, because it is a genuine moment of progress and it is outside the emotional core of the app.

---

### 8.9 What not to build

These are prohibited, not merely discouraged:

| Never | Why |
|---|---|
| Animated entrance for the crisis card | It appears when someone is in distress. It should simply be there, instantly, with no motion drawing attention to itself. A card that swoops in performs concern rather than offering it. |
| Confetti, celebrations, success bursts | Nothing in this app is an achievement to be celebrated. |
| Streaks, progress rings, milestone animations | Gamifying emotional check-ins pressures people to open the app for the wrong reason. |
| Parallax, shimmer, glow, pulsing gradients | Decoration. Costs battery, adds nothing. |
| Skeleton loaders | The app is fast enough that they'd flash. Use a static empty state. |
| Bouncy spring on anything large | Playful physics on a full screen reads as a toy. |
| Animation that delays reaching the input field | Anything between the user and typing is a cost, not a feature. |

---

### 8.10 Performance

- Profile the chat screen in Instruments during a live stream. Target 60fps on an iPhone 12; that's a realistic floor for the India and Gulf user base.
- The trailing-fade renderer is the one place that could regress. If a long message drops frames, cap per-character opacity tracking at the last 200 characters and render everything before that fully opaque.
- Test the tab bar animation with the glass effect active — glass plus `matchedGeometryEffect` is the heaviest combination in the app.

---

## 9. Copy note

The profile footer reads `HOVIO - PHASE 1`. "Phase 1" is internal roadmap language and reads as unfinished to a user. Suggest `HOVIO — EARLY ACCESS` instead, but leave as-is unless Adon confirms.
