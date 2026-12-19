import Supabase
import SwiftUI

/// Wohin man aus einem Profil weitergeht. Alles, was Profile zeigt, liegt in einem
/// `ProfileStack`; Personen öffnen sich mit `NavigationLink(value: ProfileRoute.user(id))`,
/// die Zähler pushen über `pushProfile`. Nur ein Weg in einem Stapel: Gemischt mit
/// `navigationDestination(item:)` hing die App beim Öffnen eines Freundes (Arthur 2026-12-13).
enum ProfileRoute: Hashable {
    case user(UUID)
    case friends(UUID)
    case parties(UUID, ProfilePartyList)
}

/// Ein NavigationStack mit Pfad für Profile, Freundeslisten und Partylisten.
struct ProfileStack<Root: View>: View {
    @ViewBuilder var root: Root
    @State private var path: [ProfileRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            root.navigationDestination(for: ProfileRoute.self) { ProfileRouteDestination(route: $0) }
        }
        .environment(\.pushProfile, ProfilePush { path.append($0) })
    }
}

/// Für Knöpfe, die keine NavigationLinks sind (die Zähler).
struct ProfilePush {
    let push: (ProfileRoute) -> Void
    func callAsFunction(_ route: ProfileRoute) { push(route) }
}

extension EnvironmentValues {
    @Entry var pushProfile: ProfilePush? = nil
}

struct ProfileRouteDestination: View {
    let route: ProfileRoute

    var body: some View {
        switch route {
        case .user(let id): UserProfileView(userID: id)
        case .friends(let id): FriendsListView(userID: id)
        case .parties(let id, let list): ProfilePartiesView(userID: id, list: list)
        }
    }
}

// MARK: Fremdes Profil

/// Profil einer anderen Person (Mockup 5): großer Name, Teilen oben rechts, die Zähler, `Folgen`
/// und darunter ihre kommenden Partys. Friends und Attended öffnen sich nur für Freunde.
struct UserProfileView: View {
    let userID: UUID
    @Environment(ProfileStore.self) private var me
    @Environment(PartyFeed.self) private var feed
    @State private var profile: PublicProfile?
    @State private var hosted: [PartySummary] = []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var isBusy = false
    @State private var askRemove = false
    @State private var errorMessage: String?
    @Environment(\.pushProfile) private var pushProfile
    @State private var askReport = false
    @State private var askBlock = false
    @State private var notice: String?
    @State private var chatThread: UUID?
    @Environment(\.openDMPartner) private var openDMPartner
    @Environment(\.dismiss) private var dismiss

    private var isMe: Bool { userID == me.userID }
    /// Die Listen hinter den Zählern sieht nur die Person selbst und ihre Freunde.
    private var mayOpenLists: Bool { isMe || profile?.friendship == .friends }

