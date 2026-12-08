import Supabase
import SwiftUI

// Direktnachrichten und der gemeinsame Posteingang im Chats-Tab (Direct Messages Plan,
// Arthur 2026-12-07). Nur Freunde schreiben sich; der Server prüft das (open_dm,
// send_dm_message).

/// Eine Zeile im Posteingang (get_inbox): eine Direktnachricht oder der Chat einer Party.
nonisolated struct InboxItem: Decodable, Identifiable, Equatable {
    enum Kind: String, Decodable {
        case dm, party
    }

    let kind: Kind
    /// Das Gespräch oder die Party.
    let id: UUID
    let title: String
    /// Nur bei Direktnachrichten: die andere Person.
    let userID: UUID?
    let avatarURL: String?
    let avatarColor: String?
    /// Nur bei Partys: das Party-Bild.
    let imageURL: String?
    let lastFirstname: String?
    let lastIsMine: Bool
    let lastBody: String
    let lastAt: Date
    let unreadCount: Int
    let muted: Bool
    let canSend: Bool

    enum CodingKeys: String, CodingKey {
        case kind, id, title, muted
        case userID = "user_id"
        case avatarURL = "avatar_url"
        case avatarColor = "avatar_color"
        case imageURL = "image_url"
        case lastFirstname = "last_firstname"
        case lastIsMine = "last_is_mine"
        case lastBody = "last_body"
        case lastAt = "last_at"
        case unreadCount = "unread_count"
        case canSend = "can_send"
    }

    /// `Du: Bis gleich`, bei Partys `Lena: Bring ich mit!`, bei Direktnachrichten nur der Text.
    var preview: String {
        if lastIsMine { return "Du: \(lastBody)" }
        if kind == .party, let lastFirstname, !lastFirstname.isEmpty { return "\(lastFirstname): \(lastBody)" }
        return lastBody
    }

    /// Party-Bilder liegen als `/backgrounds/…` auf der Website oder als volle URL.
    var partyImage: URL? {
        guard let imageURL else { return nil }
        if imageURL.hasPrefix("/") { return AppConfig.websiteURL.appending(path: String(imageURL.dropFirst())) }
        return URL(string: imageURL)
    }
}

#if DEBUG
extension InboxItem {
    /// Nur zum Ansehen im Simulator ohne Login (-uiPreviewProfile, Chats-Tab).
    static func samples() -> [InboxItem] {
        let now = Date()
        return [
            InboxItem(kind: .dm, id: UUID(), title: "Lena Schmidt", userID: UUID(), avatarURL: nil, avatarColor: "#F27BA6",
                      imageURL: nil, lastFirstname: "Lena", lastIsMine: false, lastBody: "Kommst du heute Abend auch?",
                      lastAt: now.addingTimeInterval(-600), unreadCount: 2, muted: false, canSend: true),
            InboxItem(kind: .party, id: UUID(), title: "Alfreds Hausparty", userID: nil, avatarURL: nil, avatarColor: nil,
                      imageURL: "/backgrounds/bg-1.jpg", lastFirstname: "Max", lastIsMine: false, lastBody: "Ich bring meine Boxen mit",
                      lastAt: now.addingTimeInterval(-3600 * 3), unreadCount: 0, muted: true, canSend: true),
            InboxItem(kind: .dm, id: UUID(), title: "Max Becker", userID: UUID(), avatarURL: nil, avatarColor: "#65C466",
                      imageURL: nil, lastFirstname: "Arthur", lastIsMine: true, lastBody: "Bis morgen!",
                      lastAt: now.addingTimeInterval(-3600 * 30), unreadCount: 0, muted: false, canSend: true),
        ]
    }
}
#endif

nonisolated private struct DMThreadRow: Decodable {
    let userID: UUID
    let firstname: String?
    let lastname: String?
    let avatarURL: String?
    let avatarColor: String?
    let canSend: Bool
    let muted: Bool

    enum CodingKeys: String, CodingKey {
        case firstname, lastname, muted
        case userID = "user_id"
        case avatarURL = "avatar_url"
        case avatarColor = "avatar_color"
        case canSend = "can_send"
    }
}

enum DirectMessages {
    /// Das Gespräch mit einem Freund, wenn nötig neu angelegt.
    static func open(with user: UUID) async throws -> UUID {
        try await supabase.rpc("open_dm", params: ["p_user_id": user]).execute().value
    }

