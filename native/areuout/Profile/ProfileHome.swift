import SwiftUI

// Profil im neuen Look, Variante C1 (Mockup Arthur 2026-12-09): Profilbild,
// Zähler, `Bearbeiten` und Teilen; darunter vier Kacheln (Dabei, Meine, Gemerkt, Chats), die
// je ein Sheet öffnen, und die Erinnerungen als Foto-Raster in zwei versetzten Spalten.

/// Kopf des eigenen Profils: Bild, Name, die drei Zähler und die beiden Knöpfe.
struct ProfileHead: View {
    let avatarURL: String?
    let avatarColor: String
    let initials: String
    let name: String
    let friends: Int?
    let attended: Int?
    let hosted: Int?
    var openFriends: (() -> Void)?
    var openAttended: (() -> Void)?
    var openHosted: (() -> Void)?
    let edit: () -> Void
    let user: UUID?

    var body: some View {
        VStack(spacing: 0) {
            // Ohne Regenbogen-Ring (Arthur 2026-12-09).
            AvatarView(url: avatarURL, color: avatarColor, initials: initials, size: 108)
                .accessibilityHidden(true)
            Text(name)
                .font(.system(size: 28, weight: .heavy))
                .multilineTextAlignment(.center)
                .padding(.top, 12)
            HStack(spacing: 28) {
                counter(friends, "Friends", openFriends)
                counter(attended, "Attended", openAttended)
                counter(hosted, "Hosted", openHosted)
            }
            .padding(.top, 12)
            HStack(spacing: 8) {
                Button(action: edit) {
                    Label("Bearbeiten", systemImage: "pencil")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(.white, in: Capsule())
                        .overlay { Capsule().strokeBorder(Color.appCardBorder, lineWidth: 1) }
                }
                .buttonStyle(.plain)
                if let user {
                    ShareProfileButton(user: user).environment(\.profileActionHeight, 46)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
        .foregroundStyle(Color(.label))
    }

    private func counter(_ value: Int?, _ title: String, _ action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            VStack(spacing: 0) {
                Text(value.map(String.init) ?? "–").font(.title3.bold()).monospacedDigit()
                    // Zahlen rollen beim Ändern, statt zu springen.
                    .contentTransition(.numericText(value: Double(value ?? 0)))
                    .motion(.smooth(duration: 0.4), value: value)
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(action == nil ? "" : "Öffnet die Liste")
    }
}

/// Eine Kachel unter dem Kopf, gleicher Aufbau wie die Kategorien. Mit `badge` > 0 steht rechts
/// eine pinke Zahl statt des Pfeils (ungelesene Chats).
struct ProfileTile: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    var iconColor: Color = .white
    var badge = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 38, height: 38)
                    .background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(.label))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                        .motion(.smooth(duration: 0.4), value: subtitle)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                if badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Color.appPink, in: Capsule())
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                } else {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 64)
            .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .cardBorder(cornerRadius: 20)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .motion(.spring(duration: 0.35, bounce: 0.3), value: badge > 0)
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
    }

    static func count(_ n: Int) -> String { n == 1 ? "1 Party" : "\(n) Partys" }
}

/// `Erinnerungen ›`: vergangene Partys als Fotos in zwei versetzten Spalten (links hoch, kurz,
/// hoch …; rechts kurz, hoch …). Höchstens sechs; der Titel öffnet alle.
struct MemoriesSection: View {
    let parties: [PartySummary]
    let hostedIDs: Set<UUID>
    let open: (PartySummary) -> Void
    let showAll: () -> Void
    private var friendsGoing: FriendsGoing { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Erinnerungen", open: showAll)
            let shown = Array(parties.prefix(6))
            HStack(alignment: .top, spacing: 10) {
                column(shown.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element), startsTall: true)
                column(shown.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element), startsTall: false)
            }
            .padding(.horizontal, 16)
        }
        .task(id: parties.map(\.id)) {
            for party in parties.prefix(6) where !hostedIDs.contains(party.id) { friendsGoing.want(party.id) }
        }
    }

    private func column(_ items: [PartySummary], startsTall: Bool) -> some View {
        VStack(spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, party in
                let tall = index.isMultiple(of: 2) == startsTall
                Button { open(party) } label: {
                    MemoryCard(party: party, subtitle: subtitle(party), height: tall ? 250 : 150)
                }
                .buttonStyle(.pressable)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func subtitle(_ party: PartySummary) -> String {
        if hostedIDs.contains(party.id) { return "Host" }
        let count = friendsGoing.friends(at: party.id).count
        switch count {
        case 0: return "Dabei"
        case 1: return "mit 1 Freund"
        default: return "mit \(count) Freunden"
        }
    }
}

/// Ein Foto im Raster: Monat oben links, Titel und `mit 6 Freunden` unten auf der Bildfarbe.
private struct MemoryCard: View {
    let party: PartySummary
    let subtitle: String
    let height: CGFloat

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background { Background() }
            .overlay(alignment: .topLeading) {
                InvitePill(text: party.eventDate.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "de_DE"))),
                           small: true)
                    .padding(10)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(party.title)
                        .font(.system(size: 15, weight: .heavy))
                        .lineLimit(2)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                }
                .foregroundStyle(.white)
                .padding(12)
            }
            .inviteCard(cornerRadius: 24)
            .inviteImage(party.imageURL)
            .accessibilityElement(children: .combine)
    }

    private struct Background: View {
        @Environment(\.inviteImage) private var image
        @Environment(\.inviteColor) private var color

        var body: some View {
            InviteBackground(image: image, color: color, blurStart: 0.4, blurEnd: 0.7, fadeStart: 0.45, fadeEnd: 1)
        }
    }
}

/// Das Postfach als eigenes Sheet (Kachel `Chats`).
struct ChatsSheet: View {
    var sample: [InboxItem]?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView { ChatsInbox(sample: sample).padding(.top, 4) }
                .background(Color.appBackground)
                .navigationTitle("Chats")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Schließen")
                    }
                }
        }
    }
}

#if DEBUG
extension PartySummary {
    /// Vergangene Partys für die Erinnerungen, nur im Simulator ohne Login.
    static func pastSamples() -> [PartySummary] {
        let rows: [(Int, String, Int, Double)] = [
            (1, "Silvester-Warmup", 2, -24 * 9), (2, "Lenas Geburtstag", 8, -24 * 16), (3, "Herbst-Rave", 5, -24 * 40),
            (4, "Kellerparty", 6, -24 * 52),
        ]
        let json = "[" + rows.map { n, title, image, hours in
            let date = ISO8601DateFormatter().string(from: Date().addingTimeInterval(hours * 3600))
            return """
            {"id":"00000000-0000-4000-8000-0000000000\(50 + n)","title":"\(title)","background_url":"/backgrounds/bg-\(image).jpg","event_date":"\(date)","ends_at":null,"is_public":false,"host_id":"00000000-0000-4000-8000-00000000000\(n)","host_firstname":"Lena","host_lastname":"Schmidt","host_avatar_url":null,"host_avatar_color":"#F27BA6","lat":51.3,"lng":12.3,"is_exact":true,"my_status":"going","category":"house","category_other":null,"is_all_day":false,"organizer_name":null,"price":null,"min_age":null}
            """
        }.joined(separator: ",") + "]"
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PartySummary].self, from: Data(json.utf8))) ?? []
    }
}
#endif
