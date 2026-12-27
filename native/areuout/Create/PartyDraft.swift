import CoreLocation
import Foundation
import Observation
import Supabase
import UIKit

/// Alles, was das Formular sammelt (Native Redesign 5.6). Limits wie create_party und
/// draft.ts der Web-App; die Datenbank prüft sie noch einmal.
@Observable
final class PartyDraft: Identifiable {
    enum Limits {
        static let title = 20
        /// Echte Veranstaltungen haben längere Namen (Arthur 2026-12-17).
        static let publicTitle = 40
        static let motto = 20
        static let dresscode = 20
        static let description = 500
        static let maxGuests = 500
        static let pollQuestion = 60
        static let option = 30
        static let polls = 5
        static let question = 60
        static let questions = 5
        static let organizer = 40
        static let websiteTitle = 40
        static let categoryOther = 20
        static let maxPartyDays = 30
        static let priceNote = 60
        static let listEntry = 30
        static let listEntries = 10
        static let scheduleTitle = 40
        static let scheduleEntries = 15
        /// Neben dem Titelbild, zusammen also fünf.
        static let morePictures = 4
    }

    struct Location: Equatable {
        var label: String
        var lat: Double
        var lng: Double
    }

    struct Poll: Identifiable, Equatable {
        let id = UUID()
        var question = ""
        var options = ["", ""]
        var allowMultiple = false
    }

    /// Ein weiteres Bild: neu gewählt (`image`) oder schon gespeichert (`url`).
    struct Picture: Identifiable {
        let id = UUID()
        var image: UIImage?
        var url: String?
    }

    /// Titelbilder zur Wahl; sie liegen auf der Website, die Datenbank erlaubt genau diese Pfade.
    static let presetPictures = (1...8).map { "/backgrounds/bg-\($0).jpg" }

    // Pflicht
    var picture: UIImage?
    /// Eine Vorlage oder beim Bearbeiten das bestehende Bild; ein eigenes in `picture` geht vor.
    var currentPictureURL: String?
    var title = ""
    var isPrivate = true
    var start: Date?
    var end: Date?
    var isAllDay = false
    var location: Location?
    var category: String?
    var categoryOther = ""

    // Optional
    var description: String?
    var dresscode: String?
    var motto: String?
    var maxGuests: Int?
    /// 16, 18 oder 21. Nur eine Angabe, die App prüft nichts (Arthur 2026-12-05).
    var minAge: Int?
    var polls: [Poll] = []
    var questions: [String] = []
    var price: Double?
    var websiteURL: String?
    var websiteTitle: String?
    var organizer: String?

    // Nur öffentliche Partys; bei privaten lässt der Server sie weg.
    var ticketURL: String?
    var priceEarly: Double?
    var priceDoor: Double?
    var priceNote: String?
    var floors: [String] = []
    var genres: [String] = []
    var schedule: [PartyScheduleItem] = []
    var morePictures: [Picture] = []

    /// Link zur WhatsApp-Gruppe, für private und öffentliche Partys.
    var whatsAppURL: String?
    /// Falsch, wenn der bestehende Link nicht geladen werden konnte: dann bleibt er unangetastet.
    var whatsAppKnown = true
    /// Party von areuout, vom Admin verwaltet: immer öffentlich.
    var isListed = false

    var titleLimit: Int { isPrivate ? Limits.title : Limits.publicTitle }

    /// `12 € · 15 € · 20 €` für die Zeile im Formular.
    var pricesText: String? {
        let prices = [priceEarly, price, priceDoor].compactMap { $0 }.map { PartyFormat.price($0) }
        return prices.isEmpty ? priceNote : prices.joined(separator: " · ")
    }

    /// Uhrzeiten des Ablaufs der Reihe nach, wie set_party_extras prüft: gleich ist erlaubt,
    /// nach Mitternacht einmal von abends (ab 12:00) auf früh (vor 12:00).
    static func scheduleIsOrdered(_ times: [String]) -> Bool {
        var last: Int?
        var day = 0
        for time in times {
            let parts = time.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2 else { return false }
            let minutes = parts[0] * 60 + parts[1]
            if day == 1440 && minutes >= 720 { return false }
            if let previous = last, minutes + day < previous {
                guard day == 0, previous >= 720, minutes < 720 else { return false }
                day = 1440
            }
            last = minutes + day
        }
        return true
    }

