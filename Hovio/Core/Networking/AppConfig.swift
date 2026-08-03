import Foundation

enum AppConfig {
    static var supabaseURL: URL {
        guard
            let value = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
            let url = URL(string: value)
        else {
            fatalError("Missing or invalid SUPABASE_URL in Info.plist — check Config.xcconfig")
        }
        return url
    }

    static var supabaseAnonKey: String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String else {
            fatalError("Missing SUPABASE_ANON_KEY in Info.plist — check Config.xcconfig")
        }
        return value
    }

    static var apiBaseURL: URL {
        guard
            let value = Bundle.main.object(forInfoDictionaryKey: "API_BASE_URL") as? String,
            let url = URL(string: value)
        else {
            fatalError("Missing or invalid API_BASE_URL in Info.plist — check Config.xcconfig")
        }
        return url
    }
}