    /// Wer, ob ich schreiben kann, stumm. nil: das Gespräch gibt es für mich nicht (mehr).
    static func thread(_ id: UUID) async throws -> (partner: ChatPartner, muted: Bool)? {
        let rows: [DMThreadRow] = try await supabase.rpc("get_dm_thread", params: ["p_thread_id": id]).execute().value
        guard let row = rows.first else { return nil }
        let partner = ChatPartner(
            userID: row.userID, firstname: row.firstname, lastname: row.lastname,
            avatarURL: row.avatarURL, avatarColor: row.avatarColor, canSend: row.canSend
        )
        return (partner, row.muted)
    }

    static func inbox() async throws -> [InboxItem] {
        try await supabase.rpc("get_inbox").execute().value
    }
}

// MARK: Ein Gespräch öffnen

extension View {
    /// Öffnet eine Direktnachricht als eigenes Fenster, wie den Party-Chat.
    func directChat(thread: Binding<UUID?>) -> some View {
        fullScreenCover(item: thread) { id in
            DirectChatScreen(threadID: id)
        }
    }
}

/// Lädt die andere Person und zeigt dann den Chat.
struct DirectChatScreen: View {
    let threadID: UUID
    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var profile
    @State private var loaded: (partner: ChatPartner, muted: Bool)?
    @State private var failed = false

    var body: some View {
        Group {
            if let loaded {
                PartyChatView(
                    model: PartyChatModel(threadID: threadID),
                    title: loaded.partner.name,
                    subtitle: nil,
                    imageURL: nil,
                    myUserID: profile.userID,
                    isMuted: loaded.muted,
                    partner: loaded.partner
                )
            } else if failed {
                ContentUnavailableView {
                    Label("Chat nicht gefunden", systemImage: "bubble.left.and.exclamationmark.bubble.right")
                } description: {
                    Text("Dieses Gespräch gibt es nicht mehr.")
                } actions: {
                    Button("Schließen") { dismiss() }
                }
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task {
            do {
                if let result = try await DirectMessages.thread(threadID) {
                    loaded = result
                } else {
                    failed = true
                }
            } catch {
                failed = true
            }
        }
    }
}

// MARK: Posteingang

/// Der Chats-Tab im eigenen Profil: Direktnachrichten und Party-Chats, neueste zuerst.
struct ChatsInbox: View {
    /// Nur im Simulator ohne Login.
    var sample: [InboxItem]?

    @Environment(ProfileStore.self) private var profile
    @Environment(PartyFeed.self) private var feed
    @Environment(\.scenePhase) private var scenePhase
    @State private var items: [InboxItem] = []
    @State private var hasLoaded = false
    @State private var showCompose = false
    @State private var openThread: UUID?
    @State private var openParty: InboxItem?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Chats").font(.headline)
                Spacer()
                Button { showCompose = true } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color(.label))
                        .frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Neue Nachricht")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            if items.isEmpty {
                ContentUnavailableView(
                    "Noch keine Chats",
                    systemImage: "bubble.left.and.bubble.right",
                    description: Text("Schreib einem Freund oder sag in einer Party etwas im Chat.")
                )
                .padding(.top, 12)
                .opacity(hasLoaded ? 1 : 0)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        Button { open(item) } label: { InboxRow(item: item) }
                            .buttonStyle(.plain)
                        if item.id != items.last?.id {
                            Divider().padding(.leading, 20 + 52 + 12)
                        }
                    }
                }
            }
        }
        .task(id: feed.version) { await load() }
        .task { await listen() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await load() } }
        }
        .sheet(isPresented: $showCompose) {
            FriendPickerSheet { friend in
                showCompose = false
                Task { await startChat(with: friend) }
            }
            .withoutTabBarClearance()
        }
        .fullScreenCover(item: $openThread, onDismiss: { Task { await load() } }) { id in
            DirectChatScreen(threadID: id)
        }
        .fullScreenCover(item: $openParty, onDismiss: { Task { await load() } }) { item in
            PartyChatView(
                model: PartyChatModel(partyID: item.id),
                title: item.title,
                subtitle: nil,
                imageURL: item.partyImage,
                myUserID: profile.userID,
                isMuted: item.muted
            )
        }
        .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func load() async {
        if let sample {
            items = sample
            hasLoaded = true
            return
        }
        if let fresh = try? await DirectMessages.inbox() { items = fresh }
        hasLoaded = true
    }

    /// Solange der Tab offen ist: neue Nachricht irgendwo, Liste neu laden. Realtime liefert
    /// über die RLS-Policies nur Nachrichten, die ich lesen darf.
    private func listen() async {
        guard sample == nil else { return }
        let channel = supabase.channel("inbox")
        let direct = channel.postgresChange(InsertAction.self, schema: "public", table: "dm_messages")
        let party = channel.postgresChange(InsertAction.self, schema: "public", table: "chat_messages")
        do {
            try await channel.subscribeWithError()
        } catch {
            await supabase.removeChannel(channel)
            return
        }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                for await _ in direct { await load() }
            }
            group.addTask { @MainActor in
                for await _ in party { await load() }
            }
        }
        await supabase.removeChannel(channel)
    }

    private func open(_ item: InboxItem) {
        switch item.kind {
        case .dm: openThread = item.id
        case .party: openParty = item
        }
    }

    private func startChat(with friend: PersonSummary) async {
        do {
            // Erst das Sheet schließen lassen, dann den Chat öffnen.
            let id = try await DirectMessages.open(with: friend.userID)
            try? await Task.sleep(for: .milliseconds(400))
            openThread = id
        } catch {
            errorMessage = "Der Chat mit \(friend.name) konnte nicht geöffnet werden."
        }
    }
}