    /// Nur echte Gruppenlinks: https://chat.whatsapp.com/ und danach der Code.
    static func whatsAppLink(_ input: String) -> String? {
        let link = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "https://chat.whatsapp.com/"
        guard link.hasPrefix(prefix), link.count > prefix.count, link.count <= 200,
              link.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        return link
    }

    var hasPicture: Bool { picture != nil || currentPictureURL != nil }

    var titleProblem: String? {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return "Gib deiner Party einen Namen." }
        if trimmed.count > titleLimit { return "Der Name darf höchstens \(titleLimit) Zeichen haben." }
        return nil
    }

    var isCategoryComplete: Bool {
        guard let category else { return false }
        if category == "other" {
            let text = categoryOther.trimmingCharacters(in: .whitespaces)
            return !text.isEmpty && text.count <= Limits.categoryOther
        }
        return true
    }

    /// Ohne Bild, Name, Datum, Location und Kategorie bleibt Bestätigen aus (entschieden 2026-11-20).
    var isComplete: Bool {
        hasPicture && titleProblem == nil && start != nil && location != nil && isCategoryComplete && Self.endProblem(start: start, end: end) == nil
    }

    static func endProblem(start: Date?, end: Date?) -> String? {
        guard let start, let end else { return nil }
        if end <= start { return "Das Ende muss nach dem Start liegen." }
        if end.timeIntervalSince(start) > Double(Limits.maxPartyDays) * 86_400 {
            return "Eine Party darf höchstens \(Limits.maxPartyDays) Tage dauern."
        }
        return nil
    }

    /// Wie toWebsiteUrl der Web-App: immer mit https://, ohne Leerzeichen, mit Punkt im Namen.
    static func normalizedWebsite(_ input: String) -> String? {
        var rest = input.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://", "http://"] where rest.lowercased().hasPrefix(prefix) {
            rest = String(rest.dropFirst(prefix.count))
        }
        guard !rest.isEmpty, rest.rangeOfCharacter(from: .whitespaces) == nil else { return nil }
        let url = "https://\(rest)"
        guard url.count <= 500, let host = URL(string: url)?.host() else { return nil }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        return labels.count >= 2 && labels.allSatisfy { !$0.isEmpty } ? url : nil
    }

    /// Umfragen so, wie sie gespeichert werden: getrimmt, leere Zeilen raus.
    var cleanedPolls: [Poll] {
        polls.map { poll in
            var copy = poll
            copy.question = poll.question.trimmingCharacters(in: .whitespaces)
            copy.options = poll.options.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return copy
        }
        .filter { !$0.question.isEmpty || !$0.options.isEmpty }
    }

    var cleanedQuestions: [String] {
        questions.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    // MARK: Bearbeiten

    /// Füllt das Formular mit einer bestehenden Party (Edit Party).
    static func from(_ detail: PartyDetail, polls: [PollData]) -> PartyDraft {
        let draft = PartyDraft()
        draft.currentPictureURL = detail.backgroundURL
        draft.title = detail.title
        draft.isPrivate = !detail.isPublic
        draft.start = detail.eventDate
        draft.isAllDay = detail.isAllDay ?? false
        draft.end = (draft.isAllDay ? nil : detail.endsAt)
        if let lat = detail.lat, let lng = detail.lng, let label = detail.location {
            draft.location = Location(label: label, lat: lat, lng: lng)
        }
        draft.category = detail.category
        draft.categoryOther = detail.categoryOther ?? ""
        draft.description = detail.description
        draft.dresscode = detail.dresscode
        draft.motto = detail.motto
        draft.maxGuests = detail.maxGuests
        draft.minAge = detail.minAge
        draft.price = detail.price
        draft.websiteURL = detail.websiteURL
        draft.websiteTitle = detail.websiteTitle
        draft.organizer = detail.organizerName
        draft.ticketURL = detail.ticketURL
        draft.priceEarly = detail.priceEarly
        draft.priceDoor = detail.priceDoor
        draft.priceNote = detail.priceNote
        draft.floors = detail.floors ?? []
        draft.genres = detail.genres ?? []
        draft.schedule = detail.schedule ?? []
        draft.morePictures = (detail.moreImageURLs ?? []).map { Picture(url: $0) }
        draft.polls = polls.filter { !$0.isQuestion }.map { poll in
            Poll(question: poll.question, options: poll.options.map(\.label), allowMultiple: poll.allowMultiple)
        }
        draft.questions = polls.filter(\.isQuestion).map(\.question)
        return draft
    }
}

