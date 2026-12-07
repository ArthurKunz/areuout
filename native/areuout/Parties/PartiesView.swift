import Supabase
import SwiftUI

/// Parties-Tab (Figma, Arthur 2026-11-28): Titel, Filter und Profilbild oben, darunter
/// `Deine nächste Party`, `Upcoming`, `Highlights im <Monat>`, `Clubs`, `Private Parties`,
/// `Going` und `Meine Parties`. Leere Reihen fallen weg, außer Going (`Entdecken ›`) und
/// Meine Parties (Plus).
struct PartiesView: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(PartyFeed.self) private var feed
    let openProfile: () -> Void
    var openExplore: () -> Void = {}
    /// Nach dem Erstellen: die neue Party zeigt die Tab-Leiste.
    var onCreated: (UUID) -> Void = { _ in }
    @State private var showCreate = false
    /// Nur im Simulator ohne Login (-uiPreviewParties): Beispieldaten statt Server.
    var sample: [PartySummary]?

    @State private var upcoming: [PartySummary] = []
    @State private var going: [PartySummary] = []
    @State private var hosting: [PartySummary] = []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var selected: OpenedParty?
    @Namespace private var zoom
    @State private var filter = PartyFilter()
    @State private var day: Date?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    DateFilterBar(day: $day)
                }
                if isLoading && upcoming.isEmpty && going.isEmpty && hosting.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                } else if loadFailed {
                    ContentUnavailableView {
                        Label("Nicht geladen", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text("Die Partys konnten nicht geladen werden.")
                    } actions: {
                        Button("Nochmal versuchen") { Task { await load() } }
                    }
                } else if isFiltering && shownUpcoming.isEmpty && shownGoing.isEmpty && shownHosting.isEmpty {
                    ContentUnavailableView(
                        "Nichts gefunden",
                        systemImage: "party.popper",
                        description: Text(day != nil && !filter.isActive ? "An diesem Tag gibt es keine Party." : "Keine Party passt zu deinem Filter.")
                    )
                    .padding(.top, 40)
                } else {
                    VStack(alignment: .leading, spacing: 36) { sections }
                }
            }
            .padding(.bottom, 24)
            // Laden → Inhalt blendet über, Filter und Tag ordnen die Reihen gleitend neu.
            .motion(value: isLoading)
            .motion(.snappy, value: day)
            .motion(.snappy, value: filter)
        }
        .background(Color.appBackground)
        .refreshable { await load() }
        .task(id: feed.version) { await load() }
        .environment(\.zoomNamespace, zoom)
        .createPartySheet(isPresented: $showCreate, from: ZoomSource.createCard, in: zoom, onCreated: onCreated)
        .sheet(item: $selected) { opened in
            PartyDetailView(partyID: opened.party.id) { feed.changed() }
                .zoomDestination(opened.id, in: zoom)
        }
    }

    // MARK: Kopf

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Parties").font(.largeTitle.bold())
            Spacer()
            FilterMenu(filter: $filter)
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
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    // MARK: Abschnitte

    @ViewBuilder
    private var sections: some View {
        // Jede Reihe öffnet unter ihrem Namen, damit die Party aus genau dieser Karte zoomt.
        let open: (String) -> (PartySummary) -> Void = { row in { selected = OpenedParty(party: $0, row: row) } }

        if let next = nextParty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Deine nächste Party")
                Button { open("Next")(next) } label: {
                    PhotoCard(
                        party: next,
                        ratio: 1.8,
                        cornerRadius: 24,
                        blurFrom: 0.3,
                        subtitle: "\(next.hostName) · \(PartyFormat.dayAndTime(next.eventDate, allDay: next.isAllDay ?? false))",
                        // Schrift wie bei Upcoming (Arthur 2026-12-05).
                        trailingLabel: PartyFormat.countdown(next.eventDate)
                    )
                }
                .buttonStyle(.plain)
                .zoomSource(ZoomSource(row: "Next", party: next.id), in: zoom, cornerRadius: 24)
                .padding(.horizontal, 20)
            }
        }

        if !shownUpcoming.isEmpty {
            CardRow(title: "Upcoming", parties: shownUpcoming, open: open("Upcoming")) { party in
                PhotoCard(party: party, subtitle: PartyFormat.shortDay(party.eventDate))
            }
        }

        if let highlights {
            HighlightsSection(month: highlights.month, parties: highlights.parties, open: open("Highlights"))
        }

        let clubs = shownUpcoming.filter { $0.category == "club" }
        if !clubs.isEmpty {
            CardRow(title: "Clubs", parties: clubs, open: open("Clubs")) { party in
                PhotoCard(party: party, subtitle: party.organizer)
            }
        }

        let privateParties = shownUpcoming.filter { !$0.isPublic }
        if !privateParties.isEmpty {
            CardRow(title: "Private Parties", parties: privateParties, open: open("Private Parties")) { party in
                PhotoCard(party: party, subtitle: PartyFormat.shortDay(party.eventDate), showsHost: true)
            }
        }

        GoingRow(parties: shownGoing, open: open("Going"), explore: openExplore)
        HostingRow(title: "Meine Parties", parties: shownHosting, open: open("Meine Parties"), create: { showCreate = true })
    }

    // MARK: Daten

    private var shownUpcoming: [PartySummary] { filter.apply(upcoming).on(day) }
    /// Abgesagte Partys gehören nicht unter Going.
    private var shownGoing: [PartySummary] { filter.apply(going).on(day).filter { $0.myStatus != "not_going" } }
    private var shownHosting: [PartySummary] { filter.apply(hosting).on(day) }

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

    private var isFiltering: Bool { filter.isActive || day != nil }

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
        do {
            async let explore: [PartySummary] = supabase.rpc("get_explore_parties").execute().value
            async let mine: [PartySummary] = supabase.rpc("get_my_parties").execute().value
            async let hosted: [PartySummary] = supabase.rpc("get_hosting_parties").execute().value
            (upcoming, going, hosting) = try await (explore, mine, hosted)
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }
}

