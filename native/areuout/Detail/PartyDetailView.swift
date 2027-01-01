import MapKit
import SwiftUI

/// Party-Detail (Native Redesign 5.5): Foto oben mit Glas-Knöpfen, darunter Titel, Host und
/// die Karten. Rolle (Host, Gast, fremd) bestimmt das ⋯-Menü.
struct PartyDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(ProfileStore.self) private var profile
    /// Fehlt in den Simulator-Vorschauen.
    @Environment(AuthModel.self) private var auth: AuthModel?

    /// Wird nach Löschen oder Antwort-Löschen gerufen, damit Karte und Listen neu laden.
    var onChange: () -> Void = {}

    @State private var model: PartyDetailModel
    @State private var askDelete = false
    @State private var askReset = false
    @State private var askReport = false
    @State private var showNewLink = false
    @State private var showStory = false
    @State private var notice: (title: String, message: String)?
    @State private var errorMessage: String?
    @State private var askCalendar = false
    @State private var showBringFriends = false
    @State private var calendarDenied = false
    @State private var askBlockHost = false
    @State private var askWithdraw = false
    @State private var isBusy = false
    @State private var isAnswering = false
    @State private var showGuests = false
    @State private var showFriends = false
    @State private var showChat = false
    @State private var votesFor: PollData?
    @State private var editDraft: PartyDraft?
    /// Gemerkt (Stern neben Teilnehmen). Nil, bis es geladen ist.
    @State private var isSaved: Bool?
    /// Farbe des gerade gezeigten Bildes im Karussell; nil = Titelbild.
    @State private var pageTint: Color?
    @State private var askTicket = false
    @State private var shownProfile: UUID?
    @State private var hero = PartyHero()
    @Namespace private var zoom

    init(partyID: UUID, onChange: @escaping () -> Void = {}) {
        _model = State(initialValue: PartyDetailModel(partyID: partyID))
        self.onChange = onChange
    }

    init(model: PartyDetailModel) {
        _model = State(initialValue: model)
    }

    private static let heroHeight: CGFloat = 460

    /// Hintergrund der Seite: die Farbe aus dem Bild, bis sie da ist das normale Schwarz/Grau.
    private var pageColor: Color { pageTint ?? hero.color ?? Color.appBackground }

    /// So weit liegen Titel und Angaben auf dem Bild. Öffentliche Partys und Partys mit mehreren
    /// Bildern lassen mehr vom Bild frei, damit es mit Punkten, Titel, Datum und Ort nicht
    /// zugedeckt wird (Arthur 2026-12-18).
    private var titleOverlap: CGFloat {
        guard let detail = model.detail else { return 200 }
        return detail.isPublic || detail.allImageURLs.count > 1 ? 120 : 200
    }

    private var role: PartyDetailModel.Role { model.role(for: profile.userID, isAdmin: profile.isAdmin) }

    private var shareURL: URL? {
        // Partys des Agents sind öffentlich und haben keinen Einladungslink zum Weitergeben.
        role == .host && !model.isAgentEvent ? model.inviteURL : DeepLinkRouter.guestURL(for: model.partyID)
    }

    /// Über den Host-Link geöffnet: noch keine Antwort, aber schon Zugang zur privaten Party.
    /// Dann gibt es die drei Antworten statt `Anfragen` (App Redesign 4.3).
    private var hasInviteAccess: Bool {
        guard let detail = model.detail else { return false }
        return role == .stranger && !detail.isPublic && detail.isExact && !model.isRequested
    }

    // In Teile zerlegt: als eine Kette schafft der Compiler im Release-Build die Typprüfung
    // nicht rechtzeitig (Archiv 2.1, 2026-12-12).
    var body: some View {
        moreDialogs(dialogs(page))
    }

    private var page: some View {
        Group {
            if let detail = model.detail {
                content(detail)
                    .transition(.reveal)
            } else if model.isGone {
                ContentUnavailableView(
                    "Diese Party gibt es nicht mehr",
                    systemImage: "party.popper",
                    description: Text("Sie wurde abgesagt oder gelöscht.")
                )
            } else if model.loadFailed {
                LoadFailedView(message: "Diese Party konnte nicht geladen werden.") {
                    await model.load(userID: profile.userID, isAdmin: profile.isAdmin)
                    fulfilWish()
                }
            } else {
                PageLoader()
            }
        }
        // Laden → Inhalt oder Fehler: weich überblenden statt springen.
        .motion(.smooth(duration: 0.45), value: model.detail == nil)
        .motion(value: model.loadFailed)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Volle Seite statt Sheet (Arthur 2026-12-08): auch beim Laden und bei Fehlern ein Weg zurück.
        .overlay(alignment: .topLeading) {
            if model.detail == nil {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color(.label))
                        .frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Schließen")
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .background(Color.appBackground)
        // Aus Parties oder Profil geöffnet: kein Platz für die Tab-Leiste unter den Karten.
        .withoutTabBarClearance()
        // Laden → Party blendet über; eine neue Antwort lässt Hinweis, Position und Karten
        // gleiten, mit einem leichten Tick wie bei Apples Segmenten.
        .motion(value: model.detail == nil)
        .motion(.snappy, value: model.myStatus)
        .motion(.snappy, value: model.waitlistPosition)
        .motion(value: model.requests.map(\.userID))
        .sensoryFeedback(.selection, trigger: model.myStatus)
        // Neu laden, sobald das eigene Profil da ist: über eine Mitteilung startet die Party,
        // bevor die App weiß, wer eingeloggt ist, und ohne das fehlen Host-Teile wie `Anfragen`.
        .task(id: "\(profile.userID?.uuidString ?? "")\(profile.isAdmin)") {
            await model.load(userID: profile.userID, isAdmin: profile.isAdmin)
            fulfilWish()
        }
        .task { isSaved = await loadIsSaved() }
        .onChange(of: model.needsLogin) { _, needsLogin in
            if needsLogin { auth?.askLogin(for: .party(model.partyID)) }
        }
        .profileSheet(user: $shownProfile)
        .task(id: model.partyID) { await FriendsGoing.shared.refresh(model.partyID) }
        .sheet(isPresented: $showFriends) {
            FriendsGoingSheet(friends: FriendsGoing.shared.friends(at: model.partyID))
                .zoomDestination("Freunde", in: zoom)
        }
        // Und jedes Mal, wenn die App wieder nach vorne kommt (etwa über eine neue Mitteilung).
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await model.load(userID: profile.userID, isAdmin: profile.isAdmin)
                    fulfilWish()
                }
            }
        }
    }

    private func dialogs(_ base: some View) -> some View {
        base
        // Alerts statt confirmationDialog: iOS 26 zeigt im Dialog keinen Abbrechen-Knopf,
        // im Alert steht er grau neben oder unter dem roten (Arthur, 2026-11-22).
        .alert("Möchtest du die Party wirklich löschen?", isPresented: $askDelete) {
            Button("Löschen", role: .destructive) { Task { await deleteTapped() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            if role == .host && model.isAgentEvent {
                Text("Die Party verschwindet für alle. Wer dabei ist, bekommt eine Mitteilung.")
            }
        }
        .alert("Möchtest du den Link wirklich resetten?", isPresented: $askReset) {
            Button("Link resetten", role: .destructive) { Task { await resetLink() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der alte Link funktioniert danach nicht mehr. Wer ihn schon hat, kommt nicht mehr rein.")
        }
        .alert("Weshalb meldest du die Party?", isPresented: $askReport) {
            ForEach(reportReasons, id: \.self) { reason in
                Button(reason.label, role: .destructive) { Task { await report(reason) } }
            }
            Button("Abbrechen", role: .cancel) {}
        }
        // Sheets wachsen aus dem, was sie öffnet: ⋯-Knopf, Teilnehmer-Karte, Umfrage.
        .sheet(isPresented: $showNewLink) {
            NewLinkSheet(url: model.inviteURL).zoomDestination("menu", in: zoom)
        }
        .sheet(isPresented: $showStory) {
            if let detail = model.detail, detail.isPublic {
                StoryShareSheet(detail: detail, hero: hero, url: DeepLinkRouter.guestURL(for: model.partyID))
            }
        }
        .sheet(isPresented: $showBringFriends, onDismiss: { PushManager.shared.ask() }) {
            if let detail = model.detail {
                BringFriendsSheet(detail: detail, url: DeepLinkRouter.guestURL(for: model.partyID)) { Task { await addToCalendar() } }
            }
        }
        .sheet(isPresented: $showGuests) {
            GuestListSheet(partyID: model.partyID, maxGuests: model.detail?.maxGuests, isHost: role == .host) {
                Task { await reload() }
            }
            .zoomDestination("Teilnehmer", in: zoom)
        }
        // Der Chat ist ein eigenes Fenster über dem Detail (Chat Plan 2a) und wächst aus seiner Karte.
        // Nach einem Tipp auf `Neue Nachricht im Chat` gleich in den Chat.
        .onChange(of: model.chat?.canChat, initial: true) { openChatIfAsked() }
        .onChange(of: DeepLinkRouter.shared.chatToOpen) { openChatIfAsked() }
        .fullScreenCover(isPresented: $showChat, onDismiss: { Task { await model.loadChat() } }) {
            chatView.zoomDestination("Chat", in: zoom)
        }
        .sheet(item: $votesFor) { poll in VotesSheet(poll: poll).zoomDestination(poll.poolID, in: zoom) }
        .fullScreenCover(item: $editDraft) { draft in
            PartyFormView(mode: .edit(partyID: model.partyID), draft: draft) { _ in
                Task { await reload() }
            }
            .zoomDestination("menu", in: zoom)
        }

    }

    private func moreDialogs(_ base: some View) -> some View {
        base
        .alert("\(hostName) blockieren?", isPresented: $askBlockHost) {
            Button("Abbrechen", role: .cancel) {}
            Button("Blockieren", role: .destructive) { Task { await blockHost() } }
        } message: {
            Text("Ihr seht gegenseitig keine Partys mehr, und eure Zusagen und Anfragen untereinander werden entfernt. Unter Profil, Einstellungen, Blockierte Personen kannst du das rückgängig machen.")
        }
        // App 2.1: nach dem Zusagen einmal pro Party anbieten, sie in den Kalender zu tragen.
        .alert("Anfrage zurückziehen?", isPresented: $askWithdraw) {
            Button("Abbrechen", role: .cancel) {}
            Button("Zurückziehen", role: .destructive) { Task { await withdrawRequest() } }
        } message: {
            Text("Der Host sieht deine Anfrage dann nicht mehr.")
        }
        .alert("Hast du ein Ticket geholt?", isPresented: $askTicket) {
            Button("Nein", role: .cancel) {}
            Button("Ja") { Task { await answer(.going, offersCalendar: false) } }
        } message: {
            Text("Bei „Ja“ steht die Party bei deinen Zusagen, und deine Freunde sehen, dass du hingehst.")
        }
        .alert("Zum Kalender hinzufügen?", isPresented: $askCalendar) {
            Button("Nein", role: .cancel) {}
            Button("Hinzufügen") { Task { await addToCalendar() } }
        } message: {
            Text("Titel, Uhrzeit und Ort der Party kommen in deinen Kalender.")
        }
        // iOS fragt nur einmal. Wurde schon abgelehnt, geht es nur noch über die Einstellungen.
        .alert("Kalender erlauben", isPresented: $calendarDenied) {
            Button("Abbrechen", role: .cancel) {}
            Button("Einstellungen öffnen") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        } message: {
            Text("Du hast areuout den Kalender bisher nicht erlaubt. Tippe auf Einstellungen öffnen und schalte Kalender ein.")
        }
        .alert(notice?.title ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("Fertig") {}
        } message: {
            Text(notice?.message ?? "")
        }
        .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Inhalt

    /// Wer noch nicht geantwortet hat, sieht unten Teilnehmen, Anfragen, Warten oder voll.
    /// Nur noch private Partys; öffentliche haben die Leiste mit Tickets und „Ich bin dabei“.
    private var showsJoinBar: Bool { role == .stranger && !isPublicGuest && !hasInviteAccess && !model.isCancelled }

    /// Öffentliche Party, zu der man hingehen kann. Auch der Admin bei Partys von areuout:
    /// er verwaltet sie, ist aber nicht ihr Gastgeber.
    private var isPublicGuest: Bool { model.detail?.isPublic == true && (role != .host || model.isAgentEvent) }

    private var ticketURL: URL? { model.detail?.ticketURL.flatMap { URL(string: $0) } }

    private func content(_ detail: PartyDetail) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                // Bild oben, unten Blur und dann die Farbe des Bildes (wie Apple Invites,
                // Arthur 2026-12-08). Federt die Seite oben nach, wächst das Bild mit.
                heroPictures(detail)
                    .visualEffect { content, proxy in
                        let pull = max(0, proxy.frame(in: .scrollView).minY)
                        return content.scaleEffect(1 + pull / Self.heroHeight, anchor: .bottom)
                    }

                // Titel und Host liegen schon auf dem verschwommenen Teil des Bildes.
                VStack(spacing: 22) {
                    header(detail)
                    cards(detail)
                }
                .padding(.horizontal, 16)
                .padding(.top, -titleOverlap)
                // Mit Knopf unten: derselbe Abstand wie zwischen den Karten (Arthur 2026-12-05).
                .padding(.bottom, showsJoinBar || isPublicGuest ? 12 : 32)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(pageColor)
        .environment(\.detailCardFill, hero.color == nil ? Color.appSurface : Color.white.opacity(0.1))
        .environment(\.colorScheme, hero.color == nil ? colorScheme : .dark)
        .task(id: detail.imageURL) { await hero.load(detail.imageURL) }
        // Die Glas-Knöpfe wachsen wie Apples eigene Leisten nur bis zu einer Grenze mit.
        .overlay(alignment: .top) { topBar(detail).dynamicTypeSize(...DynamicTypeSize.xxLarge) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if isPublicGuest, !model.isCancelled {
                    PublicPartyBar(
                        hasTickets: ticketURL != nil,
                        status: model.myStatus,
                        isFull: model.isFull,
                        waitlistPosition: model.waitlistPosition,
                        isBusy: isAnswering,
                        openTickets: { if let url = ticketURL { TicketBrowser.open(url, onClose: askForTicket) } },
                        toggleGoing: { Task { await toggleGoing() } }
                    )
                } else if showsJoinBar {
                    JoinBar(
                        isRequested: model.isRequested,
                        isFull: model.isFull,
                        isBusy: isAnswering,
                        request: { Task { await requestToJoin() } },
                        withdraw: { askWithdraw = true },
                        isSaved: isSaved,
                        toggleSave: { Task { await toggleSave() } }
                    )
                }
            }
            // Wie der Inhalt: auf dunklem Partybild auch im hellen Modus ein heller Knopf.
            .environment(\.colorScheme, hero.color == nil ? colorScheme : .dark)
        }
        .disabled(isBusy)
    }

    @ViewBuilder
    private func heroPictures(_ detail: PartyDetail) -> some View {
        let urls = detail.allImageURLs
        if urls.count > 1 {
            PartyHeroCarousel(urls: urls, cover: hero.image, background: pageColor, height: Self.heroHeight, covered: titleOverlap) { page in
                Task {
                    let tint = page == 0 ? nil : await PartyHero.tint(of: urls[page])
                    withAnimation(.easeInOut(duration: 0.35)) { pageTint = tint }
                }
            }
        } else {
            PartyHeroImage(image: hero.image, background: pageColor, height: Self.heroHeight)
        }
    }

    /// Merken und Teilen bei öffentlichen Partys, gebaut wie „Nachricht an alle“ und „Gäste
    /// einladen“ beim Gastgeber (Arthur 2026-12-18).
    private var publicActions: some View {
        HStack(spacing: 10) {
            if let isSaved {
                Button { Task { await toggleSave() } } label: {
                    GlassActionLabel(icon: isSaved ? "star.fill" : "star", title: isSaved ? "Gemerkt" : "Merken")
                }
                .sensoryFeedback(.selection, trigger: isSaved)
                .accessibilityLabel(isSaved ? "Gemerkt, nicht mehr merken" : "Merken")
            }
            if let url = shareURL {
                Menu {
                    ShareLink(item: url, message: model.detail.map { PartyShare.message($0, isHost: false) }) {
                        Label("Link teilen", systemImage: "link")
                    }
                    .countsShare()
                    if !model.isCancelled { storyButton }
                } label: {
                    GlassActionLabel(icon: "square.and.arrow.up", title: "Teilen")
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func topBar(_ detail: PartyDetail) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: Circle())
            .accessibilityLabel("Schließen")

            Spacer()

            HStack(spacing: 0) {
                // Bei öffentlichen Partys steht der Kalender im ⋯-Menü.
                if role != .stranger, !isPublicGuest, !model.isCancelled {
                    Button { Task { await addToCalendar() } } label: {
                        barIcon("calendar.badge.plus", width: 23, height: 20)
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Zum Kalender hinzufügen")
                }
                // Bearbeiten als Stift zwischen Kalender und Mehr (Arthur 2026-12-08).
                if role == .host {
                    Button {
                        let draft = PartyDraft.from(detail, polls: model.polls)
                        draft.isListed = model.isAgentEvent
                        draft.whatsAppURL = model.whatsAppURL?.absoluteString
                        draft.whatsAppKnown = model.whatsAppKnown
                        editDraft = draft
                    } label: {
                        barIcon("pencil", width: 18, height: 18)
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Bearbeiten")
                }
                // Der Host lädt über `Gäste einladen` ein, alle anderen teilen hier den Gast-Link.
                if role != .host, !isPublicGuest, let url = shareURL {
                    ShareLink(item: url) {
                        barIcon("square.and.arrow.up", width: 17, height: 21)
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Teilen")
                }
                Menu {
                    menuItems
                } label: {
                    barIcon("ellipsis", width: 19, height: 5)
                }
                .menuIndicator(.hidden)
                // Ohne feste Breite war das Menü breiter als die anderen Knöpfe (Arthur 2026-12-08).
                .frame(width: 44, height: 44)
                .accessibilityLabel("Mehr")
            }
            .fixedSize()
            .font(.system(size: 17, weight: .semibold))
            .padding(.horizontal, 4)
            .glassEffect(.regular.interactive(), in: Capsule())
            .zoomSource("menu", in: zoom, cornerRadius: 22)
        }
        .foregroundStyle(Color(.label))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// SF Symbols haben unterschiedliche Ränder; skaliert auf feste Größen stehen sie optisch auf einer Höhe.
    private func barIcon(_ name: String, width: CGFloat, height: CGFloat) -> some View {
        Image(systemName: name)
            .resizable()
            .scaledToFit()
            .fontWeight(.semibold)
            .frame(width: width, height: height)
            .frame(width: 44, height: 44)
    }

    @ViewBuilder
    private var menuItems: some View {
        if isPublicGuest, !model.isCancelled {
            Button("Zum Kalender hinzufügen", systemImage: "calendar.badge.plus") { Task { await addToCalendar() } }
        }
        switch role {
        case .host:
            if !isPublicGuest, !model.isCancelled, model.detail?.isPublic == true { storyButton }
            if !model.isAgentEvent {
                Button("Link-reset", systemImage: "link") { askReset = true }
            }
            Button("Party löschen", systemImage: "trash", role: .destructive) { askDelete = true }
        case .guest:
            Button("Party melden", systemImage: "exclamationmark.bubble") { askReport = true }
            blockHostButton
            // Bei öffentlichen Partys nimmt der Knopf unten die Zusage zurück.
            if !isPublicGuest {
                Button("Party löschen", systemImage: "trash", role: .destructive) { askDelete = true }
            }
        case .stranger:
            Button("Party melden", systemImage: "exclamationmark.bubble") { askReport = true }
            blockHostButton
        }
    }

    private var storyButton: some View {
        Button("Bild für die Story", systemImage: "photo") { showStory = true }
    }

    /// Nicht bei Agent-Partys: deren Host ist das Systemkonto areuout.
    @ViewBuilder
    private var blockHostButton: some View {
        if !model.isAgentEvent {
            Button("Host blockieren", systemImage: "hand.raised", role: .destructive) { askBlockHost = true }
        }
    }

    private var hostName: String {
        guard let detail = model.detail else { return "Host" }
        let name = [detail.hostFirstname, detail.hostLastname].compactMap { $0 }.joined(separator: " ")
        return name.isEmpty ? "Host" : name
    }

    private func blockHost() async {
        guard let host = model.detail?.hostID else { return }
        do {
            try await Participation.block(host)
            onChange()
            dismiss()
        } catch {
            errorMessage = "\(hostName) konnte nicht blockiert werden."
        }
    }

    // MARK: Kopf

    /// Freunde, Art der Party, Titel, Datum und Ort, auf dem verschwommenen Teil des Bildes.
    private func header(_ detail: PartyDetail) -> some View {
        let friends = FriendsGoing.shared.friends(at: model.partyID)
        return VStack(spacing: 0) {
            Label(eyebrow(detail), systemImage: role == .host && !isPublicGuest ? "crown.fill" : detail.isPublic ? "globe" : "lock.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(detail.title)
                .font(.system(size: 38, weight: .heavy))
                .tracking(-0.8)
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(0.25), radius: 20)
                .padding(.top, 6)
                .padding(.bottom, 10)
            Text(PartyFormat.headline(detail))
                .font(.body.weight(.semibold))
            if let place = placeLine(detail) {
                Text(place)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            // Freunde stehen in der Gäste-Karte. Gibt es die nicht (öffentlich, kein Host),
            // eine kleine Zeile unter dem Ort (Arthur 2026-12-08: oben war es zu viel).
            if !friends.isEmpty, !showsGuestsCard(detail) {
                Button { showFriends = true } label: {
                    HStack(spacing: 8) {
                        FriendsRow(friends: friends, maxShown: 3, size: 22, ring: pageColor)
                        Text(Self.friendsSentence(friends, goes: detail.isPublic))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
            if model.isCancelled || model.agent?.cancelledAt != nil {
                Label("Abgesagt", systemImage: "xmark.circle.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.appDestructive, in: Capsule())
                    .padding(.top, 10)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    /// `Privat · Geburtstag`, beim Host `Du bist Gastgeber · Privat`.
    private func eyebrow(_ detail: PartyDetail) -> String {
        let access = detail.isPublic ? "Öffentlich" : "Privat"
        if role == .host, !isPublicGuest { return "Du bist Gastgeber · \(access)" }
        let kind = PartyFormat.category(detail.category, other: detail.categoryOther)
        return [detail.isPublic ? "Öffentliche Party" : "Private Party", kind].compactMap { $0 }.joined(separator: " · ")
    }

    private func showsGuestsCard(_ detail: PartyDetail) -> Bool {
        role == .host || !detail.isPublic
    }

    private func placeLine(_ detail: PartyDetail) -> String? {
        if detail.isExact, let location = detail.location { return location.replacing(", Germany", with: "") }
        return detail.lat == nil ? nil : "Adresse nach Zusage"
    }

    /// `Lena ist dabei`, `Lena und Mia sind dabei`, `Lena, Mia und 3 weitere Freunde sind dabei`.
    /// Öffentlich (`goes`) `Lena geht hin`: die eigene Angabe der Freunde, nichts Geprüftes.
    static func friendsSentence(_ friends: [PersonSummary], goes: Bool) -> String {
        let one = goes ? "geht hin" : "ist dabei"
        let many = goes ? "gehen hin" : "sind dabei"
        let names = friends.map { $0.firstname ?? $0.name }
        switch names.count {
        case 1: return "\(names[0]) \(one)"
        case 2: return "\(names[0]) und \(names[1]) \(many)"
        default:
            let rest = names.count - 2
            return "\(names[0]), \(names[1]) und \(rest) weitere \(rest == 1 ? "Freund" : "Freunde") \(many)"
        }
    }

    // MARK: Karten

    /// Reihenfolge nach Wichtigkeit (Mockup 2026-12-08): Antwort, Anfragen, Gastgeber, Fakten,
    /// Gäste, Chat, Ort, Umfragen, Mehr.
    private func cards(_ detail: PartyDetail) -> some View {
        let canTakePart = role != .stranger && !model.isCancelled
        return VStack(spacing: 12) {
            if isPublicGuest {
                publicActions.padding(.bottom, 8)
            } else if role == .host, !model.isCancelled {
                HStack(spacing: 10) {
                    if let chat = model.chat, chat.canChat {
                        Button { showChat = true } label: {
                            GlassActionLabel(icon: "megaphone.fill", title: "Nachricht an alle")
                        }
                        .buttonStyle(.plain)
                    }
                    if let url = shareURL {
                        ShareLink(item: url, message: PartyShare.message(detail, isHost: true)) {
                            GlassActionLabel(icon: "person.crop.circle.badge.plus", title: "Gäste einladen", pink: true)
                        }
                        .countsShare()
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 8)
            } else if role == .guest || hasInviteAccess, !model.isCancelled {
                RSVPButtons(status: model.myStatus, isFull: model.isFull, waitlistPosition: model.waitlistPosition) { status in
                    Task { await answer(status) }
                }
                .disabled(isAnswering)
                .padding(.bottom, 8)
            }

            if role == .host, !model.requests.isEmpty {
                RequestsCard(
                    requests: model.requests,
                    accept: { request in Task { await decide(request, accept: true) } },
                    decline: { request in Task { await decide(request, accept: false) } }
                )
            }

            hostCard(detail)

            if showsPricesCard(detail) {
                PricesCard(prices: prices(detail), note: detail.priceNote)
            }
            if let schedule = detail.schedule, !schedule.isEmpty {
                ScheduleCard(items: schedule)
            }

            let facts = factTiles(detail)
            if !facts.isEmpty {
                VStack(spacing: 12) {
                    ForEach(Array(stride(from: 0, to: facts.count, by: 2)), id: \.self) { start in
                        HStack(spacing: 12) {
                            ForEach(facts[start..<min(start + 2, facts.count)], id: \.title) { fact in
                                FactTile(icon: fact.icon, title: fact.title, value: fact.value)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            // Bei öffentlichen Partys gibt es die Gäste nur für den Host. Bei privaten sehen sie
            // alle; Fremde ohne Link zur Liste (Arthur, 2026-11-28; der Server prüft die Namen
            // selbst: private.may_see_guest_list).
            if showsGuestsCard(detail) {
                GuestsCard(
                    going: model.counts?.goingCount ?? model.agent?.goingCount ?? 0,
                    friends: FriendsGoing.shared.friends(at: model.partyID),
                    counts: [
                        (model.counts?.maybeCount ?? 0, "vielleicht"),
                        (model.counts?.waitlistCount ?? 0, "auf der Warteliste"),
                        (detail.maxGuests ?? 0, "Plätze"),
                    ],
                    // Namen gibt der Server bei Partys von areuout niemandem, auch nicht dem Admin.
                    open: role == .stranger || model.isAgentEvent ? nil : { showGuests = true }
                )
            }

            if let chat = model.chat, chat.canChat {
                ChatPreviewCard(chat: chat) { showChat = true }
            }
            if let group = model.whatsAppURL {
                WhatsAppCard { openURL(group) }
            }

            placeCard(detail)

            // Umfragen: sichtbar, wem der Server sie gibt, nutzbar nur mit Antwort. Fragen gibt es
            // in der nativen App nicht mehr (entschieden 2026-11-20).
            ForEach(model.polls.filter { !$0.isQuestion }) { poll in
                PollCard(poll: poll, myUserID: profile.userID, canVote: canTakePart && role != .host,
                         vote: { option in Task { await vote(option, in: poll) } },
                         showVotes: { votesFor = poll })
                    .zoomSource(poll.poolID, in: zoom, cornerRadius: 22)
            }

            let more = infoRows(detail)
            if !more.isEmpty {
                InfoListCard(rows: more)
            }
        }
    }

    /// Gastgeber mit seiner Beschreibung; bei Partys des Agents der Veranstalter.
    @ViewBuilder
    private func hostCard(_ detail: PartyDetail) -> some View {
        if model.isAgentEvent {
            // Host ist das Systemkonto areuout: das Symbol statt eines Initialen-Kreises.
            HostNoteCard(avatar: LogoAvatar(size: 44), title: "Entdeckt von areuout", note: detail.description, open: nil)
        } else {
            HostNoteCard(
                avatar: AvatarView(
                    url: detail.hostAvatarURL,
                    color: detail.hostAvatarColor ?? "#C4C4C6",
                    initials: FullName.initials(first: detail.hostFirstname, last: detail.hostLastname),
                    size: 44
                ),
                title: role == .host ? "Deine Nachricht an die Gäste" : "Gastgeber \(detail.hostName)",
                note: detail.description,
                open: role == .host ? nil : { shownProfile = detail.hostID }
            )
        }
    }

    private func prices(_ detail: PartyDetail) -> [(label: String, price: Double)] {
        [("Early Bird", detail.priceEarly), ("Normaler Preis", detail.price), ("Abendkasse", detail.priceDoor)]
            .compactMap { label, price in price.map { (label, $0) } }
    }

    /// Ab Early Bird, Abendkasse oder Hinweis; nur der normale Preis bleibt eine Kachel.
    private func showsPricesCard(_ detail: PartyDetail) -> Bool {
        detail.priceEarly != nil || detail.priceDoor != nil || detail.priceNote != nil
    }

    private func factTiles(_ detail: PartyDetail) -> [(icon: String, title: String, value: String)] {
        var facts: [(icon: String, title: String, value: String)] = []
        if let motto = detail.motto { facts.append(("lightbulb", "Motto", motto)) }
        if let dresscode = detail.dresscode { facts.append(("tshirt", "Dresscode", dresscode)) }
        if let genres = detail.genres, !genres.isEmpty { facts.append(("music.note", "Musik", genres.joined(separator: ", "))) }
        if let floors = detail.floors, !floors.isEmpty { facts.append(("square.stack.3d.up", "Floors", floors.joined(separator: ", "))) }
        if let price = detail.price, !showsPricesCard(detail) { facts.append(("ticket", "Eintritt", PartyFormat.price(price))) }
        if let minAge = detail.minAge { facts.append(("person.text.rectangle", "Einlass", "ab \(minAge)")) }
        return facts
    }

    @ViewBuilder
    private func placeCard(_ detail: PartyDetail) -> some View {
        let coordinate = detail.lat.flatMap { lat in detail.lng.map { CLLocationCoordinate2D(latitude: lat, longitude: $0) } }
        if detail.isExact, let location = detail.location {
            PlaceCard(
                title: location, subtitle: nil, coordinate: coordinate, isExact: true,
                route: coordinate == nil ? nil : { openRoute(detail) },
                showOnMap: coordinate.map { point in { showOnMap(detail.id, point) } }
            )
        } else if coordinate != nil {
            PlaceCard(
                title: "Ungefährer Ort",
                subtitle: "Die genaue Adresse siehst du, sobald du dabei bist.",
                coordinate: coordinate, isExact: false,
                showOnMap: coordinate.map { point in { showOnMap(detail.id, point) } }
            )
        }
    }

    /// Schließt die Seite und zeigt die Party in Explore.
    private func showOnMap(_ id: UUID, _ coordinate: CLLocationCoordinate2D) {
        dismiss()
        MapFocus.shared.show(id, at: coordinate)
    }

    private func infoRows(_ detail: PartyDetail) -> [InfoRow] {
        var rows: [InfoRow] = []
        if let category = PartyFormat.category(detail.category, other: detail.categoryOther) {
            rows.append(InfoRow(icon: "tag", title: "Kategorie", value: category))
        }
        // Öffentliche Gäste holen Tickets über den Knopf unten, alle anderen hier.
        if !isPublicGuest, let url = ticketURL {
            rows.append(InfoRow(icon: "ticket", title: "Tickets", value: url.host() ?? url.absoluteString,
                                action: { TicketBrowser.open(url, onClose: {}) }))
        }
        if let website = detail.websiteURL, let url = URL(string: website) {
            rows.append(InfoRow(icon: "globe", title: "Website", value: detail.websiteTitle ?? url.host() ?? website,
                                action: { openURL(url) }))
        }
        if let organizer = detail.organizerName ?? model.agent?.organizerName {
            rows.append(InfoRow(icon: "building.2", title: "Veranstalter", value: organizer))
        }
        return rows
    }

    @ViewBuilder
    private var chatView: some View {
        if let detail = model.detail {
            // Wie Apple: `13 Personen` unter dem Namen; die Zusagen plus der Host.
            let people = (model.counts?.goingCount ?? 0) + 1
            PartyChatView(
                model: chatModel,
                title: detail.title,
                subtitle: people == 1 ? "1 Person" : "\(people) Personen",
                imageURL: detail.imageURL,
                myUserID: chatUserID,
                isMuted: model.chat?.muted ?? false
            )
        }
    }

    private func openChatIfAsked() {
        guard DeepLinkRouter.shared.chatToOpen == model.partyID, model.chat?.canChat == true else { return }
        DeepLinkRouter.shared.chatToOpen = nil
        showChat = true
    }

    private var chatModel: PartyChatModel {
        #if DEBUG
        if model.isSample { return .sample() }
        #endif
        return PartyChatModel(partyID: model.partyID)
    }

    // isSample gibt es nur im Debug-Build, darum hier und nicht direkt im .task.
    private func loadIsSaved() async -> Bool {
        #if DEBUG
        if model.isSample { return false }
        #endif
        if auth?.isGuest == true { return false }
        return await SavedParties.isSaved(model.partyID)
    }

    private var chatUserID: UUID? {
        #if DEBUG
        if model.isSample { return PartyChatModel.sampleMe }
        #endif
        return profile.userID
    }

    private func participantsText(_ detail: PartyDetail) -> String {
        let going = model.counts?.goingCount ?? model.agent?.goingCount ?? 0
        var text = going == 1 ? "1 zugesagt" : "\(going) zugesagt"
        if let max = detail.maxGuests { text += " · max. \(max)" }
        if let waiting = model.counts?.waitlistCount, waiting > 0 { text += " · \(waiting) auf der Warteliste" }
        return text
    }

    private func openRoute(_ detail: PartyDetail) {
        guard let lat = detail.lat, let lng = detail.lng else { return }
        let item = MKMapItem(location: CLLocation(latitude: lat, longitude: lng), address: nil)
        item.name = detail.location ?? detail.title
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }

    private var reportReasons: [PartyDetailModel.ReportReason] {
        // `Ich bin der Veranstalter` nur bei Partys des Agents, wie in der Web-App.
        PartyDetailModel.ReportReason.allCases.filter { $0 != .organizer || model.isAgentEvent }
    }

    // MARK: Aktionen

    private func deleteTapped() async {
        isBusy = true
        defer { isBusy = false }
        do {
            switch role {
            case .host:
                if model.isAgentEvent {
                    try await model.removeAgentEvent()
                } else {
                    try await model.deleteParty()
                }
                onChange()
                dismiss()
            case .guest:
                guard let userID = profile.userID else { return }
                try await model.removeMyAnswer(userID: userID)
                onChange()
                await model.load(userID: profile.userID, isAdmin: profile.isAdmin)
            case .stranger:
                return
            }
        } catch {
            errorMessage = "Das hat nicht geklappt. Versuch es nochmal."
        }
    }

    private func reload() async {
        await model.load(userID: profile.userID, isAdmin: profile.isAdmin)
        onChange()
    }

    /// Nach dem Schließen der Tickets einmal pro Party fragen, außer man ist schon dabei.
    private func askForTicket() {
        guard auth?.isGuest != true else { return }
        guard model.myStatus != .going, !model.isFull, !TicketQuestion.wasAsked(model.partyID) else { return }
        TicketQuestion.markAsked(model.partyID)
        askTicket = true
    }

    /// „Ich bin dabei“ an oder aus. Eine Selbstauskunft, unabhängig vom Ticket.
    private func toggleGoing() async {
        if needsAccount(.going(model.partyID)) { return }
        if model.myStatus == .going || model.myStatus == .waitlisted {
            guard let userID = profile.userID else { return }
            isAnswering = true
            defer { isAnswering = false }
            do {
                try await model.removeMyAnswer(userID: userID)
                await reload()
            } catch {
                errorMessage = "Das hat nicht geklappt. Versuch es nochmal."
            }
        } else {
            await answer(model.isFull ? .waitlisted : .going)
        }
    }

    /// Ohne Konto: zur Anmeldung, danach geht genau diese Party wieder auf.
    private func needsAccount(_ wish: AuthModel.Wish? = nil) -> Bool {
        guard let auth, auth.isGuest else { return false }
        auth.openedAsGuest.insert(model.partyID)
        // Sofort schließen: sonst steht die Seite noch, bis die App dahinter fertig gewechselt hat.
        dismiss()
        auth.askLogin(for: .party(model.partyID), wish: wish)
        return true
    }

    /// Nach dem Anmelden: das Antippen von vorhin zählt, niemand muss es zweimal tun. Nur wenn noch
    /// nichts eingetragen ist, denn wer schon ein Konto hatte, kann längst zugesagt haben.
    private func fulfilWish() {
        guard let auth, !auth.isGuest, profile.userID != nil, model.detail != nil, let wish = auth.wish else { return }
        guard wish == .going(model.partyID) || wish == .save(model.partyID) else { return }
        auth.wish = nil
        Task {
            if case .going = wish {
                if model.myStatus == nil { await toggleGoing() }
            } else {
                isSaved = await loadIsSaved()
                if isSaved == false { await toggleSave() }
            }
        }
    }

    private func answer(_ status: RSVPStatus, offersCalendar: Bool = true) async {
        guard let userID = profile.userID else { return }
        isAnswering = true
        defer { isAnswering = false }
        do {
            try await Participation.setStatus(status, party: model.partyID, user: userID)
            // Wie die Web-App: nach zugesagt oder vielleicht einmal um Mitteilungen bitten.
            // Kommt gleich `Wer kommt mit?`, fragt iOS erst danach: sonst verdeckt es das Sheet.
            let bringsFriends = status == .going && model.detail?.isPublic == true && !PartyCalendar.wasOffered(model.partyID)
            if status != .notGoing, !bringsFriends { PushManager.shared.ask() }
            await reload()
            if bringsFriends, model.myStatus != .going { PushManager.shared.ask() }
            if status == .going, model.myStatus == .going, !PartyCalendar.wasOffered(model.partyID) {
                if model.detail?.isPublic == true {
                    PartyCalendar.markOffered(model.partyID)
                    showBringFriends = true
                } else if offersCalendar {
                    PartyCalendar.markOffered(model.partyID)
                    askCalendar = true
                }
            }
        } catch {
            errorMessage = Participation.rsvpErrorText(error)
        }
    }

    private func addToCalendar() async {
        guard let detail = model.detail else { return }
        do {
            try await PartyCalendar.add(detail)
            notice = ("Im Kalender", "Die Party steht jetzt in deinem Kalender.")
        } catch PartyCalendar.Failure.deniedBefore {
            calendarDenied = true
        } catch PartyCalendar.Failure.declined {
        } catch {
            errorMessage = "Die Party konnte nicht in deinen Kalender eingetragen werden."
        }
    }

    private func toggleSave() async {
        if needsAccount(.save(model.partyID)) { return }
        guard let current = isSaved else { return }
        isSaved = !current
        do {
            if current {
                try await SavedParties.remove(model.partyID)
            } else {
                try await SavedParties.save(model.partyID)
            }
            onChange()
        } catch {
            isSaved = current
            errorMessage = "Das hat nicht geklappt. Versuch es nochmal."
        }
    }

        private func requestToJoin() async {
        isAnswering = true
        defer { isAnswering = false }
        do {
            try await Participation.requestToJoin(party: model.partyID)
            PushManager.shared.ask()
            await reload()
        } catch {
            errorMessage = "Deine Anfrage konnte nicht gesendet werden."
        }
    }

    private func withdrawRequest() async {
        guard let userID = profile.userID else { return }
        isAnswering = true
        defer { isAnswering = false }
        do {
            try await Participation.withdrawRequest(party: model.partyID, user: userID)
            await reload()
            onChange()
        } catch {
            errorMessage = "Deine Anfrage konnte nicht zurückgezogen werden."
        }
    }

    private func decide(_ request: JoinRequestRow, accept: Bool) async {
        do {
            if accept {
                try await Participation.accept(request.userID, party: model.partyID)
            } else {
                try await Participation.decline(request.userID, party: model.partyID)
            }
            await reload()
        } catch {
            errorMessage = accept ? "Die Anfrage konnte nicht angenommen werden. Ist die Party voll?" : "Die Anfrage konnte nicht abgelehnt werden."
        }
    }

    private func vote(_ option: UUID, in poll: PollData) async {
        guard let userID = profile.userID else { return }
        // Sofort anzeigen, dann speichern; danach nur die Umfragen neu laden (vorher ~3 s für alles).
        withAnimation(.snappy) { model.applyLocalVote(option, in: poll, user: userID) }
        do {
            try await Participation.vote(option, in: poll, user: userID)
        } catch {
            errorMessage = "Deine Stimme konnte nicht gespeichert werden."
        }
        await model.reloadPolls()
    }

    private func resetLink() async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await model.resetInviteLink()
            showNewLink = true
        } catch {
            errorMessage = "Der Link konnte nicht zurückgesetzt werden."
        }
    }

    private func report(_ reason: PartyDetailModel.ReportReason) async {
        if needsAccount() { return }
        do {
            try await model.report(reason)
            notice = ("Danke für deine Meldung", "Wir sehen sie uns innerhalb von 24 Stunden an. Die gemeldete Person erfährt nicht, dass die Meldung von dir kommt.")
        } catch {
            errorMessage = "Deine Meldung konnte nicht gesendet werden."
        }
    }
}

/// Nach dem Link-Reset: der neue Link zum Weiterschicken (Texte aus Link-Reset bei geleaktem Invite).
private struct NewLinkSheet: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color.iconTime)
            Text("Link zurückgesetzt").font(.title3.bold())
            Text("Schick den neuen Link an alle, die weiter dabei sein sollen.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if let url {
                ShareLink(item: url) {
                    Text("Teilen").frame(maxWidth: .infinity).foregroundStyle(Color.appOnPrimaryButton)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.appPrimaryButton)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
            }
            Button("Fertig") { dismiss() }
                .tint(Color(.label))
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
