import SwiftUI

/// Die Karte im Look des Details, für Inhalte, die mehr als einen Wert zeigen.
struct DetailCardChrome<Content: View>: View {
    let icon: String
    let color: Color
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.detailCardFill) private var cardFill

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color, in: Circle())
            Text(title).font(.headline)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Link unten in einer Karte, wie `Route anzeigen`.
struct CardLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Divider()
            Button(action: action) {
                HStack {
                    Text(title)
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline.weight(.semibold))
            }
            .tint(Color.accentColor)
        }
    }
}

// MARK: Zusage

/// Der Slider `zugesagt` · `vielleicht` · `abgesagt` für Gäste (Native Redesign 5.5). Bei voller
/// Party steht `Warteliste` an der Stelle von `zugesagt`, darunter die eigene Stelle.
struct RSVPPicker: View {
    let status: RSVPStatus?
    var isFull = false
    var waitlistPosition: Int?
    let onChange: (RSVPStatus) -> Void

    private var options: [RSVPStatus] {
        let first: RSVPStatus = status == .waitlisted || (isFull && status != .going) ? .waitlisted : .going
        return [first, .maybe, .notGoing]
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("Deine Antwort", selection: Binding(get: { status }, set: { if let new = $0 { onChange(new) } })) {
                ForEach(options) { option in
                    Label(option.label, systemImage: option.icon).tag(Optional(option))
                }
            }
            .pickerStyle(.segmented)
            if status == .waitlisted, let waitlistPosition {
                Label("Du bist Nr. \(waitlistPosition) auf der Warteliste", systemImage: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.secondaryLabel))
            } else if isFull, status != .going {
                Text("Die Party ist voll. Auf der Warteliste rückst du automatisch nach, sobald ein Platz frei wird.")
                    .font(.footnote)
                    .foregroundStyle(Color(.secondaryLabel))
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, 4)
    }
}

/// Der Knopf unten für alle ohne Antwort (Join Request, App Redesign 3.5). Volle öffentliche
/// Party: Warteliste. Volle private Party: Anfragen bleibt gesperrt (Warteliste Plan D2).
struct JoinBar: View {
    let isPublic: Bool
    let isRequested: Bool
    let isFull: Bool
    let isBusy: Bool
    let join: () -> Void
    let waitlist: () -> Void
    let request: () -> Void
    /// Nochmal tippen zieht die Anfrage zurück, wie `Angefragt` bei Freunden (Arthur 2026-12-14).
    var withdraw: () -> Void = {}
    /// Der runde Stern daneben: Party merken (Arthur 2026-12-07). Nil: kein Stern.
    var isSaved: Bool?
    var toggleSave: () -> Void = {}

    var body: some View {
        HStack(spacing: 8) {
            mainButton
            if let isSaved {
                Button(action: toggleSave) {
                    Image(systemName: isSaved ? "star.fill" : "star")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color(.label))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 54, height: 54)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .sensoryFeedback(.selection, trigger: isSaved)
                .accessibilityLabel(isSaved ? "Nicht mehr merken" : "Merken")
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var mainButton: some View {
        Group {
            if isRequested {
                bar("Angefragt", enabled: true, action: withdraw)
            } else if isFull && isPublic {
                bar("Auf Warteliste setzen", enabled: true, action: waitlist)
            } else if isFull {
                bar("Diese Party ist voll", enabled: false) {}
            } else if isPublic {
                bar("Teilnehmen", enabled: true, action: join)
            } else {
                bar("Anfragen", enabled: true, action: request)
            }
        }
    }

    private func bar(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Kreisel über dem Text statt daneben: der Knopf bleibt beim Laden gleich groß
            // (Arthur 2026-12-14).
            Text(title)
                .foregroundStyle(Color.appOnPrimaryButton)
                .opacity(isBusy ? 0 : 1)
                .frame(maxWidth: .infinity)
                .overlay { if isBusy { ProgressView().tint(Color.appOnPrimaryButton) } }
        }
        .buttonStyle(.glassProminent)
        .tint(Color.appPrimaryButton)
        .buttonBorderShape(.capsule)
        .controlSize(.extraLarge)
        .disabled(!enabled || isBusy)
    }
}

// MARK: Anfragen (Host)

struct RequestsCard: View {
    let requests: [JoinRequestRow]
    let accept: (JoinRequestRow) -> Void
    let decline: (JoinRequestRow) -> Void

