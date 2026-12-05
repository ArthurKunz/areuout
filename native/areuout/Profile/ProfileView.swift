import PhotosUI
import Supabase
import SwiftUI

/// Profil-Tab (Native Redesign 5.4): Bild mit Stift, Name, eine Liste mit Sheets, darunter
/// die Reihen `Going` und `Deine Parties` wie im Parties-Tab (Figma, Arthur 2026-11-28).
struct ProfileView: View {
    enum Sheet: String, Identifiable {
        case name, password, blocked, account, legal, admin
        var id: String { rawValue }
    }

    @Environment(ProfileStore.self) private var profile
    @Environment(PartyFeed.self) private var feed
    var openExplore: () -> Void = {}
    /// Nach dem Erstellen: die neue Party zeigt die Tab-Leiste.
    var onCreated: (UUID) -> Void = { _ in }
    @State private var showCreate = false
    @State private var going: [PartySummary] = []
    @State private var hosting: [PartySummary] = []
    @State private var selected: OpenedParty?
    @Namespace private var zoom
    @State private var sheet: Sheet?
    @State private var photoItem: PhotosPickerItem?
    @State private var isUploading = false
    @State private var errorMessage: String?
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system

    var body: some View {
        List {
            Section {
                header
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Section {
                row("Name", sheet: .name)
                if profile.hasPassword {
                    row("Password", sheet: .password)
                }
                appearanceRow
                row("Blockierte Personen", sheet: .blocked)
                row("Account verwalten", sheet: .account)
                row("Rechtliches", sheet: .legal)
                if profile.isAdmin {
                    row("Neue Events", sheet: .admin)
                }
            }

            Section {
                GoingRow(parties: going, open: { selected = OpenedParty(party: $0, row: "Going") }, explore: openExplore)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Section {
                HostingRow(title: "Deine Parties", parties: hosting, open: { selected = OpenedParty(party: $0, row: "Deine Parties") }, create: { showCreate = true })
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .environment(\.zoomNamespace, zoom)
        .createPartySheet(isPresented: $showCreate, from: ZoomSource.createCard, in: zoom, onCreated: onCreated)
        .motion(value: going.map(\.id) + hosting.map(\.id))
        .task(id: feed.version) { await loadParties() }
        .sheet(item: $selected) { opened in
            PartyDetailView(partyID: opened.party.id) { feed.changed() }
                .zoomDestination(opened.id, in: zoom)
        }
        // Jede Zeile öffnet ihr Sheet aus sich heraus (Herkunft).
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .name: NameSheet()
                case .password: PasswordSheet()
                case .blocked: BlockedSheet()
                case .account: AccountSheet()
                case .legal: LegalSheet()
                case .admin: AdminView()
                }
            }
            .withoutTabBarClearance()
            .zoomDestination(sheet, in: zoom)
        }
        // Über die Mitteilung des Agents kann das vor dem Profil ankommen, darum auch isAdmin beobachten.
        .onChange(of: profile.showAdmin, initial: true) { openAdminIfAsked() }
        .onChange(of: profile.isAdmin) { openAdminIfAsked() }
        .onChange(of: photoItem) { _, item in
            Task { await changePicture(item) }
        }
        .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                AvatarView(
                    url: profile.profile?.avatarURL,
                    color: profile.profile?.avatarColor ?? "#C4C4C6",
                    initials: profile.initials,
                    size: 160
                )
                .overlay {
                    if isUploading { ProgressView().controlSize(.large) }
                }

                PhotosPicker(selection: $photoItem, matching: .images) {
                    // Color(.label) statt .primary: .primary nimmt in Knöpfen die Akzentfarbe an.
                    // Feste Größe: das Symbol muss in den 44-pt-Kreis passen, auch bei großer Schrift.
                    Image(systemName: "pencil")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color(.label))
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.tint(Color.appGlassTint).interactive(), in: Circle())
                }
                .accessibilityLabel("Profilbild ändern")
                .disabled(isUploading)
            }

            Text(profile.fullName)
                .font(.title.bold())
                .foregroundStyle(Color(.label))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 32)
        .padding(.bottom, 8)
    }

    /// Wie in Apples Einstellungen: Wert rechts, Antippen öffnet das Menü direkt an der Zeile.
    private var appearanceRow: some View {
        Picker(selection: $appearance) {
            ForEach(Appearance.allCases) { option in
                Label(option.title, systemImage: option.icon).tag(option)
            }
        } label: {
            Text("Darstellung").foregroundStyle(Color(.label))
        }
        .pickerStyle(.menu)
        .tint(Color(.secondaryLabel))
    }

    private func row(_ title: String, sheet target: Sheet) -> some View {
        Button {
            sheet = target
        } label: {
            HStack {
                Text(title).foregroundStyle(Color(.label))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(.label))
            }
        }
        .zoomSource(target, in: zoom, cornerRadius: 12)
    }

    /// Dieselben Listen wie im Parties-Tab. Schlägt das Laden fehl, bleiben die Reihen bei
    /// ihren Platzhaltern; der Parties-Tab zeigt den Fehler.
    private func loadParties() async {
        async let mine: [PartySummary] = supabase.rpc("get_my_parties").execute().value
        async let hosted: [PartySummary] = supabase.rpc("get_hosting_parties").execute().value
        if let (mine, hosted) = try? await (mine, hosted) {
            going = mine.filter { $0.myStatus != "not_going" }
            hosting = hosted
        }
    }

    private func openAdminIfAsked() {
        if profile.showAdmin, profile.isAdmin {
            sheet = .admin
            profile.showAdmin = false
        }
    }

    private func changePicture(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        defer { photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            errorMessage = "Dieses Bild konnte nicht geladen werden. Versuch es mit einem anderen."
            return
        }
        isUploading = true
        defer { isUploading = false }
        do {
            try await profile.updatePicture(image)
        } catch {
            errorMessage = AuthService.message(for: error)
        }
    }
}
