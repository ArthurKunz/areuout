import Supabase
import SwiftUI

/// Parties-Tab (Figma, Arthur 2026-11-28): Titel, Filter und Profilbild oben, darunter
/// `Deine nächste Party`, `Upcoming`, `Highlights im <Monat>`, `Clubs`, `Private Parties`,
/// `Going` und `Meine Parties`. Leere Reihen fallen weg, außer Going (`Entdecken ›`) und
/// Meine Parties (Plus).
struct PartiesView: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(PartyFeed.self) private var feed
    /// Fehlt in den Simulator-Vorschauen.
    @Environment(AuthModel.self) private var auth: AuthModel?
    @AppStorage(PartyAge.key) private var under18 = false
    private var isGuest: Bool { auth?.isGuest == true }
    let openProfile: () -> Void
    var openExplore: () -> Void = {}
    /// Nach dem Erstellen: die neue Party zeigt die Tab-Leiste.
    var onCreated: (UUID) -> Void = { _ in }
    @State private var showCreate = false
    /// Nur im Simulator ohne Login (-uiPreviewParties): Beispieldaten statt Server.
    var sample: [PartySummary]?

    // Startet mit dem letzten Stand (FeedCache), dann lädt die Seite dahinter neu.
    @State private var upcoming: [PartySummary] = FeedCache.shared.snapshot.explore ?? []
    @State private var going: [PartySummary] = FeedCache.shared.snapshot.mine ?? []
    @State private var hosting: [PartySummary] = FeedCache.shared.snapshot.hosted ?? []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var selected: OpenedParty?
    @Namespace private var zoom
    @State private var filter = PartyFilter()
    @State private var when: PartyWhen?
    @State private var saved: Set<UUID> = Set((FeedCache.shared.snapshot.saved ?? []).map(\.id))
    @State private var nextChat: ChatSummary?
    @State private var showSearch = false
    /// Aus der Suche gewählt: öffnet, sobald die Suche zu ist.
    @State private var searchPick: PartySummary?
    @State private var openCategory: PartyCategory?
    @State private var hostStats: [UUID: HostStats] = [:]
    /// Bild und Farbe der nächsten Party: die Seite trägt oben ihre Farbe (wie das Detail).
    @State private var pageHero = PartyHero()
    @Environment(\.colorScheme) private var colorScheme

    private var isFirstLoad: Bool {
        isLoading && upcoming.isEmpty && going.isEmpty && hosting.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    PartyFilterBar(filter: $filter, when: $when)
                }
                if isFirstLoad {
                    EmptyView()
                } else if loadFailed && allParties.isEmpty {
                    LoadFailedView(message: "Die Partys konnten nicht geladen werden.") { await load() }
                } else if (isFiltering || under18 || isGuest) && openUpcoming.isEmpty && shownGoing.isEmpty && shownHosting.isEmpty {
                    ContentUnavailableView {
                        Label("Nichts gefunden", systemImage: "party.popper")
                    } description: {
                        Text(emptyText)
                    } actions: {
                        // Keine Sackgasse: unter der Woche ist `Heute` oft leer.
                        Button("Alle Partys zeigen") {
                            filter = PartyFilter()
                            when = nil
                            under18 = false
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Color.appPrimaryButton)
                        .foregroundStyle(Color.appOnPrimaryButton)
                        .controlSize(.large)
                    }
                    .padding(.top, 40)
                } else {
                    VStack(alignment: .leading, spacing: 36) { sections }
                        .transition(.reveal)
                }
            }
            .padding(.bottom, 24)
            // Laden → Inhalt blendet über, Filter und Tag ordnen die Reihen gleitend neu.
            .motion(value: isLoading)
            .motion(.snappy, value: when)
            .motion(.snappy, value: filter)
            // Scrollt mit dem Inhalt, wie die Farbe im Detail.
            .background(alignment: .top) { pageTint }
        }
        .overlay { if isFirstLoad { PageLoader() } }
        .background(Color.appBackground)
        .refreshable { await load() }
        .task(id: feed.version) { await load() }
        .onChange(of: feed.showsWeekend, initial: true) { _, shows in
            guard shows else { return }
            feed.showsWeekend = false
            selected = nil
            filter = PartyFilter()
            when = .weekend
        }
        .onChange(of: MapFocus.shared.request) { _, request in
            guard request != nil else { return }
            selected = nil
            openCategory = nil
            searchPick = nil
            showSearch = false
        }
        .task(id: nextParty?.id) {
            await pageHero.load(nextParty?.imageURL)
            await loadNextChat()
        }
        .task(id: [feed.version.hashValue] + hosting.map(\.id.hashValue)) { await loadHostStats() }
        .task(id: friendCandidates.map(\.id)) {
            for party in friendCandidates { FriendsGoing.shared.want(party.id) }
        }
        .sheet(isPresented: $showSearch, onDismiss: {
            if let searchPick { selected = OpenedParty(party: searchPick, row: "Search") }
            searchPick = nil
        }) {
            PartySearchSheet(parties: allParties) { searchPick = $0 }
        }
        .sheet(item: $openCategory, onDismiss: {
            if let searchPick { selected = OpenedParty(party: searchPick, row: "Category") }
            searchPick = nil
        }) { category in
            CategoryPartiesSheet(
                category: category,
                saved: saved,
                toggleSave: { party in Task { await toggleSave(party) } },
                open: { searchPick = $0 }
            )
        }
        .environment(\.zoomNamespace, zoom)
        .createPartySheet(isPresented: $showCreate, from: ZoomSource.createCard, in: zoom, onCreated: onCreated)
        .fullScreenCover(item: $selected) { opened in
            PartyDetailView(partyID: opened.party.id) { feed.changed() }
                .zoomDestination(opened.id, in: zoom)
        }
    }

    // MARK: Kopf

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            // Der Schriftzug statt des Titels, wie bei Instagram (Logo-Mockup, Arthur 2026-12-11).
            Image("LogoWordmark")
                .resizable()
                .scaledToFit()
                .frame(height: 30)
                .foregroundStyle(Color(.label))
                .accessibilityLabel("areuout")
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { showSearch = true } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(.label))
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Suchen")
            if isGuest {
                Button("Anmelden") { auth?.askLogin() }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.glass)
                    .controlSize(.large)
            } else {
                Button(action: openProfile) {
                    AvatarView(
                        url: profile.profile?.avatarURL,
                        color: profile.profile?.avatarColor ?? "#C4C4C6",
                        initials: profile.initials,
                        size: 40
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Profil")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    // MARK: Abschnitte

    @ViewBuilder
    private var sections: some View {
        // Jede Reihe öffnet unter ihrem Namen, damit die Party aus genau dieser Karte zoomt.
        let open: (String) -> (PartySummary) -> Void = { row in { selected = OpenedParty(party: $0, row: row) } }

        if let next = nextParty {
            NextPartyCard(
                party: next,
                unread: nextChat?.unreadCount ?? 0,
                canChat: nextChat?.canChat ?? false,
                open: { open("Next")(next) },
                openChat: {
                    DeepLinkRouter.shared.chatToOpen = next.id
                    open("Next")(next)
                }
            )
        }

        if !friendParties.isEmpty {
            FriendsGoingSection(parties: friendParties, open: open("Friends"))
        }

        let upcomingList = openUpcoming.filter { $0.id != nextParty?.id }
        if !upcomingList.isEmpty {
            UpcomingSection(
                // Mit Filter alle Treffer, sonst fehlen an vollen Abenden welche.
                parties: isFiltering ? upcomingList.sorted { $0.eventDate < $1.eventDate } : Array(upcomingList.prefix(5)),
                saved: saved,
                toggleSave: { party in Task { await toggleSave(party) } },
                open: open("Upcoming"),
                showAll: {
                    openCategory = PartyCategory(id: "upcoming", name: "Upcoming", icon: "calendar", color: .accentColor,
                                                 parties: upcomingList.sorted { $0.eventDate < $1.eventDate })
                }
            )
        }

        if !isFiltering, WeekendNotice.shared.showsCard { WeekendNoticeCard() }

        // Mit Filter stehen alle Treffer schon oben, die Highlights wären doppelt.
        if !isFiltering, let highlights {
            HighlightsSection(month: highlights.month, parties: highlights.parties, open: open("Highlights"))
        }

        let categories = PartyCategory.all(from: openUpcoming)
        CategoriesSection(categories: categories) { openCategory = $0 }

        // Ohne Konto gibt es weder Zusagen noch eigene Partys.
        if !isGuest { mySections(open) }
    }

    @ViewBuilder
    private func mySections(_ open: (String) -> (PartySummary) -> Void) -> some View {
        ZugesagtSection(
            parties: shownGoing.sorted { $0.eventDate < $1.eventDate },
            filtering: isFiltering,
            open: open("Going"),
            explore: openExplore
        )
        HostingSection(
            parties: shownHosting.sorted { $0.eventDate < $1.eventDate },
            stats: hostStats,
            filtering: isFiltering,
            open: open("Meine Parties"),
            create: { showCreate = true }
        )
    }

    // MARK: Daten

    private var shownUpcoming: [PartySummary] {
        filter.apply(upcoming).on(when).filter { PartyAge.fits($0.minAge, under18: under18) }
    }

    private var emptyText: String {
        if filter.isActive { return "Keine Party passt zu deinem Filter." }
        return "\(when?.emptyText ?? "Gerade gibt es keine Party")\(under18 ? " für unter 18" : "")."
    }

    /// Ohne vorbeie Partys. Ganztägige und mehrtägige bleiben bis zu ihrem Ende, wie auf der Karte.
    private var openUpcoming: [PartySummary] { shownUpcoming.filter { !$0.isOver } }
    /// Abgesagte Partys gehören nicht unter Going.
    private var shownGoing: [PartySummary] { filter.apply(going).on(when).filter { $0.myStatus != "not_going" } }
    private var shownHosting: [PartySummary] { filter.apply(hosting).on(when) }

    /// Die früheste zugesagte Party, die noch nicht vorbei ist (ohne Ende: 6 Stunden nach Beginn).
    private var nextParty: PartySummary? {
        shownGoing
            .filter { $0.myStatus == "going" && ($0.endsAt ?? $0.eventDate.addingTimeInterval(6 * 3600)) > .now }
            .min { $0.eventDate < $1.eventDate }
    }

    /// Bis die KI auswählt: die ersten fünf öffentlichen Partys im Monat der nächsten
    /// öffentlichen Party (so ist die Reihe am Monatsende nicht leer).
    private var highlights: (month: String, parties: [PartySummary])? {
        let candidates = shownUpcoming.filter { $0.isPublic && $0.eventDate > .now }.sorted { $0.eventDate < $1.eventDate }
        guard let first = candidates.first else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let inMonth = candidates.filter { calendar.isDate($0.eventDate, equalTo: first.eventDate, toGranularity: .month) }
        return (PartyFormat.month(first.eventDate), Array(inMonth.prefix(5)))
    }

    private var isFiltering: Bool { filter.isActive || when != nil }

    /// Alles, was die Seite kennt, ohne Doppelte (für die Suche).
    private var allParties: [PartySummary] {
        var seen = Set<UUID>()
        return (upcoming + going + hosting).filter { seen.insert($0.id).inserted }
    }

    /// Kommende Partys außer der nächsten, bei denen Freunde zugesagt haben könnten.
    private var friendCandidates: [PartySummary] {
        var seen: Set<UUID> = [nextParty?.id].compactMap { $0 }.reduce(into: []) { $0.insert($1) }
        return (shownUpcoming + shownGoing)
            .filter { $0.eventDate > .now.addingTimeInterval(-6 * 3600) && $0.hostID != profile.userID }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.eventDate < $1.eventDate }
    }

    /// `Deine Freunde gehen hin`: nur Partys, bei denen der Server Freunde gemeldet hat.
    private var friendParties: [PartySummary] {
        Array(friendCandidates.filter { !FriendsGoing.shared.friends(at: $0.id).isEmpty }.prefix(10))
    }

    /// Oben die Farbe der nächsten Party, die nach unten in die Seite ausläuft (nur dunkel,
    /// hell bleibt die Seite ruhig grau).
    @ViewBuilder
    private var pageTint: some View {
        if colorScheme == .dark, nextParty != nil, let color = pageHero.color {
            LinearGradient(stops: [
                .init(color: color, location: 0),
                .init(color: color, location: 0.2),
                .init(color: Color.appBackground, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: 760)
            .padding(.top, -200)
            .transition(.opacity)
        }
    }

    /// Zahlen für die Ring-Karten unter `Meine Parties`, alle eigenen Partys parallel.
    private func loadHostStats() async {
        #if DEBUG
        if sample != nil {
            hostStats = Dictionary(uniqueKeysWithValues: hosting.map { ($0.id, HostStats(going: 12, maxGuests: 20, requests: 3)) })
            return
        }
        #endif
        let ids = hosting.map(\.id)
        let loaded = await withTaskGroup(of: (UUID, HostStats).self) { group in
            for id in ids { group.addTask { (id, await HostStats.load(id)) } }
            var result: [UUID: HostStats] = [:]
            for await (id, stats) in group { result[id] = stats }
            return result
        }
        hostStats = loaded
    }

    private func loadNextChat() async {
        guard let next = nextParty else { nextChat = nil; return }
        #if DEBUG
        if sample != nil {
            nextChat = ChatSummary(canChat: true, lastFirstname: nil, lastBody: nil, lastAt: nil, unreadCount: 3, muted: false)
            return
        }
        #endif
        nextChat = try? await supabase.rpc("get_chat_summary", params: ["p_event_id": next.id]).single().execute().value
    }

    /// Stern unter Upcoming: sofort umschalten, dann speichern; bei Fehler zurück.
    private func toggleSave(_ party: PartySummary) async {
        if isGuest {
            auth?.openedAsGuest.insert(party.id)
            auth?.askLogin(for: .party(party.id), wish: .save(party.id))
            return
        }
        let wasSaved = saved.contains(party.id)
        withAnimation(.snappy) {
            if wasSaved { saved.remove(party.id) } else { saved.insert(party.id) }
        }
        if sample != nil { return }
        do {
            if wasSaved {
                try await SavedParties.remove(party.id)
            } else {
                try await SavedParties.save(party.id)
            }
        } catch {
            withAnimation(.snappy) {
                if wasSaved { saved.insert(party.id) } else { saved.remove(party.id) }
            }
        }
    }

    private func load() async {
        if let sample {
            upcoming = sample
            going = sample.filter { $0.myStatus != nil }
            hosting = sample.filter { $0.hostFirstname == "Arthur" }
            isLoading = false
            return
        }
        isLoading = true
        defer { isLoading = false }
        if isGuest {
            do {
                let list = try await PublicParties.explore()
                upcoming = list
                loadFailed = false
                FeedCache.shared.update { $0.explore = list }
                ImagePipeline.shared.prefetch(list.map(\.imageURL))
            } catch {
                loadFailed = true
            }
            return
        }
        do {
            async let explore = PublicParties.explore()
            async let mine: [PartySummary] = supabase.rpc("get_my_parties").execute().value
            async let hosted: [PartySummary] = supabase.rpc("get_hosting_parties").execute().value
            async let savedList = try? SavedParties.list()
            (upcoming, going, hosting) = try await (explore, mine, hosted)
            let savedLoaded = await savedList
            if let savedLoaded { saved = Set(savedLoaded.map(\.id)) }
            loadFailed = false
            let (upcoming, going, hosting) = (upcoming, going, hosting)
            FeedCache.shared.update {
                $0.explore = upcoming
                $0.mine = going
                $0.hosted = hosting
                if let savedLoaded { $0.saved = savedLoaded }
            }
            // Die Bilder schon auf die Platte holen, bevor jemand scrollt.
            ImagePipeline.shared.prefetch((going + hosting + upcoming).map(\.imageURL))
        } catch {
            loadFailed = true
        }
    }
}

#if DEBUG
extension PartySummary {
    /// Beispieldaten relativ zu jetzt, damit `in 5h`, `Morgen` und die Highlights stimmen.
    static func samples() -> [PartySummary] {
        func party(_ n: Int, _ title: String, image: Int, hours: Double, isPublic: Bool, host: (String, String), status: String?, category: String, organizer: String? = nil, price: Double? = nil, minAge: Int? = nil) -> String {
            let date = ISO8601DateFormatter().string(from: Date().addingTimeInterval(hours * 3600))
            let organizerJSON = organizer.map { "\"\($0)\"" } ?? "null"
            let statusJSON = status.map { "\"\($0)\"" } ?? "null"
            let priceJSON = price.map { "\($0)" } ?? "null"
            let ageJSON = minAge.map { "\($0)" } ?? "null"
            return """
            {"id":"00000000-0000-4000-8000-0000000000\(10 + n)","title":"\(title)","background_url":"/backgrounds/bg-\(image).jpg","event_date":"\(date)","ends_at":null,"is_public":\(isPublic),"host_id":"00000000-0000-4000-8000-00000000000\(n)","host_firstname":"\(host.0)","host_lastname":"\(host.1)","host_avatar_url":null,"host_avatar_color":"#1E5CFF","lat":51.3,"lng":12.3,"is_exact":true,"my_status":\(statusJSON),"category":"\(category)","category_other":null,"is_all_day":false,"organizer_name":\(organizerJSON),"price":\(priceJSON),"min_age":\(ageJSON)}
            """
        }
        let json = "[" + [
            party(1, "Alfreds Hausparty", image: 2, hours: 5, isPublic: false, host: ("Alfred", "Klemm"), status: "waitlisted", category: "house"),
            party(2, "Open-air Velvet", image: 3, hours: 50, isPublic: true, host: ("areuout", ""), status: "going", category: "open_air", organizer: "Velvet", price: 0),
            party(3, "Halloweenparty", image: 4, hours: 80, isPublic: true, host: ("areuout", ""), status: nil, category: "club", organizer: "Velvet", price: 12, minAge: 18),
            party(4, "Techno Night", image: 5, hours: 120, isPublic: true, host: ("areuout", ""), status: nil, category: "club", organizer: "Twenty-One", price: 8, minAge: 16),
            party(5, "Davids Hausparty", image: 6, hours: 150, isPublic: false, host: ("David", "Meier"), status: "requested", category: "house"),
            party(6, "Arthurs Geburtstag", image: 2, hours: 200, isPublic: false, host: ("Arthur", "Kunz"), status: nil, category: "other"),
        ].joined(separator: ",") + "]"
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PartySummary].self, from: Data(json.utf8))) ?? []
    }
}
#endif