// MARK: Speichern

enum PartySaver {
    static let bucket = "event-backgrounds"

    /// Ganztägig: Start am Tagesanfang, Ende am Tagesende (Berliner Zeit), dann greift die
    /// 24-Stunden-Regel des Servers wie immer.
    static func times(for draft: PartyDraft) -> (start: Date, end: Date?) {
        guard let start = draft.start else { return (Date(), nil) }
        guard draft.isAllDay else { return (start, draft.end) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let dayStart = calendar.startOfDay(for: start)
        let lastDay = calendar.startOfDay(for: draft.end ?? start)
        let dayEnd = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: lastDay)!
        return (dayStart, dayEnd)
    }

    /// Neue Party, in der Reihenfolge von saveParty der Web-App: erst das Bild, dann eine
    /// create_party-Transaktion; scheitert sie, fliegt das Bild wieder raus.
    static func create(_ draft: PartyDraft, userID: UUID) async throws -> UUID {
        let partyID = UUID()
        do {
            let url: String
            if let picture = draft.picture {
                url = try await upload(picture, path: folder(userID: userID, partyID: partyID) + "/background-\(Int(Date().timeIntervalSince1970 * 1000)).jpg")
            } else if let preset = draft.currentPictureURL {
                url = preset
            } else {
                throw AuthFailure("Wähl ein Bild für deine Party.")
            }
            let (more, _) = try await uploadMorePictures(draft, folder: folder(userID: userID, partyID: partyID))
            try await supabase.rpc("create_party", params: PartyParams(draft: draft, partyID: partyID, backgroundURL: url, moreImageURLs: more, inviteCode: makeInviteCode(), isUpdate: false)).execute()
        } catch {
            try? await AvatarStorage.removeFolder(bucket: bucket, prefix: folder(userID: userID, partyID: partyID))
            throw error
        }
        return partyID
    }

    /// Party ändern, wie saveEdit der Web-App: neues Bild unter neuem Namen, dann
    /// update_party, danach das alte eigene Bild löschen.
    /// `previousPicture`: das Titelbild vor dem Bearbeiten.
    /// `previousMore`: die weiteren Bilder vor dem Bearbeiten; was davon fehlt, wird gelöscht.
    static func update(_ draft: PartyDraft, partyID: UUID, userID: UUID, previousPicture: String?, previousMore: [String]) async throws {
        var backgroundURL = draft.currentPictureURL ?? ""
        var uploaded: [String] = []
        var more: [String] = []
        do {
            if let picture = draft.picture {
                let path = folder(userID: userID, partyID: partyID) + "/background-\(Int(Date().timeIntervalSince1970 * 1000)).jpg"
                backgroundURL = try await upload(picture, path: path)
                uploaded.append(backgroundURL)
            }
            let (all, new) = try await uploadMorePictures(draft, folder: folder(userID: userID, partyID: partyID))
            more = all
            uploaded += new
            try await supabase.rpc("update_party", params: PartyParams(draft: draft, partyID: partyID, backgroundURL: backgroundURL, moreImageURLs: more, inviteCode: nil, isUpdate: true)).execute()
        } catch {
            for url in uploaded { await removeFile(publicURL: url) }
            throw error
        }
        if let old = previousPicture, old != backgroundURL { await removeFile(publicURL: old) }
        for url in previousMore where !more.contains(url) { await removeFile(publicURL: url) }
    }

    /// Lädt neu gewählte weitere Bilder hoch. Reihenfolge bleibt; `new` sind nur die gerade
    /// hochgeladenen. Scheitert eines, werden die schon hochgeladenen wieder gelöscht.
    private static func uploadMorePictures(_ draft: PartyDraft, folder: String) async throws -> (all: [String], new: [String]) {
        var all: [String] = []
        var new: [String] = []
        do {
            for picture in draft.morePictures.prefix(PartyDraft.Limits.morePictures) {
                if let image = picture.image {
                    let url = try await upload(image, path: "\(folder)/more-\(picture.id.uuidString.lowercased()).jpg")
                    all.append(url)
                    new.append(url)
                } else if let url = picture.url {
                    all.append(url)
                }
            }
        } catch {
            for url in new { await removeFile(publicURL: url) }
            throw error
        }
        return (all, new)
    }

