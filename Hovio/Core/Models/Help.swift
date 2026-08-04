import Foundation

struct HelpInfo: Decodable {
    let about: String
}

/// One struct for two serializations. `GET /help/crisis-line` returns all seven
/// keys with nulls; the SSE `done` frame's `crisis_line` omits absent keys
/// entirely — so everything except `available` is optional.
struct CrisisLine: Decodable, Equatable {
    let available: Bool
    let countryCode: String?
    let name: String?
    let phone: String?
    let hours: String?
    let note: String?
    /// Only present on the unavailable branch, pointing at findahelpline.com.
    let message: String?

    enum CodingKeys: String, CodingKey {
        case available, name, phone, hours, note, message
        case countryCode = "country_code"
    }

    /// Digits only, for `tel:`. Numbers are stored display-formatted.
    var dialURL: URL? {
        guard let phone else { return nil }
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        return digits.isEmpty ? nil : URL(string: "tel:\(digits)")
    }
}
