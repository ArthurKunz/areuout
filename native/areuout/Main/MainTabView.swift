import SwiftUI

/// Tab-Leiste (Native Redesign 4): Explore, Parties, Profile in einer Glas-Kapsel und rechts
/// davon abgesetzt der runde Plus-Knopf. Die System-Tab-Leiste kann den Knopf in dieser
/// iOS-Version nicht absetzen (auch nicht als Such-Tab, im Simulator geprüft), darum ist die
/// Leiste aus Apples Liquid-Glass-Bausteinen gebaut. Die Tabs selbst bleiben ein TabView.
struct MainTabView: View {
    enum TabID: CaseIterable {
        case explore, parties, profile

        var title: String {
            switch self {
            case .explore: "Explore"
            case .parties: "Parties"
            case .profile: "Profile"
            }
        }

        var icon: String {
            switch self {
            case .explore: "map"
            case .parties: "party.popper"
            case .profile: "person.crop.circle"
            }
        }
    }

    /// Ohne Konto: umschauen geht, alles andere führt zur Anmeldung.
    let isGuest: Bool
    @State private var selection: TabID
    @Environment(AuthModel.self) private var auth
    @State private var createdPartyID: UUID?
    @State private var linkedPartyID: UUID?
    @State private var linkMissing = false
    @State private var linkedUserID: UUID?
    @State private var linkedThreadID: UUID?
    @Environment(DeepLinkRouter.self) private var links
    @Environment(\.scenePhase) private var scenePhase
    @State private var leftAt: Date?
    @State private var feed = PartyFeed()
    @State private var profile = ProfileStore()
    /// Aufbau der App nach der Startanimation oder der Begrüßung: Inhalt zoomt weich auf seine
    /// Größe, die Tab-Leiste gleitet kurz danach von unten herein.
    @Environment(\.launchRevealed) private var launchRevealed
    @Environment(\.firstEntryRevealed) private var entryRevealed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentShown = false
    @State private var barShown = false
    private var bottomBar = BottomBarState.shared

    /// Neue sehen zuerst die Liste: Bild, Tag und Titel sagen auf einen Blick mehr als Pins.
    init(isGuest: Bool = false) {
        self.isGuest = isGuest
        _selection = State(initialValue: isGuest ? .parties : .explore)
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab(value: TabID.explore) {
                ExploreView().toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab(value: TabID.parties) {
                PartiesView(
                    openProfile: { switchTab(to: .profile) },
                    openExplore: { switchTab(to: .explore) },
                    onCreated: created
                )
                    .tabBarClearance()
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab(value: TabID.profile) {
                ProfileView()
                    .tabBarClearance()
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
        }
        .scaleEffect(contentShown || reduceMotion ? 1 : 1.06)
        .opacity(contentShown ? 1 : 0)
        // Die Leiste liegt über den Tabs. Der Platz darunter kommt pro Tab über
        // `tabBarClearance()`, denn ein Inset am TabView erreicht die Listen nicht.
        .overlay(alignment: .bottom) {
            BottomBar(selection: $selection, onCreated: created, askLogin: isGuest ? { auth.askLogin() } : nil)
                .offset(y: barShown && !bottomBar.hidden || reduceMotion ? 0 : 140)
                .opacity(barShown && !bottomBar.hidden ? 1 : 0)
                .allowsHitTesting(!bottomBar.hidden)
                .animation(.smooth(duration: 0.3), value: bottomBar.hidden)
        }
        .task(id: launchRevealed && entryRevealed) {
            guard launchRevealed && entryRevealed, !contentShown else { return }
            withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: reduceMotion ? 0.3 : 1.0)) { contentShown = true }
            withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.7, bounce: 0.2).delay(0.25)) { barShown = true }
        }
        .fullScreenCover(item: $createdPartyID) { id in
            // Nach dem Erstellen gleich die neue Party zeigen (Teilen-Knopf bereit).
            PartyDetailView(partyID: id) { feed.changed() }
        }
        .fullScreenCover(item: $linkedPartyID) { id in
            PartyDetailView(partyID: id) { feed.changed() }
        }
        .profileSheet(user: $linkedUserID)
        .directChat(thread: $linkedThreadID)
        .modifier(MemberNotice(isGuest: isGuest))
        // Freunde gehen hin: nach einer Antwort oder Freundschaft neu, beim Abmelden weg.
        .onChange(of: feed.version) {
            FriendsGoing.shared.refreshAll()
            PartyReminders.shared.refresh()
        }
        // Beim Öffnen neu planen, falls eine Party verschoben oder abgesagt wurde. Nach einer
        // halben Stunde auch die Listen: sonst zeigt `Heute` am nächsten Tag noch gestern.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .background { leftAt = .now }
            guard phase == .active else { return }
            if let leftAt, leftAt.timeIntervalSinceNow < -30 * 60 { feed.changed() }
            leftAt = nil
            PartyReminders.shared.refresh()
        }
        .onChange(of: profile.userID) { FriendsGoing.shared.clear() }
        .task(id: links.pending) { await openLink() }
        // „Auf Karte“ aus einer Party-Seite: alles hier Geöffnete schließen, zu Explore.
        .onChange(of: MapFocus.shared.request) { _, request in
            guard request != nil else { return }
            createdPartyID = nil
            linkedPartyID = nil
            linkedUserID = nil
            linkedThreadID = nil
            selection = .explore
        }
        .alert("Diese Party existiert nicht (mehr).", isPresented: $linkMissing) {
            Button("OK") {}
        }
        .environment(profile)
        .environment(feed)
        .task {
            guard !isGuest else { return }
            await profile.load()
            PushManager.shared.refresh()
        }
    }
}

