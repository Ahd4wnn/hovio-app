import Foundation

/// Mirrors `GET /personas` (api/app/routers/personas.py). `voice_prompt` is
/// intentionally excluded server-side — it's a model instruction, never
/// sent to the client.
struct Persona: Codable, Identifiable, Equatable {
    let slug: String
    let name: String
    let tagline: String
    let sampleLine: String
    let displayOrder: Int?

    var id: String { slug }

    enum CodingKeys: String, CodingKey {
        case slug, name, tagline
        case sampleLine = "sample_line"
        case displayOrder = "display_order"
    }
}
