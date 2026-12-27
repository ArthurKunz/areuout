import Foundation
import Observation
import Supabase

/// Ein Punkt im Ablauf: `23:00`, `Einlass`.
nonisolated struct PartyScheduleItem: Codable, Equatable {
    let time: String
    let title: String
}

/// Eine Party aus get_party_detail. Ohne Zugang zu einer privaten Party sind location,
/// website_url und website_title schon auf dem Server leer (is_exact = false).
nonisolated struct PartyDetail: Decodable {
    let id: UUID
    let hostID: UUID
    let hostFirstname: String?
    let hostLastname: String?
    let hostAvatarURL: String?
    let hostAvatarColor: String?
    let title: String
    let description: String?
    let motto: String?
    let dresscode: String?
    let eventDate: Date
    let endsAt: Date?
    let backgroundURL: String?
    let maxGuests: Int?
    let price: Double?
    let isPublic: Bool
    let lat: Double?
    let lng: Double?
    let isExact: Bool
    let location: String?
    let myStatus: String?
    let websiteURL: String?
    let organizerName: String?
    let category: String?
    let categoryOther: String?
    let isAllDay: Bool?
    let websiteTitle: String?
    let minAge: Int?
    // Nur öffentliche Partys, alles optional (Discovery Focus, 2026-12-17).
    let ticketURL: String?
    let priceEarly: Double?
    let priceDoor: Double?
    let priceNote: String?
    let floors: [String]?
    let genres: [String]?
    let schedule: [PartyScheduleItem]?
    /// Weitere Bilder neben dem Titelbild, höchstens vier.
    let moreImageURLs: [String]?

    enum CodingKeys: String, CodingKey {
        case id, title, description, motto, dresscode, price, lat, lng, location, category
        case floors, genres, schedule
        case ticketURL = "ticket_url"
        case priceEarly = "price_early"
        case priceDoor = "price_door"
        case priceNote = "price_note"
        case moreImageURLs = "image_urls"
        case hostID = "host_id"
        case hostFirstname = "host_firstname"
        case hostLastname = "host_lastname"
        case hostAvatarURL = "host_avatar_url"
        case hostAvatarColor = "host_avatar_color"
        case eventDate = "event_date"
        case endsAt = "ends_at"
        case backgroundURL = "background_url"
        case maxGuests = "max_guests"
        case isPublic = "is_public"
        case isExact = "is_exact"
        case myStatus = "my_status"
        case websiteURL = "website_url"
        case organizerName = "organizer_name"
        case categoryOther = "category_other"
        case isAllDay = "is_all_day"
        case websiteTitle = "website_title"
        case minAge = "min_age"
    }

    var hostName: String {
        [hostFirstname, hostLastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    var imageURL: URL? {
        guard let backgroundURL else { return nil }
        if backgroundURL.hasPrefix("/") {
            return AppConfig.websiteURL.appending(path: String(backgroundURL.dropFirst()))
        }
        return URL(string: backgroundURL)
    }

    /// Titelbild und weitere Bilder in der Reihenfolge zum Wischen.
    var allImageURLs: [URL] {
        [imageURL].compactMap { $0 } + (moreImageURLs ?? []).compactMap { PartyFormView.pictureURL($0) }
    }

    /// Hat der Nutzer eine Antwort (auch abgesagt)? Dann ist er Gast.
    var hasAnswer: Bool {
        ["going", "maybe", "not_going", "waitlisted"].contains(myStatus ?? "")
    }
}

private nonisolated struct WhatsAppRow: Decodable {
    let url: String
}

/// Nur für Partys, die areuout listet: von Hand eingetragen oder vom Agent
/// (get_agent_event_details antwortet sonst leer).
nonisolated struct AgentInfo: Decodable {
    let organizerName: String?
    let cancelledAt: Date?
    let goingCount: Int?

    enum CodingKeys: String, CodingKey {
        case organizerName = "organizer_name"
        case cancelledAt = "cancelled_at"
        case goingCount = "going_count"
    }
}

nonisolated struct RSVPCounts: Decodable {
    let goingCount: Int
    let maybeCount: Int
    let notGoingCount: Int
    var waitlistCount: Int?

    enum CodingKeys: String, CodingKey {
        case goingCount = "going_count"
        case maybeCount = "maybe_count"
        case notGoingCount = "not_going_count"
        case waitlistCount = "waitlist_count"
    }
}

/// Lädt eine Party und führt die Aktionen aus dem ⋯-Menü aus (wie die Web-App).
@Observable
final class PartyDetailModel {
    enum Role {
        case host, guest, stranger
    }

    enum ReportReason: String, CaseIterable {
        case organizer, spam, harassment, inappropriate, other

        var label: String {
            switch self {
            case .organizer: "Ich bin der Veranstalter"
            case .spam: "Spam"
            case .harassment: "Belästigung"
            case .inappropriate: "Unangemessene Inhalte"
            case .other: "Etwas anderes"
            }
        }
    }

    let partyID: UUID
    private(set) var detail: PartyDetail?
    private(set) var agent: AgentInfo?
    private(set) var counts: RSVPCounts?
    private(set) var inviteCode: String?
    private(set) var loadFailed = false
    /// Die Party gibt es nicht (mehr), etwa nach einer Absage-Push (App 2.1).
    private(set) var isGone = false
    /// Ohne Konto nicht zu sehen (privat oder von einem Nutzer): weiter zur Anmeldung.
    private(set) var needsLogin = false
    private(set) var polls: [PollData] = []

    /// Zeigt eine Stimme sofort an, bevor der Server antwortet.
    func applyLocalVote(_ option: UUID, in poll: PollData, user: UUID) {
        guard let index = polls.firstIndex(where: { $0.poolID == poll.poolID }) else { return }
        let current = polls[index]
        var responses = current.responses
        let me = responses.first { $0.userID == user }
        let mine = current.myOptions(user)
        if current.allowMultiple, mine.contains(option) {
            responses.removeAll { $0.userID == user && $0.optionID == option }
        } else {
            if !current.allowMultiple { responses.removeAll { $0.userID == user && $0.optionID != nil } }
            responses.append(PollData.Response(
                optionID: option, userID: user, firstname: me?.firstname, lastname: me?.lastname,
                avatarURL: me?.avatarURL, avatarColor: me?.avatarColor, textResponse: nil
            ))
        }
        polls[index] = PollData(poolID: current.poolID, question: current.question, allowMultiple: current.allowMultiple,
                                type: current.type, options: current.options, responses: responses)
    }

    func reloadPolls() async {
        if let fresh = try? await Participation.polls(party: partyID) { polls = fresh }
    }
    private(set) var requests: [JoinRequestRow] = []
    /// Teilnehmer-Grenze erreicht (für alle außer dem Host, der nicht antwortet). Wer selbst
    /// zugesagt hat, hat immer Platz (party_has_room).
    private(set) var isFull = false
    /// Die eigene Stelle auf der Warteliste.
    private(set) var waitlistPosition: Int?
    /// Chat-Karte: nur da, wenn der Server `can_chat` sagt (Host und Gäste, keine Agent-Events).
    private(set) var chat: ChatSummary?
    /// Link zur WhatsApp-Gruppe. Der Server gibt ihn nur Gastgebern und Leuten, die dabei sind.
    private(set) var whatsAppURL: URL?
    /// Falsch, wenn der Link nicht geladen werden konnte: dann darf Bearbeiten ihn nicht löschen.
    private(set) var whatsAppKnown = false

    init(partyID: UUID) {
        self.partyID = partyID
    }

    #if DEBUG
    /// Nur im Simulator ohne Login: die Rolle, die die Vorschau zeigen soll.
    private var previewRole: Role?
    /// Vorschau: der Chat zeigt Beispiel-Nachrichten statt zu laden.
    private(set) var isSample = false

    /// Nur zum Ansehen im Simulator ohne Login (Startargument -uiPreviewDetail, danach
    /// wahlweise `full`, `waitlisted` oder `host` für die Warteliste, `requested` für eine
    /// offene Anfrage an eine private Party).
    static func sample(variant: String? = nil) -> PartyDetailModel {
        if variant?.hasPrefix("public") == true { return publicSample(variant: variant!) }
        let extras = variant == "privateExtras"
        let isPublic = variant != nil && variant != "requested" && !extras
        let status = variant == "waitlisted" ? "\"waitlisted\"" : variant == "requested" ? "\"requested\""
            : variant == nil || extras ? "\"going\"" : "null"
        let json = """
        {"id":"00000000-0000-4000-8000-000000000001","host_id":"00000000-0000-4000-8000-000000000002",
         "host_firstname":"Jonas","host_lastname":"Weber","host_avatar_url":"https://www.areuout.com/website/avatars/jonas.jpg","host_avatar_color":"#1E5CFF",
         "title":"Hausparty","description":"Wir feiern im Hinterhof, mit DJ und Lichterketten. Bringt gute Laune mit.",
         "motto":"Halloween","dresscode":"gruselig","event_date":"2026-12-26T19:00:00+00:00",
         "ends_at":null,"background_url":"/backgrounds/bg-1.jpg","max_guests":\(isPublic ? 12 : 50),"price":5.5,"is_public":\(isPublic),
         "lat":51.33,"lng":12.38,"is_exact":true,"location":"Bretschneiderstraße 14","my_status":\(status),
         "website_url":"https://example.com","organizer_name":null,"category":"house","category_other":null,
         "is_all_day":false,"website_title":"Tickets","min_age":16\(extras ? ",\"ticket_url\":\"https://example.com\",\"image_urls\":[\"/backgrounds/bg-4.jpg\",\"/backgrounds/bg-7.jpg\"]" : "")}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let model = PartyDetailModel(partyID: UUID())
        model.detail = try? decoder.decode(PartyDetail.self, from: Data(json.utf8))
        model.counts = isPublic
            ? RSVPCounts(goingCount: 12, maybeCount: 4, notGoingCount: 2, waitlistCount: 3)
            : RSVPCounts(goingCount: 12, maybeCount: 3, notGoingCount: 1)
        model.isFull = isPublic
        model.waitlistPosition = variant == "waitlisted" ? 2 : nil
        model.chat = ChatSummary(canChat: true, lastFirstname: "Max", lastBody: "Ab wann kann man kommen?",
                                 lastAt: Date(), unreadCount: 3, muted: false)
        let pizza = UUID(), burger = UUID(), cake = UUID()
        let other = UUID()
        model.polls = [PollData(
            poolID: UUID(), question: "Was soll es zu essen geben?", allowMultiple: false, type: "options",
            options: [.init(optionID: pizza, label: "Pizza"), .init(optionID: burger, label: "Burger"),
                      .init(optionID: cake, label: "Kuchen")],
            responses: [.init(optionID: pizza, userID: other, firstname: "Lena", lastname: nil, avatarURL: nil,
                              avatarColor: nil, textResponse: nil),
                        .init(optionID: cake, userID: UUID(), firstname: "Max", lastname: nil, avatarURL: nil,
                              avatarColor: nil, textResponse: nil)]
        )]
        model.isSample = true
        model.previewRole = switch variant {
        case "host": .host
        case "full", "requested": .stranger
        case "waitlisted": .guest
        default: nil
        }
        return model
    }
    #endif

    #if DEBUG
    /// `public` mit allem, `publicGoing` zugesagt, `publicPlain` ohne Tickets und mit nur einem
    /// Bild, `publicAdmin` als Admin.
    private static func publicSample(variant: String) -> PartyDetailModel {
        let plain = variant.hasPrefix("publicPlain")
        let going = variant.hasSuffix("Going")
        let extras = plain ? "" : """
        ,"ticket_url":"https://example.com","price_early":12,"price_door":20,"price_note":"Bis 23:00 Uhr frei für alle mit Studi-Ausweis",
         "floors":["Mainfloor","Keller","Innenhof"],"genres":["Techno","House","Hip-Hop"],
         "schedule":[{"time":"22:00","title":"Einlass"},{"time":"00:00","title":"Feuerwerk im Hof"},{"time":"01:00","title":"Headliner"}],
         "image_urls":["/backgrounds/bg-4.jpg","/backgrounds/bg-7.jpg"]
        """
        let json = """
        {"id":"00000000-0000-4000-8000-000000000003","host_id":"00000000-0000-4000-8000-000000000004",
         "host_firstname":"areuout","host_lastname":null,"host_avatar_url":null,"host_avatar_color":"#1E5CFF",
         "title":"Silvester in der alten Spinnerei","description":"Drei Floors, ein Innenhof und um Mitternacht Feuerwerk.",
         "motto":null,"dresscode":null,"event_date":"2026-12-31T21:00:00+00:00","ends_at":null,"background_url":"/backgrounds/bg-8.jpg",
         "max_guests":null,"price":\(plain ? "null" : "15"),"is_public":true,"lat":51.33,"lng":12.32,"is_exact":true,
         "location":"Spinnereistraße 7","my_status":\(going ? "\"going\"" : "null"),"website_url":null,"organizer_name":"Beispielclub",
         "category":"club","category_other":null,"is_all_day":false,"website_title":null,"min_age":18\(extras)}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let model = PartyDetailModel(partyID: UUID())
        model.detail = try? decoder.decode(PartyDetail.self, from: Data(json.utf8))
        model.agent = AgentInfo(organizerName: nil, cancelledAt: nil, goingCount: 12)
        model.whatsAppURL = going ? URL(string: "https://chat.whatsapp.com/Beispiel") : nil
        model.isSample = true
        model.previewRole = variant == "publicAdmin" ? .host : going ? .guest : .stranger
        return model
    }
    #endif

    /// Partys des Agents verwaltet ein Admin wie ein Host; sie bleiben beim Systemkonto
    /// "areuout" (entschieden 2026-11-22).
    func role(for userID: UUID?, isAdmin: Bool = false) -> Role {
        #if DEBUG
        if let previewRole { return previewRole }
        #endif
        guard let detail else { return .stranger }
        if detail.hostID == userID { return .host }
        if isAdmin && isAgentEvent { return .host }
        return detail.hasAnswer ? .guest : .stranger
    }

    var isAgentEvent: Bool { agent != nil }

    var inviteURL: URL? {
        inviteCode.map { AppConfig.websiteURL.appending(path: "e/\($0)") }
    }

    func load(userID: UUID?, isAdmin: Bool = false) async {
        if PublicParties.isSignedOut { return await loadAsGuest() }
        do {
            let detail: PartyDetail = try await supabase
                .rpc("get_party_detail", params: ["p_event_id": partyID])
                .single()
                .execute()
                .value
            self.detail = detail
            loadFailed = false
            isGone = false
        } catch {
            // Keine Zeile heißt: gelöscht oder nie da gewesen, nicht kein Netz.
            isGone = (error as? PostgrestError)?.code == "PGRST116"
            loadFailed = !isGone
            return
        }
        // Die Nebeninfos dürfen fehlen, ohne dass die Party nicht angezeigt wird. Sie laden
        // gleichzeitig statt nacheinander (Tempo, 2026-12-11); jede erscheint, sobald sie da ist.
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadAgentAndRole(userID: userID, isAdmin: isAdmin) }
            group.addTask { await self.loadCounts() }
            group.addTask { await self.loadPolls() }
            group.addTask { await self.loadChat() }
            group.addTask { await self.loadWhatsApp() }
        }
    }

    private func loadAsGuest() async {
        #if DEBUG
        if isSample { return }
        #endif
        do {
            guard let party = try await PublicParties.detail(partyID) else { return needsLogin = true }
            if detail == nil { Growth.count(.guestParty) }
            agent = party.agent
            detail = party.detail
            loadFailed = false
        } catch {
            loadFailed = detail == nil
        }
    }

    private func loadCounts() async {
        counts = try? await supabase.rpc("get_rsvp_counts_by_status", params: ["p_event_id": partyID]).single().execute().value
    }

    /// Umfragen und Fragen: bei einer privaten Party bekommt ein Fremder keine Zeilen.
    private func loadPolls() async {
        polls = (try? await Participation.polls(party: partyID)) ?? []
    }

    /// Die Rolle braucht `agent` (Agent-Partys haben keinen Einladungslink), daher danach.
    private func loadAgentAndRole(userID: UUID?, isAdmin: Bool) async {
        agent = try? await supabase.rpc("get_agent_event_details", params: ["p_event_id": partyID]).single().execute().value
        switch role(for: userID, isAdmin: isAdmin) {
        case .host:
            guard !isAgentEvent else { break }
            async let code: String? = try? supabase.rpc("get_party_invite_code", params: ["p_event_id": partyID]).execute().value
            async let open = try? Participation.requests(party: partyID)
            (inviteCode, requests) = await (code, open ?? [])
        case .stranger, .guest:
            let party = partyID
            let hasLimit = detail?.maxGuests != nil
            let isWaitlisted = myStatus == .waitlisted
            async let room: Bool? = {
                guard hasLimit, let userID else { return nil }
                return await Participation.hasRoom(party: party, user: userID)
            }()
            async let position: Int? = isWaitlisted ? Participation.waitlistPosition(party: party) : nil
            let (hasRoom, place) = await (room, position)
            isFull = hasRoom.map { !$0 } ?? false
            waitlistPosition = place
        }
    }

    /// Vorschau und ungelesene Nachrichten der Chat-Karte; auch nach dem Schließen des Chats.
    /// Fremde fragen gar nicht erst (der Server würde `can_chat = false` sagen).
    func loadChat() async {
        #if DEBUG
        if isSample { return }
        #endif
        guard let detail, detail.hasAnswer || detail.hostID == supabase.auth.currentUser?.id else {
            chat = nil
            return
        }
        chat = try? await supabase.rpc("get_chat_summary", params: ["p_event_id": partyID]).single().execute().value
    }

    private func loadWhatsApp() async {
        do {
            let rows: [WhatsAppRow] = try await supabase.from("party_whatsapp").select("url")
                .eq("event_id", value: partyID).limit(1).execute().value
            whatsAppURL = rows.first.flatMap { URL(string: $0.url) }
            whatsAppKnown = true
        } catch {
            whatsAppKnown = false
        }
    }

    var isRequested: Bool { detail?.myStatus == "requested" }
    var myStatus: RSVPStatus? { detail?.myStatus.flatMap(RSVPStatus.init(rawValue:)) }
    var isCancelled: Bool { agent?.cancelledAt != nil }

    /// Host: Party löschen, danach das Bild (liegt unter {host}/{party}/, wie deleteParty der Web-App).
    func deleteParty() async throws {
        guard let detail else { return }
        // returning: .minimal, sonst will PostgREST die gelöschte Zeile zurückgeben und
        // scheitert an den Spalten ohne Leserecht (location, website_url, invite_code).
        try await supabase.from("events").delete(returning: .minimal).eq("id", value: partyID).execute()
        try? await AvatarStorage.removeFolder(
            bucket: "event-backgrounds",
            prefix: "\(detail.hostID.uuidString.lowercased())/\(partyID.uuidString.lowercased())"
        )
    }

    /// Admin: eine Party des Agents entfernen. remove_agent_event sperrt dabei die Quelle,
    /// damit der Agent sie nicht wieder einträgt.
    func removeAgentEvent() async throws {
        try await supabase.rpc("remove_agent_event", params: ["p_event_id": partyID]).execute()
        // Bilder liegen im Ordner dessen, der sie hochgeladen hat, nicht beim Konto areuout.
        guard let userID = supabase.auth.currentUser?.id else { return }
        try? await AvatarStorage.removeFolder(
            bucket: "event-backgrounds",
            prefix: "\(userID.uuidString.lowercased())/\(partyID.uuidString.lowercased())"
        )
    }

    /// Gast: die eigene Antwort löschen. Die Party bleibt, verschwindet aber aus `Going`.
    /// Bei einer privaten Party geht damit auch der Zugang (Native Redesign 5.5).
    func removeMyAnswer(userID: UUID) async throws {
        try await supabase.from("rsvps").delete(returning: .minimal).eq("event_id", value: partyID).eq("user_id", value: userID).execute()
    }

    /// Host: neuer Einladungscode, der alte Link ist sofort tot (Link-Reset bei geleaktem Invite).
    func resetInviteLink() async throws {
        let code = Self.makeInviteCode()
        try await supabase.from("events").update(["invite_code": code], returning: .minimal).eq("id", value: partyID).execute()
        inviteCode = code
    }

    func report(_ reason: ReportReason) async throws {
        guard let detail else { return }
        try await supabase.rpc("submit_report", params: ReportParams(
            pKind: "party",
            pReportedUserID: detail.hostID,
            pEventID: partyID,
            pReason: reason.rawValue
        )).execute()
    }

    /// Wie generateInviteCode in lib/utils.ts: 12 Zeichen aus Crockfords Base32.
    private static func makeInviteCode() -> String {
        let alphabet = Array("0123456789abcdefghjkmnpqrstvwxyz")
        var bytes = [UInt8](repeating: 0, count: 12)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }
}

nonisolated private struct ReportParams: Encodable {
    let pKind: String
    let pReportedUserID: UUID
    let pEventID: UUID
    let pAnswerText: String? = nil
    let pReason: String

    enum CodingKeys: String, CodingKey {
        case pKind = "p_kind"
        case pReportedUserID = "p_reported_user_id"
        case pEventID = "p_event_id"
        case pAnswerText = "p_answer_text"
        case pReason = "p_reason"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pKind, forKey: .pKind)
        try container.encode(pReportedUserID, forKey: .pReportedUserID)
        try container.encode(pEventID, forKey: .pEventID)
        try container.encodeNil(forKey: .pAnswerText)
        try container.encode(pReason, forKey: .pReason)
    }
}