    private static func folder(userID: UUID, partyID: UUID) -> String {
        "\(userID.uuidString.lowercased())/\(partyID.uuidString.lowercased())"
    }

    /// Nie das gewählte Original: neu gezeichnet (ohne Standort), höchstens 1600 px wie BACKGROUND_MAX_EDGE.
    private static func upload(_ image: UIImage, path: String) async throws -> String {
        guard let jpeg = image.avatarJPEG(maxEdge: 1600) else {
            throw AuthFailure("Dein Bild konnte nicht verarbeitet werden. Versuch es mit einem anderen.")
        }
        let files = supabase.storage.from(bucket)
        try await files.upload(path, data: jpeg, options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: false))
        return try files.getPublicURL(path: path).absoluteString
    }

    /// Nur Dateien in diesem Bucket; Vorlagen (/backgrounds/…) bleiben.
    private static func removeFile(publicURL: String) async {
        guard let path = publicURL.components(separatedBy: "/\(bucket)/").dropFirst().first, !path.isEmpty else { return }
        _ = try? await supabase.storage.from(bucket).remove(paths: [path])
    }

    private static func makeInviteCode() -> String {
        let alphabet = Array("0123456789abcdefghjkmnpqrstvwxyz")
        var bytes = [UInt8](repeating: 0, count: 12)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }
}

