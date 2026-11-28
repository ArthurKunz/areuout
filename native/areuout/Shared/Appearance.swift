import SwiftUI
import UIKit

/// Darstellung der App, im Profil wählbar (Arthur, 2026-11-28): wie bei Apple System, Hell
/// oder Dunkel. Standard ist System, also folgt areuout der iPhone-Einstellung, auch schon
/// auf der Startseite vor dem Login. Gespeichert pro Gerät, nicht im Konto.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Hell"
        case .dark: "Dunkel"
        }
    }

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    private var style: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    /// Setzt die Darstellung am Fenster statt mit `.preferredColorScheme`: so wechseln auch
    /// Sheets, Menüs, Alerts und die Tastatur mit, und `System` springt sauber zurück.
    func apply() {
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}

extension View {
    /// Hält die gewählte Darstellung am Fenster aktuell, beim Start und bei jeder Änderung.
    func appliesAppearance() -> some View {
        modifier(AppearanceModifier())
    }
}

private struct AppearanceModifier: ViewModifier {
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { appearance.apply() }
            .onChange(of: appearance) { appearance.apply() }
            // Fenster, die später dazukommen (etwa nach dem Wechsel aus dem Hintergrund).
            .onChange(of: scenePhase) { if scenePhase == .active { appearance.apply() } }
    }
}
