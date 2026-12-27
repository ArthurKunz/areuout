import Foundation

/// Werte aus Info.plist, die dort über Local.xcconfig landen (siehe Local.xcconfig.example).
nonisolated enum AppConfig {
    /// In Testversionen mit dem Startargument -supabaseURL umstellbar, etwa auf eine lokale Testdatenbank.
    static let supabaseURL: URL = {
        #if DEBUG
        if let url = testAddress("supabaseURL") { return url }
        #endif
        guard let host = Bundle.main.object(forInfoDictionaryKey: "SupabaseHost") as? String,
              !host.isEmpty, !host.hasPrefix("$("),
              let url = URL(string: "https://\(host)") else {
            fatalError("SupabaseHost fehlt: native/Local.xcconfig anlegen (Vorlage: Local.xcconfig.example)")
        }
        return url
    }()

    static let supabaseAnonKey: String = {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SupabaseAnonKey") as? String,
              !key.isEmpty, !key.hasPrefix("$(") else {
            fatalError("SupabaseAnonKey fehlt: native/Local.xcconfig anlegen (Vorlage: Local.xcconfig.example)")
        }
        return key
    }()

    /// Die Website, von der die App Rechtstexte lädt. In Testversionen lässt sie sich mit dem
    /// Startargument -websiteURL umstellen, etwa auf einen lokalen Server.
    static let websiteURL: URL = {
        #if DEBUG
        if let url = testAddress("websiteURL") { return url }
        #endif
        return URL(string: "https://www.areuout.com")!
    }()

    #if DEBUG
    /// Adresse aus dem Startargument, etwa -supabaseURL. Testversionen merken sie sich, damit die App
    /// auch über ihr Symbol wieder beim Testserver landet. `live` schaltet zurück auf die echten Daten.
    private static func testAddress(_ name: String) -> URL? {
        let arguments = ProcessInfo.processInfo.arguments
        let key = "test-\(name)"
        if let index = arguments.firstIndex(of: "-\(name)"), index + 1 < arguments.count {
            UserDefaults.standard.set(arguments[index + 1], forKey: key)
        }
        guard let value = UserDefaults.standard.string(forKey: key), value != "live" else { return nil }
        return URL(string: value)
    }
    #endif
}
