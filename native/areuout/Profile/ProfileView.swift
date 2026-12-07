import Supabase
import SwiftUI

/// Profil-Tab (Mockups Arthur 2026-12-07): oben News, Name und Einstellungen; darunter Bild und
/// die Zähler Friends, Attended, Hosted; `Bearbeiten` und Teilen; dann vier Tabs: Partys, bei
/// denen man dabei ist, eigene Partys, gemerkte Partys und (später) Chats.
struct ProfileView: View {
    enum Sheet: String, Identifiable {
        case news, settings, edit, admin
        var id: String { rawValue }
    }

    @Environment(ProfileStore.self) private var profile
    @Environment(PartyFeed.self) private var feed
    var openExplore: () -> Void = {}
    /// Nach dem Erstellen: die neue Party zeigt die Tab-Leiste.
    var onCreated: (UUID) -> Void = { _ in }
    /// Nur im Simulator ohne Login (-uiPreviewProfile): Beispieldaten statt Server.
    var sample: [PartySummary]?

    @State private var tab: ProfileTab = .going
    @State private var stats: PublicProfile?
    @State private var going: [PartySummary] = []
    @State private var hosting: [PartySummary] = []
    @State private var saved: [PartySummary] = []
    @State private var newsCount = 0
    @State private var hasLoaded = false
    @State private var sheet: Sheet?
    @State private var showCreate = false
    @State private var pushed: ProfileRoute?
    @Namespace private var zoom

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ProfileStatsRow(
                        avatarURL: profile.profile?.avatarURL,
                        avatarColor: profile.profile?.avatarColor ?? "#C4C4C6",
                        initials: profile.initials,
                        friends: stats?.friendsCount,
                        attended: stats?.attendedCount,
                        hosted: stats?.hostedCount,
                        openFriends: route { .friends($0) },
                        openAttended: route { .parties($0, .attended) },
                        openHosted: route { .parties($0, .hosted) }
                    )
                    ProfileActionRow(title: "Bearbeiten", action: { sheet = .edit }) {
                        if let id = profile.userID { ShareProfileButton(user: id) }
                    }
                    ProfileTabBar(selection: $tab)
                        .padding(.top, 8)
                    tabContent
                        .frame(maxWidth: .infinity)
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
                .motion(.snappy, value: tab)
                .motion(value: going.map(\.id) + hosting.map(\.id) + saved.map(\.id))
            }
            .background(Color.appBackground)
            .refreshable { await load() }
            .navigationTitle(profile.fullName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { sheet = .news } label: {
                        Image(systemName: newsCount > 0 ? "bell.badge" : "bell")
                            .symbolRenderingMode(newsCount > 0 ? .palette : .monochrome)
                            .foregroundStyle(Color.red, Color(.label))
                    }
                    .accessibilityLabel(newsCount > 0 ? "News, \(newsCount) neu" : "News")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sheet = .settings } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Einstellungen")
                }
            }
            .profileRoutes()
            .profileRoute($pushed)
        }
        .environment(\.zoomNamespace, zoom)
        .createPartySheet(isPresented: $showCreate, from: ZoomSource.createCard, in: zoom, onCreated: onCreated)
        .task(id: feed.version) { await load() }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .news: NewsView()
                case .settings: SettingsSheet(openAdmin: { openAdmin() })
                case .edit: EditProfileSheet()
                case .admin: AdminView()
                }
            }
            .withoutTabBarClearance()
        }
        // Über die Mitteilung des Agents kann das vor dem Profil ankommen, darum auch isAdmin beobachten.
        .onChange(of: profile.showAdmin, initial: true) { openAdminIfAsked() }
        .onChange(of: profile.isAdmin) { openAdminIfAsked() }
    }

    // MARK: Tabs

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .going:
            if going.isEmpty {
                empty("Noch keine Partys", icon: "ticket", text: "Partys, bei denen du dabei bist, stehen hier.") {
                    Button("Partys entdecken", action: openExplore)
                }
            } else {
                WidePartyList(parties: going, row: "profile-going")
            }
        case .hosting:
            if hosting.isEmpty {
                empty("Keine eigene Party", icon: "party.popper", text: "Partys, die du hostest, stehen hier.") {
                    Button("Party erstellen") { showCreate = true }
                }
            } else {
                WidePartyList(parties: hosting, row: "profile-hosting")
            }
        case .saved:
            if saved.isEmpty {
                empty("Nichts gemerkt", icon: "star", text: "Tippe in einer Party auf den Stern, um sie dir zu merken.") {
                    Button("Partys entdecken", action: openExplore)
                }
            } else {
                WidePartyList(parties: saved, row: "profile-saved", unsave: { party in Task { await unsave(party) } })
            }
        case .chats:
            empty("Chats kommen bald", icon: "bubble.left.and.bubble.right", text: "Hier schreibst du bald direkt mit einzelnen Leuten.") {
                EmptyView()
            }
        }
    }

    private func empty<Actions: View>(_ title: String, icon: String, text: String, @ViewBuilder actions: () -> Actions) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(text)
        } actions: {
            actions()
        }
        .padding(.top, 12)
        .opacity(hasLoaded ? 1 : 0)
    }

    // MARK: Daten

    private func route(_ make: @escaping (UUID) -> ProfileRoute) -> (() -> Void)? {
        guard let id = profile.userID else { return nil }
        return { pushed = make(id) }
    }

    /// Lädt alles parallel. Was fehlschlägt, behält seinen alten Stand.
    private func load() async {
        #if DEBUG
        if let sample {
            stats = PublicProfile.sample
            going = sample.filter { $0.myStatus != nil }
            hosting = sample.filter { $0.hostFirstname == "Arthur" }
            saved = Array(sample.prefix(2))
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

        if let loaded = await head { stats = loaded }
        if let mine = await mine { going = mine.filter { $0.myStatus != "not_going" } }
        if let hosted = await hosted { hosting = hosted }
        if let savedList = await savedList { saved = savedList }
        let friendCount = await friendRequests?.count
        let joinCount = await joinRequests?.count
        if friendCount != nil || joinCount != nil {
            newsCount = (friendCount ?? 0) + (joinCount ?? 0)
        }
        hasLoaded = true
    }

    private func unsave(_ party: PartySummary) async {
        withAnimation { saved.removeAll { $0.id == party.id } }
        do {
            try await SavedParties.remove(party.id)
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
