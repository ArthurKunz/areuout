import SwiftUI

/// Farbrollen aus Native Redesign Abschnitt 9. Die Akzentfarbe ist AccentColor im
/// Asset-Katalog und kommt über .tint / .accentColor. Sie bleibt neutral: hell fast
/// Schwarz (#1C1C1E), dunkel Weiß. Das Elektroblau #1E5CFF ist raus (Arthur 2026-12-02).
///
/// Jede Rolle hat einen hellen und einen dunklen Wert. Die dunklen Werte folgen Apples
/// Systemfarben für gruppierte Listen: Hintergrund Schwarz, Flächen #1C1C1E, Grautöne aus
/// systemGray3 bis 5 (Dark Mode, Arthur 2026-11-28).
///
/// Sheets wie bei Apple (Arthur 2026-12-05): Im Dark Mode liegt ein Sheet eine Stufe höher
/// ("elevated", HIG Dark Mode) und ist heller als der Bildschirm dahinter. Hintergrund
/// #1C1C1E statt Schwarz, Flächen #2C2C2E statt #1C1C1E, wie systemGroupedBackground und
/// secondarySystemGroupedBackground. Hell ändert sich nichts.
extension Color {
    static let appBackground = Color(light: 0xF5F5F7, dark: 0x000000, darkElevated: 0x1C1C1E)
    static let appSurface = Color(light: 0xFFFFFF, dark: 0x1C1C1E, darkElevated: 0x2C2C2E)
    static let appSeparator = Color(light: 0xDFE1E6, dark: 0x38383A)
    /// Neutrale Fläche für die Anmeldung mit Google und eigene Chat-Blasen: hell fast schwarz, dunkel fast weiß, wie Apple es umkehrt.
    static let appNeutralButton = Color(light: 0x2C2C2E, dark: 0xF2F2F7)
    /// Schrift auf `appNeutralButton`.
    static let appOnNeutralButton = Color(light: 0xFFFFFF, dark: 0x000000)
    /// Das Pink der Plakate (Arthur 2026-12-30). Nur für den Hauptknopf, Ausgewähltes, „Dabei“
    /// und Zähler, höchstens etwa 5 % eines Bildschirms. Navbar, Logo und Chat-Blasen bleiben neutral.
    static let appPink = Color(hex: 0xFF2E93)
    static let appPrimaryButton = appPink
    /// Hinterlegung der Symbole auf den Kacheln im Profil.
    static let appTileIcon = Color(light: 0x8E8E93, dark: 0x48484A)
    /// Schrift und Kreisel auf `appPrimaryButton`.
    static let appOnPrimaryButton = Color.white
    static let appPlaceholder = Color(light: 0xC4C4C6, dark: 0x48484A)
    /// Feiner Rand um Foto-Karten wie bei Apple TV: hebt die Kante vom Hintergrund ab,
    /// vor allem bei dunklen Bildern im Dark Mode (Arthur 2026-12-02).
    static let appCardBorder = Color(light: 0x000000, lightAlpha: 0.08, dark: 0xFFFFFF, darkAlpha: 0.18)
    static let appDestructive = Color(light: 0xEA3323, dark: 0xFF453A)
    /// Tab-Leiste wie bei Netflix: aktiver Tab strahlend Weiß (hell Schwarz). Die anderen
    /// dunkel in Hellgrau, hell in Dunkelgrau (Arthur 2026-12-02).
    static let appTabSelected = Color(light: 0x000000, dark: 0xFFFFFF)
    static let appTabInactive = Color(light: 0x48484A, dark: 0xB4B4B9)
    /// Hinterlegung eines gewählten Tabs in der Tab-Leiste.
    static let appSelectedFill = Color(light: 0x000000, lightAlpha: 0.07, dark: 0xFFFFFF, darkAlpha: 0.14)
    /// Die gedrehten Flächen im Hintergrund der Startseite.
    static let appBackgroundShape = Color(light: 0x000000, lightAlpha: 0.035, dark: 0xFFFFFF, darkAlpha: 0.06)
    /// Tönung des Glas-Kreises am Stift im Profil.
    static let appGlassTint = Color(light: 0xD9D9D9, dark: 0x3A3A3C)

    // Icon-Farben der Karten und Module. Weißes Symbol auf der Farbe, darum in beiden Modi gleich.
    // Jedes Symbol hat seine eigene Farbe, gleichmäßig über den Farbkreis verteilt, damit sich
    // keine zwei im Ton ähneln (Arthur 2026-12-02). Reihenfolge = Farbkreis.
    static let iconDate = Color(hex: 0xC83E2E)          // Rot
    static let iconMotto = Color(hex: 0xF29A2E)         // Orange
    static let iconQuestion = Color(hex: 0xF7CE46)      // Gelb
    static let iconPrice = Color(hex: 0xA3C93A)         // Limette
    static let iconTime = Color(hex: 0x65C466)          // Grün
    static let iconCategory = Color(hex: 0x5AC5B3)      // Türkis
    static let iconWebsite = Color(hex: 0x3AB7E8)       // Cyan
    static let iconLocation = Color(hex: 0x6E93FF)      // Hellblau
    static let iconOrganizer = Color(hex: 0x5E5CE6)     // Indigo
    static let iconPoll = Color(hex: 0xA855D8)          // Lila
    static let iconDresscode = Color(hex: 0xB13A73)     // Magenta
    static let iconParticipants = Color(hex: 0xF27BA6)  // Rosa
    static let iconDescription = Color(hex: 0x9A7B5B)   // Braun
    static let iconRequests = Color(hex: 0x8E8E93)      // Grau
    static let iconMinAge = Color(hex: 0x2E6E8E)        // Petrol (Mindestalter, 2026-12-05)
    static let iconChat = Color(hex: 0x34C759)          // Grün wie Apples Nachrichten (Chat, 2026-12-05)

    /// Aus "#RRGGBB", wie profiles.avatar_color es speichert.
    init(hexString: String) {
        self.init(hex: UInt32(hexString.dropFirst(), radix: 16) ?? 0)
    }

    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    /// Eine Farbe, die mit Hell und Dunkel wechselt, auch in Sheets und Menüs. Mit
    /// `darkElevated` nimmt sie dunkel in Sheets und Popovers diesen helleren Wert.
    init(light: UInt32, lightAlpha: CGFloat = 1, dark: UInt32, darkAlpha: CGFloat = 1, darkElevated: UInt32? = nil) {
        self.init(uiColor: UIColor { traits in
            guard traits.userInterfaceStyle == .dark else { return UIColor(hex: light, alpha: lightAlpha) }
            if let darkElevated, traits.userInterfaceLevel == .elevated {
                return UIColor(hex: darkElevated, alpha: darkAlpha)
            }
            return UIColor(hex: dark, alpha: darkAlpha)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
