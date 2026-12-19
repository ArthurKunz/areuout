import AuthenticationServices
import SwiftUI

/// Startseite (Mockup A · Foto-Collage, Arthur 2026-12-09): oben schräge Party-Fotos wie
/// die Pins in Explore, darunter zentriert `areuout` und ein Satz, dann Apple, Google oder
/// E-Mail. Apple und Google melden direkt an, egal ob das Konto neu ist oder nicht.
struct WelcomeView: View {
    @Environment(AuthModel.self) private var auth
    @State private var showEmail = false
    @State private var errorMessage: String?
    @Environment(\.launchRevealed) private var revealed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Aufbau nach der Startanimation: erst die Fotos, dann Logo und Satz, dann die Knöpfe.
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            VStack(spacing: 12) {
                WelcomeCollage(shown: shown)
                    .frame(maxHeight: .infinity)

                VStack(spacing: 12) {
                    // Das Logo: Schriftzug, bei dem das o der Mond mit Funkeln ist.
                    Image("LogoCombined")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 50)
                        .foregroundStyle(.primary)
                        .accessibilityLabel("areuout")
                    Text("Partys in Leipzig. Sehen, wer hingeht, und dabei sein.")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(.bottom, 16)
                .entrance(shown, delay: 0.18, reduceMotion: reduceMotion)

                VStack(spacing: 12) {
                    // Apple und Google mit demselben Knopf-Stil, damit Schrift und Größe gleich sind
                    // (Arthur, 2026-11-22). Apple erlaubt einen eigenen Knopf mit seinem Logo.
                    WelcomeButton(title: "Mit Apple fortfahren", tint: Color(light: 0x000000, dark: 0xFFFFFF), foreground: .appOnPrimaryButton) {
                        Image(systemName: "apple.logo").font(.system(size: 18, weight: .medium))
                    } action: {
                        Task { await signInWithApple() }
                    }

                    WelcomeButton(title: "Mit Google fortfahren", tint: .appPrimaryButton, foreground: .appOnPrimaryButton) {
                        Image("GoogleLogo").resizable().frame(width: 18, height: 18)
                    } action: {
                        Task { await signInWithGoogle() }
                    }

                    WelcomeButton(title: "Weiter mit Email", tint: .appSeparator, foreground: Color(.label)) {
                        EmptyView()
                    } action: {
                        showEmail = true
                    }

                    Text(Self.consentText)
                        .font(.caption2)
                        .foregroundStyle(Color(.secondaryLabel))
                        .tint(Color(.secondaryLabel))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .entrance(shown, delay: 0.3, reduceMotion: reduceMotion)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .task(id: revealed) {
            if revealed { shown = true }
        }
        .sheet(isPresented: sheetBinding) {
            Group {
                if auth.phase == .onboarding {
                    OnboardingView()
                } else {
                    EmailFlowView { showEmail = false }
                }
            }
            .interactiveDismissDisabled(auth.phase == .onboarding)
        }
        .alert("Das ging nicht", isPresented: errorBinding) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// Ein Sheet für beides: der E-Mail-Weg und danach das Onboarding. So muss kein Sheet
    /// geschlossen und ein anderes geöffnet werden.
    private var sheetBinding: Binding<Bool> {
        Binding(
            get: { showEmail || auth.phase == .onboarding },
            set: { if !$0 { showEmail = false } }
        )
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func signInWithApple() async {
        let nonce = AuthService.makeNonce()
        do {
            let credential = try await AppleAuthorization.request(scopes: [.fullName, .email], nonceHashed: nonce.hashed)
            try await AuthService.signInWithApple(credential: credential, rawNonce: nonce.raw)
        } catch {
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            show(error)
        }
    }

    /// Die Zustimmung unten: Links in demselben Grau wie der Text, nur unterstrichen.
    private static var consentText: AttributedString {
        var text = (try? AttributedString(markdown: "Mit „Google“ oder „Apple“ stimmst du den [Nutzungsbedingungen](https://www.areuout.com/nutzungsbedingungen) und der [Datenschutzerklärung](https://www.areuout.com/datenschutz) zu.")) ?? AttributedString()
        for run in text.runs where run.link != nil {
            text[run.range].underlineStyle = .single
        }
        return text
    }

    private func signInWithGoogle() async {
        do {
            try await AuthService.signInWithGoogle()
        } catch {
            show(error)
        }
    }

    private func show(_ error: Error) {
        let message = AuthService.message(for: error)
        if !message.isEmpty { errorMessage = message }
    }
}

/// Oben auf der Startseite: drei schräge Party-Fotos mit weißem Rand wie die Pins in Explore,
/// dazu die rote Stapel-Zahl, `Lena ist dabei` und ein Ortsschild. Nur Deko, nicht antippbar.
private struct WelcomeCollage: View {
    /// Falsch: Die Fotos liegen klein und gerade in der Mitte. Wahr: Sie fächern sich auf.
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            // Die Collage ist für 402 × 372 Punkte entworfen und skaliert mit der Höhe.
            let k = min(w / 402, h / 372, 1.15)
            ZStack {
                photo("WelcomePhoto1", width: 150, height: 184, angle: -8, from: CGSize(width: 104, height: 64), delay: 0)
                    .position(x: w / 2 - 104, y: h / 2 - 64)
                photo("WelcomePhoto2", width: 160, height: 196, angle: 7, from: CGSize(width: -92, height: 82), delay: 0.05)
                    .position(x: w / 2 + 92, y: h / 2 - 82)
                photo("WelcomePhoto3", width: 170, height: 206, angle: -2, from: CGSize(width: -2, height: -95), delay: 0.1)
                    .position(x: w / 2 + 2, y: h / 2 + 95)
                Text("3")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(minWidth: 34, minHeight: 34)
                    .background(Color.red, in: Circle())
                    .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                    .pop(shown, delay: 0.4, reduceMotion: reduceMotion)
                    .position(x: w / 2 + 80, y: h / 2 - 2)
                chip {
                    Text("LS")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Color(hexString: "#EB4C46"), in: Circle())
                    Text("Lena ist dabei")
                }
                .pop(shown, delay: 0.48, reduceMotion: reduceMotion)
                .position(x: w / 2 - 118, y: h / 2 + 50)
                chip {
                    Image(systemName: "mappin").font(.footnote.weight(.bold))
                    Text("Connewitz")
                }
                .pop(shown, delay: 0.56, reduceMotion: reduceMotion)
                .position(x: w / 2 + 112, y: h / 2 + 172)
            }
            .scaleEffect(k)
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func photo(_ name: String, width: CGFloat, height: CGFloat, angle: Double, from offset: CGSize, delay: Double) -> some View {
        Image(name)
            .resizable()
            .scaledToFill()
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white, lineWidth: 4)
            }
            .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
            .rotationEffect(.degrees(shown || reduceMotion ? angle : 0))
            .scaleEffect(shown || reduceMotion ? 1 : 0.7)
            .offset(shown || reduceMotion ? .zero : offset)
            .opacity(shown ? 1 : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.7, bounce: 0.3).delay(delay), value: shown)
    }

    private func chip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 7) { content() }
            .font(.footnote.weight(.bold))
            .padding(.leading, 5)
            .padding(.trailing, 12)
            .frame(height: 34)
            .glassEffect(.regular, in: Capsule())
    }
}

/// Ein Knopf der Startseite: gleiche Form, Höhe und Schrift für Apple, Google und E-Mail.
private struct WelcomeButton<Icon: View>: View {
    let title: String
    let tint: Color
    let foreground: Color
    @ViewBuilder let icon: Icon
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                icon
                Text(title)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.extraLarge)
        .tint(tint)
    }
}

private extension View {
    /// Gleitet von unten ein und blendet auf.
    func entrance(_ shown: Bool, delay: Double, reduceMotion: Bool) -> some View {
        self
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 24)
            .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.6, bounce: 0.2).delay(delay), value: shown)
    }

    /// Springt aus dem Nichts auf, für die kleinen Schilder an der Collage.
    func pop(_ shown: Bool, delay: Double, reduceMotion: Bool) -> some View {
        self
            .scaleEffect(shown || reduceMotion ? 1 : 0.3)
            .opacity(shown ? 1 : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.45, bounce: 0.5).delay(delay), value: shown)
    }
}
