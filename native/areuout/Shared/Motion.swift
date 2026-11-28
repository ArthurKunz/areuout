import SwiftUI

// Bewegung in der App (Arthur, 2026-11-28; Prinzipien aus .agents/skills/apple-design):
// - Karte → Seite: eine Party öffnet sich aus ihrer Karte (Zoom-Übergang von iOS) und
//   schrumpft beim Schließen genau dorthin zurück.
// - Herkunft: ein Sheet wächst aus dem Knopf, der es öffnet.
// - Keine harten Schnitte: Inhalte, die nach dem Laden oder Filtern wechseln, gleiten
//   statt zu springen. Federn ohne Überschwingen, nichts davon sperrt Eingaben.
// „Bewegung reduzieren“: der Zoom wird von iOS selbst zur Überblendung, die eigenen
// Animationen werden kurz und linear.

/// Woher etwas geöffnet wurde: die Reihe (oder der Knopf) und die Party. Dieselbe Party in
/// zwei Reihen sind so zwei Quellen.
struct ZoomSource: Hashable {
    let row: String
    var party: UUID?
}

/// Eine aus einer Karte geöffnete Party, für `.sheet(item:)`.
struct OpenedParty: Identifiable {
    let party: PartySummary
    let row: String

    var id: ZoomSource { ZoomSource(row: row, party: party.id) }
}

extension EnvironmentValues {
    /// Namespace der Seite, die die geöffnete Party zeigt. Nil: kein Zoom, normales Sheet.
    @Entry var zoomNamespace: Namespace.ID?
    /// Namespace des Erstellen-Sheets (Tab-Leiste) und die Quelle des Plus auf dieser Seite.
    @Entry var createNamespace: Namespace.ID?
    @Entry var createSource: ZoomSource?
}

extension View {
    /// Macht die Ansicht zur Quelle eines Zoom-Übergangs, wenn die Seite einen Namespace hat.
    func zoomSource(_ id: some Hashable, in namespace: Namespace.ID?, cornerRadius: CGFloat = 20) -> some View {
        modifier(ZoomSourceModifier(id: AnyHashable(id), namespace: namespace, cornerRadius: cornerRadius))
    }

    /// Das Ziel: das Sheet zoomt aus der Quelle mit derselben ID.
    @ViewBuilder
    func zoomDestination(_ id: some Hashable, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
    }

    /// Wie `.animation(_:value:)`, bei „Bewegung reduzieren“ aber kurz und ohne Feder.
    func motion<V: Equatable>(_ animation: Animation = .smooth(duration: 0.35), value: V) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }
}

private struct ZoomSourceModifier: ViewModifier {
    let id: AnyHashable
    let namespace: Namespace.ID?
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace) { source in
                source.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
        } else {
            content
        }
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? .linear(duration: 0.15) : animation, value: value)
    }
}