    var body: some View {
        DetailCardChrome(icon: "person.badge.clock.fill", color: .iconRequests, title: "Anfragen") {
            ForEach(requests) { request in
                HStack(spacing: 10) {
                    AvatarView(
                        url: request.avatarURL,
                        color: request.avatarColor ?? "#C4C4C6",
                        initials: FullName.initials(first: request.firstname, last: request.lastname),
                        size: 32
                    )
                    Text(request.name).font(.subheadline)
                    Spacer()
                    // Kreuz und Haken statt Text: „Ablehnen“ und „Annehmen“ brachen in zwei Zeilen um.
                    Button { decline(request) } label: {
                        Image(systemName: "xmark").fontWeight(.semibold)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color(.label))
                    .accessibilityLabel("Ablehnen")
                    Button { accept(request) } label: {
                        Image(systemName: "checkmark").fontWeight(.semibold)

                            .foregroundStyle(Color.appOnPrimaryButton)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.appPrimaryButton)
                    .accessibilityLabel("Annehmen")
                }
                .controlSize(.regular)
                .buttonBorderShape(.circle)
            }
        }
    }
}

// MARK: Umfrage

struct PollCard: View {
    let poll: PollData
    let myUserID: UUID?
    let canVote: Bool
    let vote: (UUID) -> Void
    let showVotes: () -> Void
    @Environment(\.detailCardFill) private var cardFill

    var body: some View {
        let mine = poll.myOptions(myUserID)
        let voters = Set(poll.responses.filter { $0.optionID != nil }.map(\.userID)).count
        let total = poll.responses.filter { $0.optionID != nil }.count
        // Ergebnisse erst nach der eigenen Stimme, wie bei Instagram/WhatsApp; der Host sieht sie immer.
        let showResults = !mine.isEmpty || !canVote
        VStack(alignment: .leading, spacing: 0) {
            Label(poll.allowMultiple ? "Umfrage · Mehrere Antworten" : "Umfrage", systemImage: "chart.bar.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(poll.question)
                .font(.title3.weight(.bold))
                .foregroundStyle(Color(.label))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .padding(.bottom, 14)
            VStack(spacing: 8) {
                ForEach(poll.options) { option in
                    let count = poll.votes(for: option.optionID).count
                    PollOptionRow(
                        label: option.label,
                        isMine: mine.contains(option.optionID),
                        share: total == 0 ? 0 : Double(count) / Double(total),
                        count: count,
                        showResults: showResults,
                        multiple: poll.allowMultiple
                    ) { vote(option.optionID) }
                    .disabled(!canVote)
                }
            }
            Button(action: showVotes) {
                HStack(spacing: 4) {
                    Text(voters == 1 ? "1 Stimme" : "\(voters) Stimmen")
                    if showResults && voters > 0 {
                        Text("· Wer hat was gewählt")
                        Image(systemName: "chevron.right").font(.caption.weight(.bold))
                    } else if canVote {
                        Text("· Tippe, um abzustimmen")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!(showResults && voters > 0))
            .padding(.top, 14)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
        }
        .sensoryFeedback(.selection, trigger: mine)
    }
}

/// Eine Antwort als großer Knopf. Nach dem Abstimmen füllt sich der Knopf nach Anteil.
private struct PollOptionRow: View {
    let label: String
    let isMine: Bool
    let share: Double
    let count: Int
    let showResults: Bool
    let multiple: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isMine ? "checkmark.circle.fill" : (multiple ? "square" : "circle"))
                    .font(.system(size: 20))
                    .foregroundStyle(isMine ? Color(.label) : Color(.label).opacity(0.45))
                    .contentTransition(.symbolEffect(.replace))
                Text(label)
                    .font(.body.weight(isMine ? .semibold : .regular))
                    .foregroundStyle(Color(.label))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if showResults {
                    Text("\(Int((share * 100).rounded())) %")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isMine ? Color(.label) : .secondary)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(alignment: .leading) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Color(.label).opacity(0.08)
                        if showResults {
                            Color(.label).opacity(isMine ? 0.24 : 0.12)
                                .frame(width: max(0, geo.size.width * share))
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(.label).opacity(isMine ? 0.6 : 0.14), lineWidth: isMine ? 1.5 : 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showResults ? "\(label), \(count) Stimmen" : label)
        .accessibilityAddTraits(isMine ? .isSelected : [])
    }
}

struct VotesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let poll: PollData

