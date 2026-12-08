import SwiftUI

/// News (Arthur 2026-12-07): Freundschaftsanfragen und Beitrittsanfragen an die eigenen Partys,
/// annehmen oder ablehnen wie bei Instagram. Änderungen an Partys kommen später dazu.
struct NewsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(PartyFeed.self) private var feed
    @State private var friendRequests: [PersonSummary] = []
    @State private var joinRequests: [HostJoinRequest] = []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var busy: Set<String> = []
    @State private var openedParty: UUID?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if !friendRequests.isEmpty {
                    Section("Freundschaftsanfragen") {
                        ForEach(friendRequests) { person in
                            HStack(spacing: 8) {
                                NavigationLink { UserProfileView(userID: person.userID) } label: {
                                    PersonListRow(person: person)
                                }
                                // Kein Pfeil neben Kreuz und Haken (Arthur 2026-12-08), wie bei den Beitrittsanfragen.
                                .navigationLinkIndicatorVisibility(.hidden)
                                decisionButtons(id: person.userID.uuidString,
                                                accept: { Task { await answer(person, accept: true) } },
                                                decline: { Task { await answer(person, accept: false) } })
                            }
                        }
                    }
                }
                if !joinRequests.isEmpty {
                    Section("Beitrittsanfragen") {
                        ForEach(joinRequests) { request in
                            HStack(spacing: 8) {
                                Button { openedParty = request.eventID } label: {
                                    HStack(spacing: 12) {
                                        AvatarView(
                                            url: request.avatarURL,
                                            color: request.avatarColor ?? "#C4C4C6",
                                            initials: FullName.initials(first: request.firstname, last: request.lastname),
                                            size: 40
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(request.name).foregroundStyle(Color(.label))
                                            Text(request.eventTitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                decisionButtons(id: request.id,
                                                accept: { Task { await answer(request, accept: true) } },
                                                decline: { Task { await answer(request, accept: false) } })
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .overlay {
                if isLoading && friendRequests.isEmpty && joinRequests.isEmpty {
                    ProgressView()
                } else if loadFailed {
                    ContentUnavailableView {
                        Label("Nicht geladen", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text("Deine News konnten nicht geladen werden.")
                    } actions: {
                        Button("Nochmal versuchen") { Task { await load() } }
                    }
                } else if friendRequests.isEmpty && joinRequests.isEmpty {
                    ContentUnavailableView(
                        "Keine News",
                        systemImage: "bell",
                        description: Text("Hier landen Freundschaftsanfragen und Anfragen für deine Partys.")
                    )
                }
            }
            .navigationTitle("News")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
            }
            .profileRoutes()
            .refreshable { await load() }
        }
        .motion(value: friendRequests.map(\.userID))
        .motion(value: joinRequests.map(\.id))
        .task(id: feed.version) { await load() }
        .fullScreenCover(item: $openedParty) { id in
            PartyDetailView(partyID: id) { feed.changed() }
        }
        .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// Kreuz und Haken wie die Anfragen-Karte im Party-Detail.
    private func decisionButtons(id: String, accept: @escaping () -> Void, decline: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Button(action: decline) {
                Image(systemName: "xmark").fontWeight(.semibold)
            }
            .buttonStyle(.bordered)
            .tint(Color(.label))
            .accessibilityLabel("Ablehnen")
            Button(action: accept) {
                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.appOnPrimaryButton)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.appPrimaryButton)
            .accessibilityLabel("Annehmen")
        }
        .controlSize(.regular)
        .buttonBorderShape(.circle)
        .disabled(busy.contains(id))
    }

    private func load() async {
        defer { isLoading = false }
        do {
            async let friends = Friends.requests()
            async let joins = Friends.joinRequests()
            (friendRequests, joinRequests) = try await (friends, joins)
            loadFailed = false
        } catch {
            if friendRequests.isEmpty && joinRequests.isEmpty { loadFailed = true }
        }
    }

    private func answer(_ person: PersonSummary, accept: Bool) async {
        let key = person.userID.uuidString
        busy.insert(key)
        defer { busy.remove(key) }
        do {
            if accept {
                try await Friends.accept(person.userID)
            } else {
                try await Friends.remove(person.userID)
            }
            friendRequests.removeAll { $0.userID == person.userID }
            feed.changed()
        } catch {
            errorMessage = accept ? "Die Anfrage konnte nicht angenommen werden." : "Die Anfrage konnte nicht abgelehnt werden."
        }
    }

    private func answer(_ request: HostJoinRequest, accept: Bool) async {
        busy.insert(request.id)
        defer { busy.remove(request.id) }
        do {
            if accept {
                try await Participation.accept(request.userID, party: request.eventID)
            } else {
                try await Participation.decline(request.userID, party: request.eventID)
            }
            joinRequests.removeAll { $0.id == request.id }
            feed.changed()
        } catch {
            errorMessage = accept ? "Die Anfrage konnte nicht angenommen werden. Ist die Party voll?" : "Die Anfrage konnte nicht abgelehnt werden."
        }
    }
}