extension MainTabView {
    /// Nach dem Erstellen gleich die neue Party zeigen (Teilen-Knopf bereit).
    /// Weicher Wechsel aus dem Inhalt heraus (`Entdecken`, Arthur 2026-12-14): ein Bild der
    /// alten Seite liegt kurz über der neuen und blendet aus. Die neue Seite ist darunter
    /// schon fertig, es gibt also nie einen schwarzen Rand oder ein leeres Bild dazwischen.
    private func switchTab(to tab: TabID) {
        guard selection != tab else { return }
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard let window, let snapshot = window.snapshotView(afterScreenUpdates: false) else {
            selection = tab
            return
        }
        snapshot.isUserInteractionEnabled = false
        window.addSubview(snapshot)
        selection = tab
        UIView.animate(withDuration: 0.4, delay: 0.05, options: [.curveEaseOut]) {
            snapshot.alpha = 0
            // Die alte Seite wächst leicht beim Ausblenden, außer bei "Bewegung reduzieren".
            if !reduceMotion { snapshot.transform = CGAffineTransform(scaleX: 1.04, y: 1.04) }
        } completion: { _ in
            snapshot.removeFromSuperview()
        }
    }

    fileprivate func created(_ id: UUID) {
        feed.changed()
        createdPartyID = id
    }

    /// Einen wartenden Link öffnen, sobald die App eingeloggt ist.
    fileprivate func openLink() async {
        guard let target = links.pending else { return }
        links.pending = nil
        // Ohne Konto gehen nur Partys und das Wochenende; ob die Party öffentlich ist, sagt ihr Detail.
        if isGuest {
            switch target {
            case .party, .weekend: break
            default: return auth.askLogin(for: target)
            }
        }
        switch target {
        case .party(let id):
            // Ist genau diese Party schon offen, lädt sie über scenePhase neu.
            if linkedPartyID != id { linkedPartyID = id }
        case .chat(let id):
            // Das Detail öffnet den Chat selbst, auch wenn es schon offen ist.
            links.chatToOpen = id
            if linkedPartyID != id { linkedPartyID = id }
        case .profile(let id):
            linkedUserID = id
        case .admin:
            selection = .profile
            profile.showAdmin = true
        case .news:
            selection = .profile
            profile.showNews = true
        case .dm(let id):
            linkedThreadID = id
        case .weekend:
            createdPartyID = nil
            linkedPartyID = nil
            selection = .parties
            feed.showsWeekend = true
        case .invite(let code):
            if let id = await DeepLinkRouter.resolveInvite(code) {
                feed.changed()
                linkedPartyID = id
            } else {
                linkMissing = true
            }
        }
    }
}

