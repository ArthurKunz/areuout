import SwiftUI

/// Entscheidet, was die App zeigt: Start und Login, Onboarding oder die App selbst.
struct RootView: View {
    @State private var auth = AuthModel()
    @State private var introShown = true
    @State private var introRevealed = false
    /// Begrüßung nach dem Onboarding: wahr, sobald sie sich auflöst und die App freigibt.
    @State private var entryRevealed = false

    #if DEBUG
    init() {
        // Zusätzlich zu einer Vorschau: jede Party zeigt Beispiel-Freunde (Freunde gehen hin).
        if ProcessInfo.processInfo.arguments.contains("-uiPreviewFriends") {
            FriendsGoing.shared.showsSamples = true
        }
    }
    #endif

    var body: some View {
        #if DEBUG
        // Nur im Simulator zum Ansehen der Oberfläche ohne Login: Startargument -uiPreviewTabs.
        if ProcessInfo.processInfo.arguments.contains("-uiPreviewFirstEntry") {
            FirstEntryPreview()
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewFailed") {
            // Einheitliche Seite `Nicht geladen`; der Knopf wartet 2 Sekunden.
            LoadFailedView(message: "Diese Party konnte nicht geladen werden.") {
                try? await Task.sleep(for: .seconds(2))
            }
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewIntro") {
            // Startanimation, die auf dem Symbol stehen bleibt (wartet bis zu 4 Sekunden).
            LaunchIntro(isReady: { false }, onReveal: {}, onFinish: {})
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewTabs") {
            MainTabView().environment(auth)
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewProfile") {
            ProfileView(sample: PartySummary.samples())
                .environment(ProfileStore.sample())
                .environment(PartyFeed())
                .overlay(alignment: .bottom) {
                    BottomBar(selection: .constant(.profile), onCreated: { _ in })
                        .opacity(BottomBarState.shared.hidden ? 0 : 1)
                }
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewNotice") {
            ProfileView(sample: PartySummary.samples())
                .environment(ProfileStore.sample())
                .environment(PartyFeed())
                .profileNotice(force: true)
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewCode") {
            // Login-Schritt `Code` ohne echte Mail (Mockup A, 2026-12-09).
            EmailFlowView(start: .code, email: "lena@mail.de") {}.environment(auth)
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewOnboarding") {
            OnboardingView().environment(auth)
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewExplore") {
            ExploreView(sample: ProcessInfo.processInfo.arguments.contains("empty") ? [] : PartySummary.exploreSamples())
                .environment(ProfileStore.sample())
                .environment(PartyFeed())
                .overlay(alignment: .bottom) { BottomBar(selection: .constant(.explore), onCreated: { _ in }) }
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewParties") {
            PartiesView(openProfile: {}, sample: ProcessInfo.processInfo.arguments.contains("empty") ? [] : PartySummary.samples())
                .environment(ProfileStore.sample())
                .environment(PartyFeed())
        } else if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-uiPreviewDetailSheet") {
            // Wie -uiPreviewDetail, aber als echtes Sheet über der Party-Liste (elevated Farben).
            let arguments = ProcessInfo.processInfo.arguments
            let variant = arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
            DetailSheetPreview(variant: variant)
        } else if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-uiPreviewDetail") {
            let arguments = ProcessInfo.processInfo.arguments
            let variant = arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
            PartyDetailView(model: .sample(variant: variant)).environment(ProfileStore.sample())
        } else if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-uiPreviewCreate") {
            // Erstellen ohne Login; `-uiPreviewCreate filled` mit Bild und ein paar Angaben.
            let arguments = ProcessInfo.processInfo.arguments
            let variant = arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
            PartyFormView(mode: .create, draft: variant == "filled" ? .previewSample : variant == "public" ? .previewPublic : PartyDraft()) { _ in }
                .environment(ProfileStore.sample())
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewChat") {
            PartyChatView(
                model: .sample(), title: "Hausparty", subtitle: "13 Personen",
                imageURL: AppConfig.websiteURL.appending(path: "backgrounds/bg-1.jpg"),
                myUserID: PartyChatModel.sampleMe
            )
        } else if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-uiPreviewDM") {
            // Direktnachricht; `-uiPreviewDM readonly` zeigt sie nach dem Entfreunden.
            let arguments = ProcessInfo.processInfo.arguments
            let readOnly = arguments.indices.contains(index + 1) && arguments[index + 1] == "readonly"
            PartyChatView(
                model: .sample(), title: "Lena Schmidt", subtitle: nil, imageURL: nil,
                myUserID: PartyChatModel.sampleMe,
                partner: ChatPartner(userID: UUID(), firstname: "Lena", lastname: "Schmidt", avatarURL: "https://www.areuout.com/website/avatars/lena.jpg",
                                     avatarColor: "#F27BA6", canSend: !readOnly)
            )
            .environment(ProfileStore.sample())
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewGrowth") {
            NavigationStack { GrowthView(sample: GrowthWeek.samples) }
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewBringFriends") {
            Color.appBackground.sheet(isPresented: .constant(true)) {
                BringFriendsSheet(detail: PartyDetailModel.sample(variant: "public").detail!, url: AppConfig.websiteURL) {}
            }
        } else if ProcessInfo.processInfo.arguments.contains("-uiPreviewGuests") {
            GuestListSheet(partyID: UUID(), maxGuests: 3, isHost: true, sample: GuestRow.samples())
                .environment(ProfileStore.sample())
        } else {
            content
        }
        #else
        content
        #endif
    }

    private var content: some View {
        // Die Startanimation als feste zweite Ebene, damit der Wechsel von Laden zu Startseite
        // sie nicht neu anlegt und abbricht.
        ZStack {
            Group {
                switch auth.phase {
                case .loading:
                    // Die Startanimation liegt darüber; danach erst ein Ladekreis, falls es noch dauert.
                    LogoLoader()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ignoresSafeArea()
                        .opacity(introShown ? 0 : 1)
                case .signedOut where auth.canLookAround && !auth.wantsLogin:
                    MainTabView(isGuest: true).id("guest")
                case .signedOut, .onboarding:
                    WelcomeView()
                case .signedIn:
                    MainTabView().id("member")
                case .failed(let message):
                    LoadFailedView(message: message) { await auth.refresh() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appBackground)
            .environment(\.launchRevealed, introRevealed)
            .environment(\.firstEntryRevealed, auth.welcomeName == nil || entryRevealed)

            if introShown {
                LaunchIntro(isReady: { [auth] in auth.phase != .loading }) {
                    introRevealed = true
                } onFinish: {
                    introShown = false
                }
                .zIndex(1)
            }

            if auth.phase == .signedIn, let name = auth.welcomeName {
                FirstEntryIntro(name: name) {
                    entryRevealed = true
                } onFinish: {
                    auth.welcomeName = nil
                    entryRevealed = false
                }
                .zIndex(2)
            }
        }
        .motion(value: auth.wantsLogin)
        .environment(auth)
        #if DEBUG
        // Ohne Associated Domains (Simulator): `-openLink https://www.areuout.com/e/<code>`.
        .task {
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-openLink"), index + 1 < arguments.count, let url = URL(string: arguments[index + 1]) {
                _ = DeepLinkRouter.shared.handle(url)
            }
        }
        #endif
        .task { await auth.start() }
    }
}