    var body: some View {
        NavigationStack {
            List {
                ForEach(poll.options) { option in
                    let votes = poll.votes(for: option.optionID)
                    Section {
                        if votes.isEmpty {
                            Text("Noch keine Votes").foregroundStyle(.secondary)
                        }
                        ForEach(votes, id: \.userID) { vote in
                            PersonRow(name: vote.name, avatarURL: vote.avatarURL, avatarColor: vote.avatarColor,
                                      first: vote.firstname, last: vote.lastname)
                        }
                    } header: {
                        HStack {
                            Text(option.label)
                            Spacer()
                            Text(votes.count == 1 ? "1 Vote" : "\(votes.count) Votes")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .navigationTitle(poll.question)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
            }
        }
    }
}

// MARK: Gästeliste

struct GuestListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let partyID: UUID
    let maxGuests: Int?
    let isHost: Bool
    var onChange: () -> Void = {}

    /// Nur im Simulator ohne Login (-uiPreviewGuests).
    var sample: [GuestRow]?
    @State private var guests: [GuestRow] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var blocking: GuestRow?
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        ProfileStack {
            List {
                Section {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        tile("Teilnehmer", count(.going))
                        if let maxGuests { tile("Max. Teilnehmer", "max. \(maxGuests)") }
                        tile("Vielleicht", count(.maybe))
                        tile("Abgesagt", count(.notGoing))
                        if count(.waitlisted) != "0" { tile("Warteliste", count(.waitlisted)) }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    if isLoading {
                        ProgressView()
                    } else if guests.isEmpty {
                        Text("Noch keine Gäste").foregroundStyle(.secondary)
                    }
                    ForEach(guests) { guest in
                        // Ein Tipp öffnet das Profil (Arthur 2026-12-07).
                        NavigationLink(value: ProfileRoute.user(guest.userID)) {
                        HStack {
                            PersonRow(name: guest.name, avatarURL: guest.avatarURL, avatarColor: guest.avatarColor,
                                      first: guest.firstname, last: guest.lastname)
                            Spacer()
                            // Die Wartenden kommen vom Server in ihrer Reihenfolge.
                            if guest.status == RSVPStatus.waitlisted.rawValue,
                               let place = guests.filter({ $0.status == guest.status }).firstIndex(where: { $0.userID == guest.userID }) {
                                Text("Nr. \(place + 1)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            Image(systemName: RSVPStatus(rawValue: guest.status)?.icon ?? "circle")
                                .foregroundStyle(.secondary)
                        }
                        }
                        .swipeActions {
                            if isHost {
                                Button("Entfernen", role: .destructive) { Task { await remove(guest) } }
                            }
                        }
                        // Blockieren per langem Druck, für alle außer einen selbst (Regel 1.2).
                        .contextMenu {
                            if guest.userID != profile.userID {
                                Button("Blockieren", systemImage: "hand.raised", role: .destructive) { blocking = guest }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .navigationTitle("Teilnehmer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
            }
        }
        .motion(value: isLoading)
        .task { await load() }
        .alert(blocking.map { "\($0.name) blockieren?" } ?? "", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
            Button("Abbrechen", role: .cancel) {}
            Button("Blockieren", role: .destructive) {
                if let guest = blocking { Task { await block(guest) } }
            }
        } message: {
            Text("Ihr seht gegenseitig keine Partys mehr, und eure Zusagen und Anfragen untereinander werden entfernt. Unter Profil, Einstellungen, Blockierte Personen kannst du das rückgängig machen.")
        }
        .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func block(_ guest: GuestRow) async {
        do {
            try await Participation.block(guest.userID)
            withAnimation { guests.removeAll { $0.userID == guest.userID } }
            onChange()
        } catch {
            errorMessage = "\(guest.name) konnte nicht blockiert werden."
        }
    }

    private func count(_ status: RSVPStatus) -> String {
        "\(guests.filter { $0.status == status.rawValue }.count)"
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func load() async {
        defer { isLoading = false }
        if let sample { guests = sample; return }
        guests = (try? await Participation.guestList(party: partyID)) ?? []
    }

    private func remove(_ guest: GuestRow) async {
        do {
            try await Participation.removeGuest(guest.userID, party: partyID)
            withAnimation { guests.removeAll { $0.userID == guest.userID } }
            onChange()
        } catch {
            errorMessage = "\(guest.name) konnte nicht entfernt werden."
        }
    }
}

struct PersonRow: View {
    let name: String
    let avatarURL: String?
    let avatarColor: String?
    let first: String?
    let last: String?

    var body: some View {
        HStack(spacing: 10) {
            AvatarView(url: avatarURL, color: avatarColor ?? "#C4C4C6",
                       initials: FullName.initials(first: first, last: last), size: 32)
            Text(name)
        }
    }
}