private struct MemberNotice: ViewModifier {
    let isGuest: Bool

    func body(content: Content) -> some View {
        if isGuest { content } else { content.profileNotice() }
    }
}

/// Seiten, die in einen Tab geschoben werden (Friends, Attended, Hosted, Profile), blenden die
/// Tab-Leiste aus (Arthur 2026-12-13).
@MainActor
@Observable
final class BottomBarState {
    static let shared = BottomBarState()
    var hidden = false
}

extension View {
    /// Platz unter dem letzten Inhalt, damit die Tab-Leiste nichts verdeckt und darüber
    /// noch etwas Luft bleibt (Arthur, 2026-11-23).
    func tabBarClearance() -> some View {
        contentMargins(.bottom, BottomBar.clearance, for: .scrollContent)
    }

    /// Für Sheets, die ein Tab öffnet: `tabBarClearance()` wird sonst bis ins Sheet vererbt,
    /// und unter dem letzten Inhalt stünden 72 pt Leere, obwohl dort keine Tab-Leiste ist
    /// (Arthur 2026-12-05, Lücke über `Teilnehmen` im Party-Detail).
    func withoutTabBarClearance() -> some View {
        contentMargins(.bottom, 0, for: .scrollContent)
    }
}

/// Die Glas-Kapsel mit den drei Tabs und der runde Plus-Knopf daneben.
struct BottomBar: View {
    /// Leistenhöhe (62) minus Absenkung (10) plus 20 Luft.
    static let clearance: CGFloat = 72

    @Binding var selection: MainTabView.TabID
    let onCreated: (UUID) -> Void
    /// Ohne Konto: Profil und Plus führen zur Anmeldung.
    var askLogin: (() -> Void)?
    @State private var showCreate = false
    @Namespace private var zoom
    /// Die helle Kapsel unter dem gewählten Tab gleitet zum neuen Tab, statt zu springen.
    @Namespace private var selectionPill

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                HStack(spacing: 0) {
                    ForEach(MainTabView.TabID.allCases, id: \.self) { tab in
                        tabButton(tab)
                    }
                }
                .padding(4)
                .glassEffect(.regular.interactive(), in: Capsule())
                .motion(.spring(duration: 0.35, bounce: 0.15), value: selection)
                .sensoryFeedback(.selection, trigger: selection)

                Button { if let askLogin { askLogin() } else { showCreate = true } } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 62, height: 62)
                        .contentShape(Circle())
                        // Quelle am Inhalt, nicht am Glas: das Glas zeichnet der Container.
                        .zoomSource(ZoomSource(row: "create-bar"), in: zoom, cornerRadius: 31)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Party erstellen")
            }
        }
        .padding(.horizontal, 20)
        // 10 Punkte tiefer in den unteren Rand, näher an Apples eigene Tab-Leiste.
        .padding(.bottom, -10)
        // Wie Apples Tab-Leiste: wächst nur bis zu einer Grenze, bei großer Schrift zeigt
        // langes Drücken das Symbol groß (Large Content Viewer).
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        // Erstellen wächst aus dem Plus; die Leiste öffnet das Sheet selbst, damit Quelle und
        // Sheet im selben Namespace liegen.
        .createPartySheet(isPresented: $showCreate, from: ZoomSource(row: "create-bar"), in: zoom, onCreated: onCreated)
    }

    private func tabButton(_ tab: MainTabView.TabID) -> some View {
        let isSelected = selection == tab
        return Button {
            if let askLogin, tab == .profile { askLogin() } else { selection = tab }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.icon)
                    .symbolVariant(isSelected ? .fill : .none)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 26)
                Text(tab.title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(isSelected ? Color.appTabSelected : Color.appTabInactive)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background {
                if isSelected {
                    Capsule().fill(Color.appSelectedFill)
                        .matchedGeometryEffect(id: "pill", in: selectionPill)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.icon)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: Platzhalter bis zu ihren Schritten