private struct InboxRow: View {
    let item: InboxItem

    var body: some View {
        HStack(spacing: 12) {
            image
                .frame(width: 52, height: 52)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if item.muted {
                        Image(systemName: "bell.slash.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(InboxFormat.time(item.lastAt))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                HStack(alignment: .top) {
                    Text(item.preview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    if item.unreadCount > 0 {
                        Circle()
                            .fill(Color(.label))
                            .frame(width: 10, height: 10)
                            .padding(.top, 5)
                            .accessibilityLabel("\(item.unreadCount) ungelesen")
                    }
                }
            }
        }
        .foregroundStyle(Color(.label))
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var image: some View {
        switch item.kind {
        case .dm:
            AvatarView(
                url: item.avatarURL,
                color: item.avatarColor ?? "#C4C4C6",
                initials: FullName.initials(first: item.title.components(separatedBy: " ").first, last: item.title.components(separatedBy: " ").dropFirst().first),
                size: 52
            )
        case .party:
            Color.appPlaceholder.overlay {
                AsyncImage(url: item.partyImage) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: "party.popper.fill").foregroundStyle(.secondary)
                }
            }
        }
    }
}

enum InboxFormat {
    private static let berlin = TimeZone(identifier: "Europe/Berlin")!

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.timeZone = berlin
        formatter.dateFormat = format
        return formatter
    }

    private static let clock = formatter("HH:mm")
    private static let weekday = formatter("EEEE")
    private static let day = formatter("dd.MM.yy")

    /// `16:40`, `Gestern`, `Donnerstag` oder `05.12.26`, wie Apples Nachrichten.
    static func time(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: Date())).day ?? 0
        switch days {
        case ...0: return clock.string(from: date)
        case 1: return "Gestern"
        case 2..<7: return weekday.string(from: date)
        default: return day.string(from: date)
        }
    }
}

// MARK: Neue Nachricht

/// Die eigenen Freunde; ein Tipp öffnet den Chat.
struct FriendPickerSheet: View {
    let pick: (PersonSummary) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var profile
    @State private var friends: [PersonSummary] = []
    @State private var hasLoaded = false
    @State private var query = ""

    private var shown: [PersonSummary] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return friends }
        return friends.filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        NavigationStack {
            List(shown) { friend in
                Button { pick(friend) } label: { PersonListRow(person: friend) }
                    .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .overlay {
                if hasLoaded, friends.isEmpty {
                    ContentUnavailableView(
                        "Noch keine Freunde",
                        systemImage: "person.2",
                        description: Text("Du kannst nur Freunden schreiben. Folge Leuten über ihr Profil.")
                    )
                } else if hasLoaded, shown.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, prompt: "Freunde suchen")
            .navigationTitle("Neue Nachricht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Schließen")
                }
            }
        }
        .task {
            if let me = profile.userID, let list = try? await Friends.friends(of: me) {
                friends = list
            }
            hasLoaded = true
        }
    }
}