// MARK: Filter

/// Öffentlich/Privat und die Kategorien, mehrere gleichzeitig. Nichts gewählt heißt: kein Filter.
struct PartyFilter: Equatable {
    var visibility: Set<String> = []
    var categories: Set<String> = []

    static let categoryOptions = [("house", "Hausparty"), ("birthday", "Geburtstag"), ("club", "Club"), ("school", "Schul- / Uni-Party"), ("open_air", "Open-air"), ("festival", "Festival"), ("other", "Sonstiges")]

    var isActive: Bool { !visibility.isEmpty || !categories.isEmpty }

    func apply(_ parties: [PartySummary]) -> [PartySummary] {
        parties.filter { party in
            let visibilityOK = visibility.isEmpty || visibility.contains(party.isPublic ? "public" : "private")
            let categoryOK = categories.isEmpty || categories.contains(party.category ?? "")
            return visibilityOK && categoryOK
        }
    }
}

private struct FilterMenu: View {
    @Binding var filter: PartyFilter

    var body: some View {
        Menu {
            Section {
                toggle("Öffentlich", isOn: filter.visibility.contains("public")) { flip(&filter.visibility, "public") }
                toggle("Privat", isOn: filter.visibility.contains("private")) { flip(&filter.visibility, "private") }
            }
            Section {
                ForEach(PartyFilter.categoryOptions, id: \.0) { value, label in
                    toggle(label, isOn: filter.categories.contains(value)) { flip(&filter.categories, value) }
                }
            }
            if filter.isActive {
                Button("Filter zurücksetzen", systemImage: "xmark.circle") { filter = PartyFilter() }
            }
        } label: {
            Image(systemName: filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color(.label))
                .frame(width: 40, height: 40)
                .glassEffect(.regular.interactive(), in: Circle())
        }
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel("Filter")
    }

    private func toggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if isOn {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private func flip(_ set: inout Set<String>, _ value: String) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }
}

#if DEBUG
extension PartySummary {
    /// Beispieldaten relativ zu jetzt, damit `in 5h`, `Morgen` und die Highlights stimmen.
    static func samples() -> [PartySummary] {
        func party(_ n: Int, _ title: String, image: Int, hours: Double, isPublic: Bool, host: (String, String), status: String?, category: String, organizer: String? = nil) -> String {
            let date = ISO8601DateFormatter().string(from: Date().addingTimeInterval(hours * 3600))
            let organizerJSON = organizer.map { "\"\($0)\"" } ?? "null"
            let statusJSON = status.map { "\"\($0)\"" } ?? "null"
            return """
            {"id":"00000000-0000-4000-8000-0000000000\(10 + n)","title":"\(title)","background_url":"/backgrounds/bg-\(image).jpg","event_date":"\(date)","ends_at":null,"is_public":\(isPublic),"host_id":"00000000-0000-4000-8000-00000000000\(n)","host_firstname":"\(host.0)","host_lastname":"\(host.1)","host_avatar_url":null,"host_avatar_color":"#1E5CFF","lat":51.3,"lng":12.3,"is_exact":true,"my_status":\(statusJSON),"category":"\(category)","category_other":null,"is_all_day":false,"organizer_name":\(organizerJSON)}
            """
        }
        let json = "[" + [
            party(1, "Alfreds Hausparty", image: 2, hours: 5, isPublic: false, host: ("Alfred", "Klemm"), status: "waitlisted", category: "house"),
            party(2, "Open-air Velvet", image: 3, hours: 50, isPublic: true, host: ("areuout", ""), status: "going", category: "open_air", organizer: "Velvet"),
            party(3, "Halloweenparty", image: 4, hours: 80, isPublic: true, host: ("areuout", ""), status: nil, category: "club", organizer: "Velvet"),
            party(4, "Techno Night", image: 5, hours: 120, isPublic: true, host: ("areuout", ""), status: nil, category: "club", organizer: "Twenty-One"),
            party(5, "Davids Hausparty", image: 6, hours: 150, isPublic: false, host: ("David", "Meier"), status: "requested", category: "house"),
            party(6, "Arthurs Geburtstag", image: 2, hours: 200, isPublic: false, host: ("Arthur", "Kunz"), status: nil, category: "other"),
        ].joined(separator: ",") + "]"
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PartySummary].self, from: Data(json.utf8))) ?? []
    }
}
#endif
