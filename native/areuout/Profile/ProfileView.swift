import Supabase
import SwiftUI

/// Profil-Tab, Variante C1 (Mockup Arthur 2026-12-09): oben News und Einstellungen; darunter
/// Profilbild, Name, die Zähler Friends, Attended, Hosted, `Bearbeiten` und Teilen;
/// dann vier Kacheln (Dabei, Meine, Gemerkt, Chats), die je ein Sheet öffnen, und die
/// Erinnerungen an vergangene Partys.
struct ProfileView: View {
    enum Sheet: String, Identifiable {
        case news, settings, edit, admin, going, hosting, saved, chats, memories
        var id: String { rawValue }
    }

    @Environment(ProfileStore.self) private var profile
    @Environment(PartyFeed.self) private var feed
    @Environment(\.colorScheme) private var colorScheme
    /// Nur im Simulator ohne Login (-uiPreviewProfile): Beispieldaten statt Server.
    var sample: [PartySummary]?

    private var sampleInbox: [InboxItem]? {
        #if DEBUG
        sample == nil ? nil : InboxItem.samples()
        #else
        nil
        #endif
    }

    @State private var stats: PublicProfile?
    // Startet mit dem letzten Stand (FeedCache), dann lädt das Profil dahinter neu.
    @State private var going: [PartySummary] = (FeedCache.shared.snapshot.mine ?? []).filter { $0.myStatus != "not_going" }
    @State private var hosting: [PartySummary] = FeedCache.shared.snapshot.hosted ?? []
    @State private var saved: [PartySummary] = FeedCache.shared.snapshot.saved ?? []
    @State private var memories: [PartySummary] = []
    @State private var hostedIDs: Set<UUID> = []
    @State private var unread = 0
    @State private var chatCount = 0
    /// Party, die ein Listen-Sheet beim Schließen öffnen soll.
    @State private var pendingOpen: PartySummary?
    @State private var opened: OpenedParty?
    @State private var newsCount = 0
    @State private var hasLoaded = false
    @State private var sheet: Sheet?
    /// Friends, Attended, Hosted und Profile darin: normale Seiten im Stapel des Tabs.
    @State private var path: [ProfileRoute] = []
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 0) {
                    header
                    ProfileHead(
                        avatarURL: profile.profile?.avatarURL,
                        avatarColor: avatarColor,
                        initials: profile.initials,
                        name: profile.fullName,
                        friends: stats?.friendsCount,
                        attended: stats?.attendedCount,
                        hosted: stats?.hostedCount,
                        openFriends: route { .friends($0) },
                        openAttended: route { .parties($0, .attended) },
                        openHosted: route { .parties($0, .hosted) },
                        edit: { sheet = .edit },
                        user: profile.userID
                    )
                    tiles.padding(.top, 22)
                    if !memories.isEmpty {
                        MemoriesSection(parties: memories, hostedIDs: hostedIDs, open: { openDirect($0, row: "profile-memories") },
                                        showAll: { sheet = .memories })
                            .padding(.top, 28)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
                .background(alignment: .top) { glow }
                .motion(value: memories.map(\.id))
            }
            .background(Color.appBackground)
            .refreshable { await load() }
            // Keine feste Leiste (Arthur 2026-12-08, nochmal 2026-12-13): Glocke, Name und Zahnrad
            // scrollen mit weg. Kein Titel, damit beim Zurückgehen oben nichts stehen bleibt.
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: ProfileRoute.self) { ProfileRouteDestination(route: $0) }
        }
        .environment(\.pushProfile, ProfilePush { path.append($0) })
        // Auf den Seiten darunter keine Tab-Leiste (Arthur 2026-12-13).
        .onChange(of: path.isEmpty, initial: true) { _, isEmpty in BottomBarState.shared.hidden = !isEmpty }
        .environment(\.zoomNamespace, zoom)
        .task(id: feed.version) { await load() }
        .onChange(of: MapFocus.shared.request) { _, request in
            guard request != nil else { return }
            path = []
            pendingOpen = nil
            opened = nil
            sheet = nil
        }
        .sheet(item: $sheet, onDismiss: sheetDismissed) { sheet in
            Group {
                switch sheet {
                case .news: NewsView()
                case .settings: SettingsSheet(openAdmin: { openAdmin() })
                case .edit: EditProfileSheet()
                case .admin: AdminView()
                case .going: list("Dabei", going)
                case .hosting: list("Meine Parties", hosting)
                case .saved: list("Gemerkt", saved)
                case .memories: list("Erinnerungen", memories)
                case .chats: ChatsSheet(sample: sampleInbox)
                }
            }
            .withoutTabBarClearance()
        }
        .fullScreenCover(item: $opened) { opened in
            PartyDetailView(partyID: opened.party.id) { feed.changed() }
                .zoomDestination(opened.id, in: zoom)
        }
        // Über die Mitteilung des Agents kann das vor dem Profil ankommen, darum auch isAdmin beobachten.
        .onChange(of: profile.showAdmin, initial: true) { openAdminIfAsked() }
        .onChange(of: profile.isAdmin) { openAdminIfAsked() }
        .onChange(of: profile.showNews, initial: true) {
            if profile.showNews {
                sheet = .news
                profile.showNews = false
            }
        }
    }

    // MARK: Kacheln

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ProfileTile(title: "Dabei", subtitle: ProfileTile.count(going.count), icon: "ticket.fill",
                        color: .appTileIcon) { sheet = .going }
            ProfileTile(title: "Meine", subtitle: ProfileTile.count(hosting.count), icon: "crown.fill",
                        color: .appTileIcon) { sheet = .hosting }
            ProfileTile(title: "Gemerkt", subtitle: ProfileTile.count(saved.count), icon: "star.fill",
                        color: .appTileIcon) { sheet = .saved }
            ProfileTile(title: "Chats", subtitle: chatCount == 1 ? "1 Chat" : "\(chatCount) Chats",
                        icon: "bubble.left.and.bubble.right.fill", color: .appTileIcon, badge: unread) { sheet = .chats }
        }
        .padding(.horizontal, 16)
    }

    /// Eine Liste als Kalenderblätter, wie die Kategorien auf der Partys-Seite.
    private func list(_ title: String, _ parties: [PartySummary]) -> some View {
        Group {
            if parties.isEmpty {
                NavigationStack {
                    ContentUnavailableView { LogoEmptyLabel(emptyTitle(title)) } description: { Text(emptyText(title)) }
                        .navigationTitle(title)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button { sheet = nil } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel("Schließen")
                            }
                        }
                }
            } else {
                CategoryPartiesSheet(
                    category: PartyCategory(id: title, name: title, icon: "calendar", color: .accentColor, parties: parties),
                    saved: Set(saved.map(\.id)),
                    toggleSave: { party in Task { await toggleSave(party) } },
                    open: { pendingOpen = $0 }
                )
            }
        }
    }

    private func emptyTitle(_ list: String) -> String {
        switch list {
        case "Dabei": "Noch keine Partys"
        case "Meine Parties": "Keine eigene Party"
        case "Gemerkt": "Nichts gemerkt"
        default: "Noch keine Erinnerungen"
        }
    }

    private func emptyText(_ list: String) -> String {
        switch list {
        case "Dabei": "Partys, bei denen du dabei bist, stehen hier."
        case "Meine Parties": "Partys, die du hostest, stehen hier."
        case "Gemerkt": "Tippe in einer Party auf den Stern, um sie dir zu merken."
        default: "Partys, bei denen du warst, stehen hier."
        }
    }

    /// Nach einem Listen-Sheet: die gewählte Party öffnen; nach dem Chat-Sheet Ungelesene neu zählen.
    private func sheetDismissed() {
        if let party = pendingOpen {
            pendingOpen = nil
            opened = OpenedParty(party: party, row: "profile-list")
        }
        Task { await loadUnread() }
    }

    private func openDirect(_ party: PartySummary, row: String) {
        opened = OpenedParty(party: party, row: row)
    }

    private var avatarColor: String { profile.profile?.avatarColor ?? "#C4C4C6" }

    /// Leichter Schein in der Farbe des Profilbilds hinter dem Kopf, nur im Dunkeln.
    @ViewBuilder
    private var glow: some View {
        if colorScheme == .dark {
            RadialGradient(colors: [Color(hexString: avatarColor).opacity(0.35), .clear],
                           center: .init(x: 0.5, y: 0.18), startRadius: 0, endRadius: 280)
                .frame(height: 520)
                .padding(.top, -120)
                .allowsHitTesting(false)
        }
    }

    // MARK: Daten

    private func route(_ make: @escaping (UUID) -> ProfileRoute) -> (() -> Void)? {
        guard let id = profile.userID else { return nil }
        return { path.append(make(id)) }
    }

    /// Oberste Zeile im Scrollbereich: News links, Einstellungen rechts; der Name steht groß darunter.
    private var header: some View {
        HStack {
            Button { sheet = .news } label: {
                headerIcon("bell")
                    // Pinker Kreis mit der Zahl offener Anfragen (Arthur 2026-12-08); bei 0 unsichtbar.
                    .overlay(alignment: .topTrailing) {
                        if newsCount > 0 {
                            Text(newsCount > 99 ? "99+" : "\(newsCount)")
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 20, minHeight: 20)
                                .background(Capsule().fill(Color.appPink))
                                .offset(x: 6, y: -4)
                        }
                    }
            }
            .accessibilityLabel(newsCount > 0 ? "News, \(newsCount) neu" : "News")
            Spacer(minLength: 8)
            Button { sheet = .settings } label: { headerIcon("gearshape") }
                .accessibilityLabel("Einstellungen")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private func headerIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(Color(.label))
            .frame(width: 44, height: 44)
            .glassEffect(.regular.interactive(), in: .circle)
    }

    /// Lädt alles parallel. Was fehlschlägt, behält seinen alten Stand.
    private func load() async {
        #if DEBUG
        if let sample {
            stats = PublicProfile.sample
            going = sample.filter { $0.myStatus != nil }
            hosting = sample.filter { $0.hostFirstname == "Arthur" }
            saved = Array(sample.prefix(2))
            memories = PartySummary.pastSamples()
            hostedIDs = Set(memories.suffix(1).map(\.id))
            unread = sampleInbox?.reduce(0) { $0 + $1.unreadCount } ?? 0
            chatCount = sampleInbox?.count ?? 0
            newsCount = 2
            hasLoaded = true
            return
        }
        #endif
        guard let id = profile.userID else { return }
        async let head = try? Friends.profile(id)
        async let mine: [PartySummary]? = try? supabase.rpc("get_my_parties").execute().value
        async let hosted: [PartySummary]? = try? supabase.rpc("get_hosting_parties").execute().value
        async let savedList = try? SavedParties.list()
        async let friendRequests = try? Friends.requests()
        async let joinRequests = try? Friends.joinRequests()
        async let attendedList = try? Friends.parties(of: id, list: .attended)
        async let hostedList = try? Friends.parties(of: id, list: .hosted)
        async let inbox = try? DirectMessages.inbox()

        if let loaded = await head { stats = loaded }
        let (mineLoaded, hostedLoaded, savedLoaded) = await (mine, hosted, savedList)
        if let mineLoaded { going = mineLoaded.filter { $0.myStatus != "not_going" } }
        if let hostedLoaded { hosting = hostedLoaded }
        if let savedLoaded { saved = savedLoaded }
        FeedCache.shared.update {
            if let mineLoaded { $0.mine = mineLoaded }
            if let hostedLoaded { $0.hosted = hostedLoaded }
            if let savedLoaded { $0.saved = savedLoaded }
        }
        let attendedPast = await attendedList
        let hostedPast = await hostedList
        if attendedPast != nil || hostedPast != nil {
            let now = Date()
            let all = (attendedPast ?? []) + (hostedPast ?? [])
            var seen = Set<UUID>()
            memories = all
                .filter { ($0.endsAt ?? $0.eventDate.addingTimeInterval(6 * 3600)) < now }
                .filter { seen.insert($0.id).inserted }
                .sorted { $0.eventDate > $1.eventDate }
            hostedIDs = Set((hostedPast ?? []).map(\.id))
        }
        if let inbox = await inbox {
            unread = inbox.reduce(0) { $0 + $1.unreadCount }
            chatCount = inbox.count
        }
        let friendCount = await friendRequests?.count
        let joinCount = await joinRequests?.count
        if friendCount != nil || joinCount != nil {
            newsCount = (friendCount ?? 0) + (joinCount ?? 0)
        }
        hasLoaded = true
    }

    private func loadUnread() async {
        guard sample == nil, let inbox = try? await DirectMessages.inbox() else { return }
        unread = inbox.reduce(0) { $0 + $1.unreadCount }
        chatCount = inbox.count
    }

    /// Stern in einer Liste: sofort umschalten, bei Fehler neu laden.
    private func toggleSave(_ party: PartySummary) async {
        let wasSaved = saved.contains { $0.id == party.id }
        withAnimation(.snappy) {
            if wasSaved { saved.removeAll { $0.id == party.id } } else { saved.append(party) }
        }
        if sample != nil { return }
        do {
            if wasSaved { try await SavedParties.remove(party.id) } else { try await SavedParties.save(party.id) }
            feed.changed()
        } catch {
            await load()
        }
    }

    /// Aus den Einstellungen: erst das Sheet schließen, dann den Admin-Bereich öffnen.
    private func openAdmin() {
        sheet = nil
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            sheet = .admin
        }
    }

    private func openAdminIfAsked() {
        if profile.showAdmin, profile.isAdmin {
            sheet = .admin
            profile.showAdmin = false
        }
    }
}
