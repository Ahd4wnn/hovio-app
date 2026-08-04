import Foundation

struct Profile: Decodable, Equatable {
    let id: String
    let displayName: String?
    let countryCode: String?
    let defaultPersona: String?
    let onboardingCompleted: Bool
    let concernTypes: [String]?
    /// Optional so the app keeps working against an API that predates the
    /// field being exposed.
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case countryCode = "country_code"
        case defaultPersona = "default_persona"
        case onboardingCompleted = "onboarding_completed"
        case concernTypes = "concern_types"
        case createdAt = "created_at"
    }
}

/// Every field optional so a caller sends only what it means to change.
///
/// The server drops `null`s before writing (`{k: v for k, v in ... if v is not
/// None}`), which means omitted keys are untouched — but it also means a field
/// **cannot be cleared back to null** through this endpoint.
struct ProfileUpdate: Encodable {
    var displayName: String?
    var countryCode: String?
    var defaultPersona: String?
    var concernTypes: [String]?
    var onboardingCompleted: Bool?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case countryCode = "country_code"
        case defaultPersona = "default_persona"
        case concernTypes = "concern_types"
        case onboardingCompleted = "onboarding_completed"
    }
}