/// Die Parameter von create_party und update_party. Alle werden gesendet, auch leere als
/// JSON-null, weil die Funktionen sie positionsgenau erwarten.
private nonisolated struct PartyParams: Encodable {
    struct PollJSON: Encodable {
        let question: String
        let options: [String]
        let allow_multiple: Bool
    }

    /// Immer alle Felder: was fehlt, leert der Server. Nur `whatsapp_url` bleibt ohne Schlüssel,
    /// wie es ist.
    struct ExtrasJSON: Encodable {
        let ticket_url: String?
        let price_early: Double?
        let price_door: Double?
        let price_note: String?
        let floors: [String]
        let genres: [String]
        let schedule: [PartyScheduleItem]
        let image_urls: [String]
        /// `""` entfernt den Link, nil lässt ihn.
        let whatsapp_url: String?
    }

    let extras: ExtrasJSON
    let id: UUID
    let title: String
    let isPublic: Bool
    let eventDate: Date
    let endsAt: Date?
    let location: String
    let lat: Double
    let lng: Double
    let backgroundURL: String
    let inviteCode: String?
    let description: String?
    let motto: String?
    let dresscode: String?
    let maxGuests: Int?
    let minAge: Int?
    let polls: [PollJSON]
    let questions: [String]
    let price: Double?
    let websiteURL: String?
    let organizer: String?
    let category: String
    let categoryOther: String?
    let isAllDay: Bool
    let websiteTitle: String?
    let isUpdate: Bool

    @MainActor
    init(draft: PartyDraft, partyID: UUID, backgroundURL: String, moreImageURLs: [String], inviteCode: String?, isUpdate: Bool) {
        let times = PartySaver.times(for: draft)
        func clean(_ text: String?) -> String? {
            let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        id = partyID
        title = draft.title.trimmingCharacters(in: .whitespaces)
        isPublic = !draft.isPrivate
        eventDate = times.start
        endsAt = times.end
        location = draft.location?.label ?? ""
        lat = draft.location?.lat ?? 0
        lng = draft.location?.lng ?? 0
        self.backgroundURL = backgroundURL
        self.inviteCode = inviteCode
        description = clean(draft.description)
        motto = clean(draft.motto)
        dresscode = clean(draft.dresscode)
        maxGuests = draft.maxGuests
        // Beim Ändern heißt 0 "entfernen", NULL hieße "so lassen" (update_party).
        minAge = isUpdate ? (draft.minAge ?? 0) : draft.minAge
        polls = draft.cleanedPolls.map { PollJSON(question: $0.question, options: $0.options, allow_multiple: $0.allowMultiple) }
        questions = draft.cleanedQuestions
        price = draft.price
        // Beim Ändern heißt '' "entfernen", NULL hieße "so lassen" (update_party).
        websiteURL = isUpdate ? (clean(draft.websiteURL) ?? "") : clean(draft.websiteURL)
        organizer = isUpdate ? (clean(draft.organizer) ?? "") : clean(draft.organizer)
        category = draft.category ?? "other"
        categoryOther = draft.category == "other" ? clean(draft.categoryOther) : nil
        isAllDay = draft.isAllDay
        websiteTitle = isUpdate ? (clean(draft.websiteTitle) ?? "") : clean(draft.websiteTitle)
        self.isUpdate = isUpdate
        extras = ExtrasJSON(
            ticket_url: clean(draft.ticketURL), price_early: draft.priceEarly, price_door: draft.priceDoor,
            price_note: clean(draft.priceNote), floors: draft.floors, genres: draft.genres, schedule: draft.schedule,
            image_urls: moreImageURLs, whatsapp_url: draft.whatsAppKnown ? (draft.whatsAppURL ?? "") : nil
        )
    }

    enum CodingKeys: String, CodingKey {
        case id = "p_id"
        case title = "p_title"
        case isPublic = "p_is_public"
        case eventDate = "p_event_date"
        case endsAt = "p_ends_at"
        case location = "p_location"
        case lat = "p_lat"
        case lng = "p_lng"
        case backgroundURL = "p_background_url"
        case inviteCode = "p_invite_code"
        case description = "p_description"
        case motto = "p_motto"
        case dresscode = "p_dresscode"
        case maxGuests = "p_max_guests"
        case polls = "p_polls"
        case questions = "p_questions"
        case price = "p_price"
        case websiteURL = "p_website_url"
        case organizer = "p_organizer_name"
        case category = "p_category"
        case categoryOther = "p_category_other"
        case isAllDay = "p_is_all_day"
        case websiteTitle = "p_website_title"
        case minAge = "p_min_age"
        case extras = "p_extras"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        let iso = ISO8601DateFormatter()
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(isPublic, forKey: .isPublic)
        try c.encode(iso.string(from: eventDate), forKey: .eventDate)
        try c.encode(endsAt.map { iso.string(from: $0) }, forKey: .endsAt)
        try c.encode(location, forKey: .location)
        try c.encode(lat, forKey: .lat)
        try c.encode(lng, forKey: .lng)
        try c.encode(backgroundURL, forKey: .backgroundURL)
        if !isUpdate { try c.encode(inviteCode, forKey: .inviteCode) }
        try c.encode(description, forKey: .description)
        try c.encode(motto, forKey: .motto)
        try c.encode(dresscode, forKey: .dresscode)
        try c.encode(maxGuests, forKey: .maxGuests)
        try c.encode(polls, forKey: .polls)
        try c.encode(questions, forKey: .questions)
        try c.encode(price, forKey: .price)
        try c.encode(websiteURL, forKey: .websiteURL)
        try c.encode(organizer, forKey: .organizer)
        try c.encode(category, forKey: .category)
        try c.encode(categoryOther, forKey: .categoryOther)
        try c.encode(isAllDay, forKey: .isAllDay)
        try c.encode(websiteTitle, forKey: .websiteTitle)
        try c.encode(minAge, forKey: .minAge)
        try c.encode(extras, forKey: .extras)
    }
}

extension PartyDraft {
    /// Nur zum Ansehen im Simulator (-uiPreviewCreate filled).
    static var previewSample: PartyDraft {
        var draft = PartyDraft()
        draft.title = "Hausparty"
        draft.currentPictureURL = "/backgrounds/bg-3.jpg"
        draft.start = Date().addingTimeInterval(86_400 * 5)
        draft.category = "house"
        draft.motto = "Halloween"
        draft.price = 5.5
        return draft
    }

    /// -uiPreviewCreate public: öffentliche Party mit allen Zusatzfeldern.
    static var previewPublic: PartyDraft {
        let draft = previewSample
        draft.title = "Silvester in der alten Spinnerei"
        draft.isPrivate = false
        draft.ticketURL = "https://example.com"
        draft.priceEarly = 12
        draft.priceDoor = 20
        draft.floors = ["Mainfloor", "Keller"]
        draft.genres = ["Techno", "House"]
        draft.schedule = [.init(time: "22:00", title: "Einlass")]
        draft.morePictures = [.init(url: "/backgrounds/bg-4.jpg"), .init(url: "/backgrounds/bg-7.jpg")]
        draft.whatsAppURL = "https://chat.whatsapp.com/Beispiel"
        return draft
    }
}
