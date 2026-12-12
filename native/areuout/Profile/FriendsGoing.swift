import Observation
import Supabase
import SwiftUI

// „Freunde gehen hin“ (Profil-Redesign, Schritt 8; Arthur 2026-12-08): welche Freunde bei
// einer Party zugesagt haben. Der Server entscheidet, wer wen sieht (get_friends_going):
// nur `going`, ohne Host, private Partys nur für Mitglieder, keine Blockierten.

/// Lädt für viele Party-Karten auf einmal: Karten melden ihre Party an, kurz danach geht
/// eine einzige Anfrage raus. Gemerkt wird alles bis zur nächsten Änderung im Feed.
@MainActor
@Observable
final class FriendsGoing {
    static let shared = FriendsGoing()

    private(set) var byParty: [UUID: [PersonSummary]] = [:]
    @ObservationIgnored private var pending = Set<UUID>()
    @ObservationIgnored private var isScheduled = false

    #if DEBUG
    /// Nur im Simulator ohne Login: jede Party zeigt Beispiel-Freunde.
    @ObservationIgnored var showsSamples = false
    #endif

    func friends(at party: UUID) -> [PersonSummary] { byParty[party] ?? [] }

    /// Von einer Karte: einmal laden, wenn noch nicht bekannt.
    func want(_ party: UUID) {
        guard byParty[party] == nil else { return }
        pending.insert(party)
        schedule()
    }

    /// Party-Detail: immer frisch.
    func refresh(_ party: UUID) async {
        await fetch([party])
    }

    /// Nach einer Änderung (Antwort, Freundschaft): alles Bekannte neu laden.
    func refreshAll() {
        pending.formUnion(byParty.keys)
        schedule()
    }

    func clear() {
        byParty = [:]
        pending = []
    }

    private func schedule() {
        guard !isScheduled else { return }
        isScheduled = true
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            isScheduled = false
            let ids = Array(pending)
            pending = []
            // Der Server nimmt höchstens 100 auf einmal.
            for start in stride(from: 0, to: ids.count, by: 100) {
                await fetch(Array(ids[start..<min(start + 100, ids.count)]))
            }
        }
    }

    private func fetch(_ ids: [UUID]) async {
        guard !ids.isEmpty else { return }
        #if DEBUG
        if showsSamples {
            for id in ids { byParty[id] = Self.samples }
            return
        }
        #endif
        guard supabase.auth.currentUser != nil else { return }
        guard let rows: [Row] = try? await supabase
            .rpc("get_friends_going", params: ["p_event_ids": ids])
            .execute()
            .value
        else { return }
        var result = Dictionary(uniqueKeysWithValues: ids.map { ($0, [PersonSummary]()) })
        for row in rows { result[row.eventID, default: []].append(row.person) }
        byParty.merge(result) { $1 }
    }

    nonisolated private struct Row: Decodable {
        let eventID: UUID
        let person: PersonSummary

        enum CodingKeys: String, CodingKey {
            case eventID = "event_id"
        }

        init(from decoder: Decoder) throws {
            eventID = try decoder.container(keyedBy: CodingKeys.self).decode(UUID.self, forKey: .eventID)
            person = try PersonSummary(from: decoder)
        }
    }

    #if DEBUG
    private static let samples: [PersonSummary] = {
        let json = """
        [{"user_id":"00000000-0000-4000-8000-000000000011","firstname":"Lena","lastname":"Schmidt","avatar_url":"https://www.areuout.de/website/avatars/lena.jpg","avatar_color":"#F27BA6"},
         {"user_id":"00000000-0000-4000-8000-000000000012","firstname":"Max","lastname":"Becker","avatar_url":"https://www.areuout.de/website/avatars/max.jpg","avatar_color":"#65C466"},
         {"user_id":"00000000-0000-4000-8000-000000000013","firstname":"Jonas","lastname":"Weber","avatar_url":"https://www.areuout.de/website/avatars/jonas.jpg","avatar_color":"#6E93FF"},
         {"user_id":"00000000-0000-4000-8000-000000000014","firstname":"Sophie","lastname":"Wolf","avatar_url":"https://www.areuout.de/website/avatars/sophie.jpg","avatar_color":"#F29A2E"},
         {"user_id":"00000000-0000-4000-8000-000000000015","firstname":"Tim","lastname":"Krause","avatar_url":null,"avatar_color":"#A57CF2"},
         {"user_id":"00000000-0000-4000-8000-000000000016","firstname":"Sara","lastname":"Neumann","avatar_url":null,"avatar_color":"#4CC3D9"},
         {"user_id":"00000000-0000-4000-8000-000000000017","firstname":"Paul","lastname":"Fischer","avatar_url":null,"avatar_color":"#E5625C"}]
        """
        return (try? JSONDecoder().decode([PersonSummary].self, from: Data(json.utf8))) ?? []
    }()
    #endif

    /// `Lena geht hin`, `Lena und Max gehen hin`, `Lena, Max und 2 weitere gehen hin`.
    static func text(_ friends: [PersonSummary]) -> String {
        let names = friends.map { $0.firstname?.isEmpty == false ? $0.firstname! : $0.name }
        switch names.count {
        case 0: return ""
        case 1: return "\(names[0]) geht hin"
        case 2: return "\(names[0]) und \(names[1]) gehen hin"
        default: return "\(names[0]), \(names[1]) und \(names.count - 2) weitere gehen hin"
        }
    }
}

/// Die Freunde, die hingehen, als Reihe überlappender Profilbilder mit `+N` am Ende
/// (Arthur 2026-12-08, Mockup). Passt die Reihe nicht, zeigt sie weniger Bilder.
struct FriendsRow: View {
    let friends: [PersonSummary]
    /// Höchstens so viele Bilder, dann `+N`.
    var maxShown = 5
    var size: CGFloat = 30
    var ring: Color = .white.opacity(0.85)

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array(stride(from: maxShown, through: 1, by: -1)), id: \.self) { count in
                row(showing: count)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FriendsGoing.text(friends))
    }

    private func row(showing count: Int) -> some View {
        let shown = min(count, friends.count)
        let rest = friends.count - shown
        return HStack(spacing: -size * 0.22) {
            ForEach(friends.prefix(shown)) { friend in
                AvatarView(
                    url: friend.avatarURL,
                    color: friend.avatarColor ?? "#C4C4C6",
                    initials: FullName.initials(first: friend.firstname, last: friend.lastname),
                    size: size
                )
                .overlay { Circle().stroke(ring, lineWidth: 1.5) }
            }
            if rest > 0 {
                Text("+\(rest)")
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(Color.black)
                    .frame(width: size, height: size)
                    .background(Color(white: 0.9), in: Circle())
                    .overlay { Circle().stroke(ring, lineWidth: 1.5) }
            }
        }
        .fixedSize()
    }
}

/// Die Freunde, die hingehen; ein Tipp öffnet das Profil.
struct FriendsGoingSheet: View {
    let friends: [PersonSummary]
    @Environment(\.dismiss) private var dismiss
    @State private var shownProfile: UUID?

    var body: some View {
        NavigationStack {
            List(friends) { friend in
                Button { shownProfile = friend.userID } label: { PersonListRow(person: friend) }
                    .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .navigationTitle("Freunde gehen hin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Schließen")
                }
            }
        }
        .profileSheet(user: $shownProfile)
    }
}
