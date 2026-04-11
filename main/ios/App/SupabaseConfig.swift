import Foundation

struct SupabaseConfig {
    let url: URL
    let anonKey: String
    var projectHost: String {
        url.host ?? url.absoluteString
    }

    static func loadFromBundle() throws -> SupabaseConfig {
        guard
            let fileURL = Bundle.main.url(forResource: "SupabaseConfig", withExtension: "plist"),
            let data = try? Data(contentsOf: fileURL),
            let raw = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
            let urlString = raw["SUPABASE_URL"],
            let anonKey = raw["SUPABASE_ANON_KEY"],
            let url = URL(string: urlString)
        else {
            throw SupabaseConfigError.missingFile
        }

        if urlString.contains("YOUR_PROJECT_ID") || anonKey.contains("YOUR_SUPABASE_ANON_KEY") {
            throw SupabaseConfigError.placeholderValues
        }

        return SupabaseConfig(url: url, anonKey: anonKey)
    }
}

enum SupabaseConfigError: LocalizedError {
    case missingFile
    case placeholderValues

    var errorDescription: String? {
        switch self {
        case .missingFile:
            return "SupabaseConfig.plist is missing from the app bundle."
        case .placeholderValues:
            return "Replace the placeholder values in SupabaseConfig.plist with your Supabase project URL and anon key."
        }
    }
}