    var body: some View {
        // Eine einzige ScrollView von Anfang an: Wechselte die Seite erst nach dem Laden vom
        // Ladekreis zur ScrollView, schaukelten sich großer Titel und Safe Area gegenseitig auf
        // und die App hing (Arthur 2026-12-13).
        ScrollView {
            Group {
                if let profile {
                    content(profile)
                        .transition(.reveal)
                } else if isLoading {
                    EmptyView()
                } else if loadFailed {
                    LoadFailedView(message: "Dieses Profil konnte nicht geladen werden.") { await load() }
                        .padding(.top, 60)
                } else {
                    ContentUnavailableView("Dieses Profil gibt es nicht", systemImage: "person.crop.circle.badge.questionmark",
                                           description: Text("Der Account wurde gelöscht oder ist nicht sichtbar."))
                        .padding(.top, 60)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .overlay { if isLoading && profile == nil { PageLoader() } }
        .refreshable { await load() }
        .motion(.smooth(duration: 0.45), value: profile == nil)
        .motion(value: loadFailed)
        .background(Color.appBackground)
        .navigationTitle(profile?.name ?? "")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if profile != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: Friends.shareURL(for: userID)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Account teilen")
                }
                // Melden und Blockieren im Profil (Nutzungsbedingungen § 13).
                if !isMe {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Melden", systemImage: "exclamationmark.bubble") { askReport = true }
                            Button("Blockieren", systemImage: "hand.raised", role: .destructive) { askBlock = true }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel("Mehr")
                    }
                }
            }
        }
        .directChat(thread: $chatThread)
        .task(id: feed.version) { await load() }
        .alert(profile?.friendship == .outgoing ? "Anfrage zurückziehen?" : "\(profile?.name ?? "") entfernen?", isPresented: $askRemove) {
            Button("Abbrechen", role: .cancel) {}
            Button(profile?.friendship == .outgoing ? "Zurückziehen" : "Entfernen", role: .destructive) {
                Task { await remove() }
            }
        } message: {
            if profile?.friendship == .friends {
                Text("Ihr seht danach nicht mehr, wer von euch zu welchen Partys geht.")
            }
        }
        .alert("Weshalb meldest du \(profile?.firstname ?? "diese Person")?", isPresented: $askReport) {
            ForEach(PartyDetailModel.ReportReason.allCases.filter { $0 != .organizer }, id: \.self) { reason in
                Button(reason.label, role: .destructive) { Task { await report(reason) } }
            }
            Button("Abbrechen", role: .cancel) {}
        }
        .alert("\(profile?.name ?? "Person") blockieren?", isPresented: $askBlock) {
            Button("Abbrechen", role: .cancel) {}
            Button("Blockieren", role: .destructive) { Task { await block() } }
        } message: {
            Text("Ihr seht gegenseitig keine Partys mehr, eure Freundschaft endet, und eure Zusagen und Anfragen untereinander werden entfernt. Unter Profil, Einstellungen, Blockierte Personen kannst du das rückgängig machen.")
        }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("Fertig") {}
        } message: {
            Text("Wir sehen sie uns innerhalb von 24 Stunden an. Die gemeldete Person erfährt nicht, dass die Meldung von dir kommt.")
        }
        .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func report(_ reason: PartyDetailModel.ReportReason) async {
        do {
            try await Friends.report(userID, reason: reason.rawValue)
            notice = "Danke für deine Meldung"
        } catch {
            errorMessage = "Deine Meldung konnte nicht gesendet werden."
        }
    }

    private func block() async {
        do {
            try await Participation.block(userID)
            feed.changed()
            profile = nil
            dismiss()
        } catch {
            errorMessage = (error as? PostgrestError)?.message ?? "Das hat nicht geklappt. Versuch es nochmal."
        }
    }

    private func content(_ profile: PublicProfile) -> some View {
            VStack(alignment: .leading, spacing: 20) {
                ProfileStatsRow(
                    avatarURL: profile.avatarURL,
                    avatarColor: profile.avatarColor ?? "#C4C4C6",
                    initials: FullName.initials(first: profile.firstname, last: profile.lastname),
                    friends: profile.friendsCount,
                    attended: profile.attendedCount,
                    hosted: profile.hostedCount,
                    openFriends: mayOpenLists ? { push(.friends(userID)) } : nil,
                    openAttended: mayOpenLists ? { push(.parties(userID, .attended)) } : nil,
                    openHosted: mayOpenLists ? { push(.parties(userID, .hosted)) } : nil
                )
                if !isMe {
                    ProfileActionRow(title: profile.friendship.buttonTitle, isBusy: isBusy, action: friendButtonTapped) {
                        // Nur Freunde schreiben sich (Direct Messages Plan).
                        if profile.friendship == .friends {
                            MessageProfileButton { Task { await openChat() } }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "Hosted")
                    if hosted.isEmpty {
                        ContentUnavailableView("Keine kommenden Partys", systemImage: "party.popper",
                                               description: Text("\(profile.firstname ?? "Diese Person") hostet gerade keine Party."))
                    } else {
                        WidePartyList(parties: hosted, row: "user-\(userID)")
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
            .motion(.snappy, value: profile.friendship)
    }

    private func push(_ route: ProfileRoute) { pushProfile?(route) }

    private func openChat() async {
        // Aus genau diesem Chat gekommen: zurück, statt ihn doppelt zu öffnen.
        if openDMPartner == userID {
            dismiss()
            return
        }
        do {
            chatThread = try await DirectMessages.open(with: userID)
        } catch {
            errorMessage = "Der Chat konnte nicht geöffnet werden."
        }
    }

    private func friendButtonTapped() {
        guard let profile else { return }
        switch profile.friendship {
        case .none, .incoming:
            Task { await follow(accept: profile.friendship == .incoming) }
        case .outgoing, .friends:
            askRemove = true
        case .selfProfile:
            break
        }
    }

    private func load() async {
        defer { isLoading = false }
        #if DEBUG
        if me.isSample, let person = FriendsGoing.samples.first(where: { $0.userID == userID }) {
            // Wie eine echte Ladezeit: nur so zeigte sich der Hänger (2026-12-13).
            try? await Task.sleep(for: .milliseconds(150))
            let fields: [String: Any] = [
                "id": userID.uuidString, "firstname": person.firstname ?? "", "lastname": person.lastname ?? "",
                "avatar_url": person.avatarURL ?? NSNull(), "avatar_color": person.avatarColor ?? "#65C466",
                "friends_count": 7, "attended_count": 4, "hosted_count": 2, "friendship": "friends",
            ]
            profile = try? JSONDecoder().decode(PublicProfile.self, from: JSONSerialization.data(withJSONObject: fields))
            hosted = Array(PartySummary.samples().prefix(2))
            return
        }
        #endif
        do {
            async let head = Friends.profile(userID)
            async let parties = Friends.parties(of: userID, list: .upcomingHosted)
            let (loaded, list) = try await (head, parties)
            profile = loaded
            hosted = list
            loadFailed = false
        } catch {
            if profile == nil { loadFailed = true }
        }
    }

    private func follow(accept: Bool) async {
        isBusy = true
        defer { isBusy = false }
        do {
            if accept {
                try await Friends.accept(userID)
                profile?.friendship = .friends
            } else {
                profile?.friendship = try await Friends.follow(userID)
            }
            feed.changed()
        } catch {
            errorMessage = (error as? PostgrestError)?.message ?? "Das hat nicht geklappt. Versuch es nochmal."
        }
    }

    private func remove() async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await Friends.remove(userID)
            profile?.friendship = .none
            feed.changed()
        } catch {
            errorMessage = "Das hat nicht geklappt. Versuch es nochmal."
        }
    }
}

// MARK: Freundesliste mit Personensuche

/// Die Freunde einer Person. In der eigenen Liste sucht oben das Suchfeld nach Personen
/// (Arthur 2026-12-07: die Personensuche lebt hier).
struct FriendsListView: View {
    let userID: UUID
    @Environment(ProfileStore.self) private var me
    @Environment(PartyFeed.self) private var feed
    @State private var friends: [PersonSummary] = []
    @State private var results: [PersonSummary] = []
    @State private var query = ""
    @State private var isLoading = true
    @State private var isSearching = false
    @State private var removing: PersonSummary?
    @State private var errorMessage: String?

    private var isMine: Bool { userID == me.userID }
    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        list
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .navigationTitle("Friends")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(SearchIfMine(isMine: isMine, query: $query))
            .task(id: feed.version) { await load() }
            .task(id: trimmed) { await search() }
            .alert(removing.map { "\($0.name) entfernen?" } ?? "", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
                Button("Abbrechen", role: .cancel) {}
                Button("Entfernen", role: .destructive) {
                    if let person = removing { Task { await remove(person) } }
                }
            }
            .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") {}
            } message: {
                Text(errorMessage ?? "")
            }
    }

    @ViewBuilder
    private var list: some View {
        if trimmed.count >= 2 {
            List {
                ForEach(results) { person in
                    NavigationLink(value: ProfileRoute.user(person.userID)) {
                        PersonListRow(person: person) {
                            if let label = searchLabel(person.friendship) {
                                Text(label).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .overlay {
                if !isSearching && results.isEmpty {
                    ContentUnavailableView.search(text: trimmed)
                }
            }
        } else {
            List {
                ForEach(friends) { person in
                    NavigationLink(value: ProfileRoute.user(person.userID)) {
                        PersonListRow(person: person)
                    }
                    .swipeActions {
                        if isMine {
                            Button("Entfernen", role: .destructive) { removing = person }
                        }
                    }
                }
            }
            .overlay {
                if !isLoading && friends.isEmpty {
                    ContentUnavailableView(
                        "Noch keine Freunde",
                        systemImage: "person.2",
                        description: Text(isMine ? "Such oben nach Leuten, die du kennst, und tippe auf Folgen." : "Hier ist noch niemand.")
                    )
                }
            }
        }
    }

    private func searchLabel(_ state: Friendship?) -> String? {
        switch state {
        case .friends: "Freunde"
        case .outgoing: "Angefragt"
        case .incoming: "Fragt dich"
        default: nil
        }
    }

    private func load() async {
        defer { isLoading = false }
        #if DEBUG
        if me.isSample { friends = FriendsGoing.samples; return }
        #endif
        if let loaded = try? await Friends.friends(of: userID) { friends = loaded }
    }

    private func search() async {
        guard isMine, trimmed.count >= 2 else { results = []; return }
        isSearching = true
        defer { isSearching = false }
        // Erst suchen, wenn kurz nichts getippt wurde.
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        if let found = try? await Friends.search(trimmed), !Task.isCancelled { results = found }
    }

    private func remove(_ person: PersonSummary) async {
        do {
            try await Friends.remove(person.userID)
            withAnimation { friends.removeAll { $0.userID == person.userID } }
            feed.changed()
        } catch {
            errorMessage = "\(person.name) konnte nicht entfernt werden."
        }
    }
}

/// Das Suchfeld nur in der eigenen Freundesliste.
private struct SearchIfMine: ViewModifier {
    let isMine: Bool
    @Binding var query: String

    func body(content: Content) -> some View {
        if isMine {
            content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Personen suchen")
        } else {
            content
        }
    }
}

// MARK: Partylisten hinter Attended und Hosted

struct ProfilePartiesView: View {
    let userID: UUID
    let list: ProfilePartyList
    @Environment(PartyFeed.self) private var feed
    @State private var parties: [PartySummary] = []
    @State private var isLoading = true

    var body: some View {
        ScrollView {
            if isLoading && parties.isEmpty {
                EmptyView()
            } else if parties.isEmpty {
                ContentUnavailableView(
                    list == .attended ? "Noch bei keiner Party" : "Noch keine Party gehostet",
                    systemImage: list == .attended ? "ticket" : "party.popper"
                )
                .padding(.top, 60)
            } else {
                WidePartyList(parties: parties, row: "\(list.rawValue)-\(userID)")
                    .padding(.vertical, 8)
                    .transition(.reveal)
            }
        }
        .overlay { if isLoading && parties.isEmpty { PageLoader() } }
        .motion(.smooth(duration: 0.45), value: isLoading)
        .background(Color.appBackground)
        .navigationTitle(list == .attended ? "Attended" : "Hosted")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: feed.version) {
            defer { isLoading = false }
            if let loaded = try? await Friends.parties(of: userID, list: list) { parties = loaded }
        }
    }
}
