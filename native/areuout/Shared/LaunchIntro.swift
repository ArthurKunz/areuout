import SwiftUI

/// Startanimation beim Öffnen der App (Arthur, 2026-12-11, zweite Fassung): Das Logo bleibt
/// ein Stück. Es kommt weich aus der Unschärfe nach vorne, wächst dabei ganz langsam weiter
/// und löst sich dann mit Unschärfe auf, während die App darunter einblendet. Der Systemstart
/// zeigt nur die Hintergrundfarbe, daher geht die Animation nahtlos daraus hervor.
struct LaunchIntro: View {
    /// Ob die App weiß, was sie zeigen soll. Bis dahin bleibt das Logo stehen (höchstens ein paar Sekunden).
    let isReady: () -> Bool
    /// Beginn des Ausblendens: Die Seite darunter darf jetzt einblenden.
    let onReveal: () -> Void
    /// Animation fertig, die Ebene kann weg.
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    /// Langsames Weiterwachsen, solange das Logo steht: wirkt lebendig, ohne zu zappeln.
    @State private var drift = false
    @State private var leaving = false

    var body: some View {
        ZStack {
            Color.appBackground
                .opacity(leaving ? 0 : 1)

            Image("LogoSymbol")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.primary)
                .frame(width: 96, height: 99)
                .scaleEffect(scale)
                .offset(y: shown || reduceMotion ? 0 : 10)
                .blur(radius: reduceMotion ? 0 : (shown && !leaving ? 0 : 14))
                .opacity(shown && !leaving ? 1 : 0)
        }
        .ignoresSafeArea()
        .allowsHitTesting(!leaving)
        .accessibilityHidden(true)
        .task { try? await run() }
    }

    private var scale: CGFloat {
        if reduceMotion { return 1 }
        if leaving { return 1.18 }
        if !shown { return 0.86 }
        return drift ? 1.04 : 1
    }

    private func run() async throws {
        try await waitUntilSmooth()
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.3)) { shown = true }
            try await pause(0.6)
        } else {
            withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.9)) { shown = true }
            withAnimation(.easeInOut(duration: 2.4).delay(0.5)) { drift = true }
            try await pause(1.05)
        }

        // Auf die Anmeldung warten, höchstens 4 Sekunden.
        var waited = 0.0
        while !isReady() && waited < 4 {
            try await pause(0.05)
            waited += 0.05
        }

        onReveal()
        withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .timingCurve(0.7, 0, 0.84, 0, duration: 0.5)) { leaving = true }
        try await pause(0.5)
        onFinish()
    }

    /// Beim Kaltstart ist der Hauptthread anfangs belegt und iOS zeigt noch den Systemstart.
    /// Liefe die Animation jetzt, wäre sie vorbei, bevor man sie sieht. Daher erst starten,
    /// wenn drei kurze Pausen hintereinander pünktlich enden (höchstens 2 Sekunden warten).
    private func waitUntilSmooth() async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(2)
        var smooth = 0
        while smooth < 3 && clock.now < deadline {
            let start = clock.now
            try await pause(0.03)
            smooth = clock.now - start < .milliseconds(60) ? smooth + 1 : 0
        }
    }

    /// Wirft, wenn die Ansicht verschwindet; dann endet die Animation, statt ohne Pausen durchzulaufen.
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }
}

extension EnvironmentValues {
    /// Wird wahr, sobald die Startanimation die App freigibt. Die Startseite baut sich dann auf.
    @Entry var launchRevealed = true
}

/// Ladeanzeige mit dem areuout-Symbol statt des grauen Kreises (Logo-Mockup Stelle 7):
/// Der Mond steht, das Funkeln pulsiert. Nur, wo eine Seite wirklich auf ihre Daten wartet.
struct LogoLoader: View {
    var size: CGFloat = 30
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Image("LogoRing").resizable().scaledToFit()
            Image("LogoSparkle").resizable().scaledToFit()
                .phaseAnimator([false, true]) { sparkle, bright in
                    sparkle
                        .scaleEffect(reduceMotion ? 1 : (bright ? 1.25 : 0.8), anchor: UnitPoint(x: 0.785, y: 0.208))
                        .rotationEffect(.degrees(reduceMotion ? 0 : (bright ? 15 : -10)), anchor: UnitPoint(x: 0.785, y: 0.208))
                        .opacity(bright ? 1 : 0.45)
                } animation: { _ in .easeInOut(duration: 0.6) }
        }
        .foregroundStyle(.primary)
        .frame(width: size, height: size * 1.03)
        .accessibilityElement()
        .accessibilityLabel("Lädt")
    }
}
