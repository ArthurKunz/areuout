import SwiftUI

// Bausteine des Profils (Mockups Arthur 2026-12-07), für das eigene und fremde Profile.

/// Profilbild links, rechts die drei Zähler Friends, Attended, Hosted. Jeder Zähler öffnet seine
/// Liste; nil heißt: nicht antippbar (die Liste ist nur für Freunde).
struct ProfileStatsRow: View {
    let avatarURL: String?
    let avatarColor: String
    let initials: String
    let friends: Int?
    let attended: Int?
    let hosted: Int?
    var openFriends: (() -> Void)?
    var openAttended: (() -> Void)?
    var openHosted: (() -> Void)?

    var body: some View {
        HStack(spacing: 20) {
            AvatarView(url: avatarURL, color: avatarColor, initials: initials, size: 84)
            // Gleicher Abstand zwischen den Labels: jeder Zähler so breit wie sein Inhalt, dazwischen gleiche Spacer.
            HStack(alignment: .top, spacing: 0) {
                counter(friends, "Friends", openFriends)
                Spacer(minLength: 12)
                counter(attended, "Attended", openAttended)
                Spacer(minLength: 12)
                counter(hosted, "Hosted", openHosted)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 20)
    }

    private func counter(_ value: Int?, _ title: String, _ action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(value.map(String.init) ?? "–").font(.title3.bold())
                Text(title).font(.subheadline)
            }
            .foregroundStyle(Color(.label))
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(action == nil ? "" : "Öffnet die Liste")
    }
}

/// Der große graue Knopf (`Bearbeiten`, `Folgen`) und daneben der runde Teilen-Knopf.
struct ProfileActionRow<Trailing: View>: View {
    let title: String
    var isBusy = false
    let action: () -> Void
    @ViewBuilder var trailing: Trailing
    @State private var height: CGFloat = 44

    var body: some View {
        HStack(spacing: 8) {
            Button(action: action) {
                ZStack {
                    Text(title).fontWeight(.semibold).opacity(isBusy ? 0 : 1)
                    if isBusy { ProgressView() }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(Color(.label))
            .disabled(isBusy)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 }
            trailing.environment(\.profileActionHeight, height)
        }
        .padding(.horizontal, 20)
    }
}

/// Der runde Knopf neben `Bearbeiten`/`Folgen` und oben in fremden Profilen: Account teilen.
struct ShareProfileButton: View {
    let user: UUID
    /// Neben `Bearbeiten`/`Folgen` so hoch wie der Knopf, sonst 44.
    @Environment(\.profileActionHeight) private var size

    var body: some View {
        ShareLink(item: Friends.shareURL(for: user)) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color(.label))
                .frame(width: size, height: size)
        }
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Account teilen")
    }
}

/// Der runde Knopf neben `Entfernen` in einem Freundesprofil: Chat öffnen. Gleiche Form wie
/// Teilen neben `Bearbeiten` (Arthur, 2026-12-08).
struct MessageProfileButton: View {
    let action: () -> Void
    @Environment(\.profileActionHeight) private var size

    var body: some View {
        Button(action: action) {
            Image(systemName: "bubble.left.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color(.label))
                .frame(width: size, height: size)
        }
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Nachricht")
    }
}

/// Die vier Tabs des eigenen Profils: Teilnahmen, Gehostet, Gemerkt, Chats.
enum ProfileTab: CaseIterable, Hashable {
    case going, hosting, saved, chats

    var icon: String {
        switch self {
        case .going: "ticket"
        case .hosting: "crown"
        case .saved: "star"
        case .chats: "bubble.left.and.bubble.right"
        }
    }

