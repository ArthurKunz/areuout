import SwiftUI

// Laden, Fehler und Antippen einheitlich in der ganzen App (Arthur, 2026-12-11):
// - Laden: das areuout-Symbol pulsiert, erscheint aber erst nach einem Moment, damit es bei
//   schnellem Laden nicht kurz aufblitzt.
// - Fertig geladen: Inhalte blenden weich ein und steigen dabei ein paar Punkte auf.
// - Nicht geladen: immer dieselbe Seite mit Symbol, Satz und `Nochmal versuchen`.
// - Antippen: Karten und Kacheln geben beim Drücken leicht nach.

/// Ladeanzeige für eine ganze Seite oder Liste: das pulsierende Symbol, nach 0,25 Sekunden.
/// Steht immer genau in der Mitte (Arthur 2026-12-17). Auf Seiten, die scrollen, gehört sie
/// deshalb ins `.overlay` der ScrollView, nicht in ihren Inhalt.
struct PageLoader: View {
    var size: CGFloat = 30
    @State private var visible = false

    var body: some View {
        LogoLoader(size: size)
            .opacity(visible ? 1 : 0)
            .scaleEffect(visible ? 1 : 0.9)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Mitte des Bildschirms, nicht der Fläche unter der Titelleiste.
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .task {
                try? await Task.sleep(for: .milliseconds(250))
                withAnimation(.smooth(duration: 0.3)) { visible = true }
            }
    }
}

/// Eine Seite oder Liste konnte nicht geladen werden. Während des neuen Versuchs pulsiert
/// das Symbol, der Knopf ist dann gesperrt.
struct LoadFailedView: View {
    let message: String
    let retry: () async -> Void
    @State private var retrying = false

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Nicht geladen")
            } icon: {
                Group {
                    if retrying {
                        LogoLoader(size: 56)
                    } else {
                        Image("LogoSymbol")
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 56, height: 58)
            }
        } description: {
            Text(message)
        } actions: {
            Button {
                Task {
                    withAnimation(.smooth(duration: 0.25)) { retrying = true }
                    await retry()
                    withAnimation(.smooth(duration: 0.25)) { retrying = false }
                }
            } label: {
                Text("Nochmal versuchen").padding(.horizontal, 6)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .disabled(retrying)
        }
    }
}

extension AnyTransition {
    /// Für Inhalte, die nach dem Laden erscheinen: weich einblenden und leicht aufsteigen.
    static var reveal: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 10)),
            removal: .opacity
        )
    }
}

/// Karten und Kacheln: geben beim Drücken leicht nach und federn zurück.
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.25), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}
