import SwiftUI

/// One soft radial blob in a mesh. Position and radius are fractions of the
/// view's smaller dimension, so a palette renders identically at 72pt and 155pt.
struct MeshBlob {
    let color: Color
    let position: UnitPoint
    let radius: CGFloat
    var opacity: Double = 1
}

/// A recipe for one mesh: an angled base gradient, an optional diagonal light
/// band, and a handful of blobs on top.
struct MeshPalette {
    var baseStops: [Color]
    var baseStart: UnitPoint = .topLeading
    var baseEnd: UnitPoint = .bottomTrailing
    /// The bright diagonal streak. Kai's orange is the visible example in
    /// `design/onboarding2.PNG`.
    var band: Color?
    var bandOpacity: Double = 0.55
    var bandStart: UnitPoint = .bottomLeading
    var bandEnd: UnitPoint = .topTrailing
    var blobs: [MeshBlob] = []
}

/// The app's gradient art, standing in for Figma mesh exports.
///
/// `MeshGradient` is iOS 18+ and we target 17, so this fakes one: an angled
/// base gradient, an optional band, and blurred radial blobs, all scaled up
/// slightly before blurring so the blur samples real colour rather than pulling
/// transparency in at the clip edge.
///
/// One primitive, three uses — companion orbs (§4.3), history thumbnails
/// (§4.6) and the profile card (§4.7). Thumbnails are static; nothing here
/// animates (§8.7).
struct GradientMesh: View {
    let palette: MeshPalette
    var shape: AnyShape = AnyShape(Circle())

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)

            ZStack {
                LinearGradient(
                    colors: palette.baseStops,
                    startPoint: palette.baseStart,
                    endPoint: palette.baseEnd
                )

                if let band = palette.band {
                    LinearGradient(
                        stops: [
                            .init(color: band.opacity(0), location: 0.18),
                            .init(color: band.opacity(palette.bandOpacity), location: 0.46),
                            .init(color: band.opacity(palette.bandOpacity), location: 0.56),
                            .init(color: band.opacity(0), location: 0.84),
                        ],
                        startPoint: palette.bandStart,
                        endPoint: palette.bandEnd
                    )
                }

                ForEach(Array(palette.blobs.enumerated()), id: \.offset) { _, blob in
                    let diameter = side * blob.radius * 2
                    RadialGradient(
                        colors: [blob.color.opacity(blob.opacity), blob.color.opacity(0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: diameter / 2
                    )
                    .frame(width: diameter, height: diameter)
                    .position(
                        x: proxy.size.width * blob.position.x,
                        y: proxy.size.height * blob.position.y
                    )
                }
            }
            // Overscale before blurring so the softened edge is made of real
            // colour, then clip back to the intended silhouette.
            .scaleEffect(1.3)
            .blur(radius: side * 0.09)
            .clipShape(shape)
            .drawingGroup()
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Companion palettes

extension MeshPalette {
    /// Hand-tuned to `design/onboarding2.PNG`, which shows Maya (green), Kai
    /// (orange, with the diagonal band) and Ren (blue). Theo and Nora aren't
    /// visible in any mockup — their teal and plum are drawn from the thumbnail
    /// palette in `design/history.PNG` so the set reads as one family.
    static func companion(_ slug: String) -> MeshPalette {
        switch slug {
        case "maya":
            MeshPalette(
                baseStops: [Color(red: 0.60, green: 0.68, blue: 0.47),
                            Color(red: 0.16, green: 0.28, blue: 0.16)],
                blobs: [
                    MeshBlob(color: Color(red: 0.74, green: 0.82, blue: 0.58),
                             position: UnitPoint(x: 0.30, y: 0.26), radius: 0.42, opacity: 0.75),
                    MeshBlob(color: Color(red: 0.10, green: 0.20, blue: 0.11),
                             position: UnitPoint(x: 0.80, y: 0.82), radius: 0.40, opacity: 0.65),
                ]
            )
        case "kai":
            MeshPalette(
                baseStops: [Color(red: 0.63, green: 0.19, blue: 0.03),
                            Color(red: 0.96, green: 0.58, blue: 0.18)],
                band: Color(red: 0.99, green: 0.78, blue: 0.50),
                bandOpacity: 0.80,
                blobs: [
                    MeshBlob(color: Color(red: 0.48, green: 0.13, blue: 0.02),
                             position: UnitPoint(x: 0.20, y: 0.18), radius: 0.42, opacity: 0.80),
                    MeshBlob(color: Color(red: 1.00, green: 0.66, blue: 0.26),
                             position: UnitPoint(x: 0.82, y: 0.80), radius: 0.38, opacity: 0.70),
                ]
            )
        case "ren":
            MeshPalette(
                baseStops: [Color(red: 0.92, green: 0.95, blue: 0.97),
                            Color(red: 0.15, green: 0.44, blue: 0.75)],
                blobs: [
                    MeshBlob(color: .white,
                             position: UnitPoint(x: 0.33, y: 0.28), radius: 0.40, opacity: 0.85),
                    MeshBlob(color: Color(red: 0.08, green: 0.31, blue: 0.60),
                             position: UnitPoint(x: 0.84, y: 0.84), radius: 0.42, opacity: 0.75),
                ]
            )
        case "theo":
            MeshPalette(
                baseStops: [Color(red: 0.42, green: 0.84, blue: 0.81),
                            Color(red: 0.02, green: 0.44, blue: 0.45)],
                blobs: [
                    MeshBlob(color: Color(red: 0.76, green: 0.94, blue: 0.92),
                             position: UnitPoint(x: 0.34, y: 0.28), radius: 0.40, opacity: 0.80),
                    MeshBlob(color: Color(red: 0.01, green: 0.31, blue: 0.34),
                             position: UnitPoint(x: 0.80, y: 0.82), radius: 0.38, opacity: 0.60),
                ]
            )
        default: // nora
            MeshPalette(
                baseStops: [Color(red: 0.99, green: 0.95, blue: 0.90),
                            Color(red: 0.71, green: 0.20, blue: 0.42)],
                blobs: [
                    MeshBlob(color: Color(red: 0.91, green: 0.44, blue: 0.60),
                             position: UnitPoint(x: 0.62, y: 0.72), radius: 0.46, opacity: 0.75),
                    MeshBlob(color: Color(red: 1.00, green: 0.97, blue: 0.93),
                             position: UnitPoint(x: 0.28, y: 0.24), radius: 0.38, opacity: 0.85),
                ]
            )
        }
    }

    /// A palette derived deterministically from a conversation id, so a session
    /// always shows the same thumbnail (§4.6). Hues are drawn from the same
    /// green–teal–blue–plum family as the companions rather than the full wheel,
    /// which is what keeps a scrolling list looking like one set.
    static func seeded(_ seed: String) -> MeshPalette {
        var rng = SplitMix64(seed: Self.hash(seed))
        let family: [Double] = [0.28, 0.38, 0.50, 0.58, 0.90, 0.12]
        let hue = family[Int(rng.next() % UInt64(family.count))]
        let drift = rng.unit() * 0.06 - 0.03
        let light = Color(hue: (hue + drift).truncatingRemainder(dividingBy: 1),
                          saturation: 0.28 + rng.unit() * 0.18,
                          brightness: 0.94)
        let deep = Color(hue: (hue + drift + 0.03).truncatingRemainder(dividingBy: 1),
                         saturation: 0.55 + rng.unit() * 0.25,
                         brightness: 0.62 + rng.unit() * 0.18)
        let accent = Color(hue: (hue + 0.10).truncatingRemainder(dividingBy: 1),
                           saturation: 0.42, brightness: 0.88)
        return MeshPalette(
            baseStops: [light, deep],
            baseStart: rng.unit() > 0.5 ? .topLeading : .top,
            blobs: [
                MeshBlob(color: accent,
                         position: UnitPoint(x: 0.25 + rng.unit() * 0.3, y: 0.22 + rng.unit() * 0.3),
                         radius: 0.42, opacity: 0.75),
                MeshBlob(color: deep,
                         position: UnitPoint(x: 0.6 + rng.unit() * 0.3, y: 0.65 + rng.unit() * 0.3),
                         radius: 0.40, opacity: 0.60),
            ]
        )
    }

    /// FNV-1a. `String.hashValue` is salted per launch and would give a
    /// conversation a different thumbnail every time the app opened.
    private static func hash(_ string: String) -> UInt64 {
        var value: UInt64 = 0xcbf29ce484222325
        for byte in string.utf8 {
            value ^= UInt64(byte)
            value &*= 0x100000001b3
        }
        return value
    }
}

/// Small deterministic PRNG, so a given seed always produces the same mesh.
private struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}