    var title: String {
        switch self {
        case .going: "Dabei"
        case .hosting: "Gehostet"
        case .saved: "Gemerkt"
        case .chats: "Chats"
        }
    }
}

/// Symbole nebeneinander, unter dem gewählten ein Strich, der beim Wechseln gleitet.
struct ProfileTabBar: View {
    @Binding var selection: ProfileTab
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ProfileTab.allCases, id: \.self) { tab in
                let isSelected = selection == tab
                Button {
                    withAnimation(.snappy) { selection = tab }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: tab.icon)
                            .symbolVariant(isSelected ? .fill : .none)
                            .font(.system(size: 20, weight: .medium))
                            .frame(height: 28)
                        ZStack {
                            Capsule().fill(Color.clear).frame(height: 3)
                            if isSelected {
                                Capsule()
                                    .fill(Color(.label))
                                    .frame(width: 44, height: 3)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                    }
                    .foregroundStyle(isSelected ? Color(.label) : Color(.secondaryLabel))
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Party-Karte über die ganze Breite: Bild, Titel und `Veranstalter · Morgen, 23:00 Uhr`.
/// Oben links das Bild des Hosts, im Tab Gemerkt stattdessen der Stern zum Entfernen.
struct WidePartyCard: View {
    let party: PartySummary
    var unsave: (() -> Void)?

    var body: some View {
        PhotoCard(
            party: party,
            ratio: 1.75,
            cornerRadius: 24,
            blurFrom: 0.35,
            subtitle: "\(party.organizer) · \(PartyFormat.dayAndTime(party.eventDate, allDay: party.isAllDay ?? false))",
            reservesTopLeading: unsave != nil
        )
    }
}

/// Senkrechte Liste aus breiten Karten. Öffnet eine Party als Sheet aus ihrer Karte.
struct WidePartyList: View {
    let parties: [PartySummary]
    /// Name der Liste, damit dieselbe Party in zwei Listen zwei Zoom-Quellen ist.
    let row: String
    var unsave: ((PartySummary) -> Void)?
    @Environment(PartyFeed.self) private var feed
    @State private var selected: OpenedParty?
    @Namespace private var zoom

    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(parties) { party in
                Button { selected = OpenedParty(party: party, row: row) } label: {
                    WidePartyCard(party: party, unsave: unsave.map { action in { action(party) } })
                }
                .buttonStyle(.plain)
                .zoomSource(ZoomSource(row: row, party: party.id), in: zoom, cornerRadius: 24)
                // Der Stern liegt neben der Karte, nicht in ihrem Knopf, damit er eigene Tipps bekommt.
                .overlay(alignment: .topLeading) {
                    if let unsave {
                        Button { unsave(party) } label: {
                            Image(systemName: "star.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color(.label))
                                .frame(width: 34, height: 34)
                        }
                        .glassEffect(.regular.interactive(), in: Circle())
                        .padding(8)
                        .accessibilityLabel("Nicht mehr merken")
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .fullScreenCover(item: $selected) { opened in
            PartyDetailView(partyID: opened.party.id) { feed.changed() }
                .zoomDestination(opened.id, in: zoom)
        }
    }
}

/// Eine Person in einer Liste: Bild und Name, rechts optional etwas.
struct PersonListRow<Trailing: View>: View {
    let person: PersonSummary
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(
                url: person.avatarURL,
                color: person.avatarColor ?? "#C4C4C6",
                initials: FullName.initials(first: person.firstname, last: person.lastname),
                size: 40
            )
            Text(person.name).foregroundStyle(Color(.label))
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension PersonListRow where Trailing == EmptyView {
    init(person: PersonSummary) {
        self.init(person: person) { EmptyView() }
    }
}

// MARK: Fremde Profile von überall öffnen

extension View {
    /// Öffnet das Profil einer Person als Sheet (aus Gästeliste, Chat, Host-Name, Link).
    func profileSheet(user: Binding<UUID?>) -> some View {
        sheet(item: user) { id in
            UserProfileSheet(userID: id)
        }
    }
}

/// Ein fremdes (oder das eigene) Profil als Sheet mit eigener Navigation.
struct UserProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    let userID: UUID

    var body: some View {
        NavigationStack {
            UserProfileView(userID: userID)
                .profileRoutes()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        .withoutTabBarClearance()
    }
}

extension EnvironmentValues {
    /// Höhe des großen Knopfs in `ProfileActionRow`, damit der runde Knopf daneben gleich hoch ist.
    @Entry var profileActionHeight: CGFloat = 44
    /// Die Person, deren Direktnachricht gerade offen ist: „Nachricht“ in ihrem Profil
    /// führt dann zurück in diesen Chat, statt ihn ein zweites Mal zu öffnen.
    @Entry var openDMPartner: UUID? = nil
}