#if DEBUG
/// -uiPreviewFirstEntry: Begrüßung nach dem Onboarding über Explore, mit dem Aufbau darunter.
private struct FirstEntryPreview: View {
    @State private var greeting = true
    @State private var revealed = false

    var body: some View {
        ZStack {
            ExploreView(sample: PartySummary.exploreSamples())
                .environment(ProfileStore.sample())
                .environment(PartyFeed())
                .scaleEffect(revealed ? 1 : 1.06)
                .opacity(revealed ? 1 : 0)
                .overlay(alignment: .bottom) {
                    BottomBar(selection: .constant(.explore), onCreated: { _ in })
                        .offset(y: revealed ? 0 : 140)
                        .opacity(revealed ? 1 : 0)
                        .animation(.spring(duration: 0.7, bounce: 0.2).delay(0.25), value: revealed)
                }
                .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 1.0), value: revealed)
            if greeting {
                FirstEntryIntro(name: "Lena") { revealed = true } onFinish: { greeting = false }
            }
        }
    }
}

/// -uiPreviewDetailSheet: die Party-Liste mit dem Detail als Sheet darüber. Das Sheet lässt
/// sich schließen wie echt; ein Tipp auf "Detail öffnen" zeigt es wieder.
private struct DetailSheetPreview: View {
    let variant: String?
    @State private var isShown = false
    @Namespace private var zoom

    var body: some View {
        PartiesView(openProfile: {}, sample: PartySummary.samples())
            .environment(ProfileStore.sample())
            .environment(PartyFeed())
            .overlay(alignment: .bottom) {
                // Öffnet mit dem Zoom-Übergang wie eine Karte in der echten App.
                Button("Detail öffnen") { isShown = true }
                    .buttonStyle(.borderedProminent).tint(.blue)
                    .matchedTransitionSource(id: "detail", in: zoom)
                    .padding(.bottom, 100)
            }
            .sheet(isPresented: $isShown) {
                PartyDetailView(model: .sample(variant: variant)).environment(ProfileStore.sample())
                    .navigationTransition(.zoom(sourceID: "detail", in: zoom))
            }
            .task { isShown = true }
    }
}
#endif

#Preview {
    RootView()
}
