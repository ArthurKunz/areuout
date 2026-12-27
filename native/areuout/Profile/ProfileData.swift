import Foundation
import Supabase

// Daten des Profil-Redesigns (Arthur 2026-12-07): Profile, Freunde, News und gemerkte Partys.
// Die Sichtbarkeit entscheidet der Server (Migration 20261207215701, SCHEMA.md 9m).

/// Kopf eines Profils (get_profile): Name, Bild, die drei Zähler und der Freundschaftsstand.
nonisolated struct PublicProfile: Decodable, Equatable {
    let id: UUID
    let firstname: String?
    let lastname: String?
    let avatarURL: String?
    let avatarColor: String?
    let friendsCount: Int
    let attendedCount: Int
    let hostedCount: Int
    var friendship: Friendship

    enum CodingKeys: String, CodingKey {
        case id, firstname, lastname, friendship
        case avatarURL = "avatar_url"
        case avatarColor = "avatar_color"
        case friendsCount = "friends_count"
        case attendedCount = "attended_count"
        case hostedCount = "hosted_count"
    }

    var name: String { [firstname, lastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }
}

/// Aus eigener Sicht: ich selbst, Freunde, angefragt (ich habe gefragt), fragt mich, nichts.
nonisolated enum Friendship: String, Decodable {
    case selfProfile = "self"
    case friends, outgoing, incoming, none

    /// Die Beschriftung des großen Knopfs: Folgen → Angefragt → Entfernen (Arthur 2026-12-07).
    /// Fragt mich die Person schon, nimmt `Annehmen` die Anfrage an.
    var buttonTitle: String {
        switch self {
        case .none: "Folgen"
        case .outgoing: "Angefragt"
        case .incoming: "Annehmen"
        case .friends: "Entfernen"
        case .selfProfile: ""
        }
    }
}

/// Eine Person in Listen (Freunde, Suche, Anfragen).
nonisolated struct PersonSummary: Decodable, Identifiable, Hashable {
    let userID: UUID
    let firstname: String?
    let lastname: String?
    let avatarURL: String?
    let avatarColor: String?
    /// Nur bei der Suche.
    var friendship: Friendship?
    /// Nur bei Anfragen.
    let createdAt: Date?

    var id: UUID { userID }
    var name: String { [firstname, lastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }

    enum CodingKeys: String, CodingKey {
        case firstname, lastname, friendship
        case userID = "user_id"
        case avatarURL = "avatar_url"
        case avatarColor = "avatar_color"
        case createdAt = "created_at"
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.userID == rhs.userID && lhs.friendship == rhs.friendship }
    func hash(into hasher: inout Hasher) { hasher.combine(userID) }
}

/// Eine Beitrittsanfrage an eine eigene Party, für News.
nonisolated struct HostJoinRequest: Decodable, Identifiable, Hashable {
    let eventID: UUID
    let eventTitle: String
    let userID: UUID
    let firstname: String?
    let lastname: String?
    let avatarURL: String?
    let avatarColor: String?
    let createdAt: Date

    var id: String { "\(eventID)-\(userID)" }
    var name: String { [firstname, lastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }

    enum CodingKeys: String, CodingKey {
        case firstname, lastname
        case eventID = "event_id"
        case eventTitle = "event_title"
        case userID = "user_id"
        case avatarURL = "avatar_url"
        case avatarColor = "avatar_color"
        case createdAt = "created_at"
    }
}

/// Die Listen hinter Zählern und Tabs (get_profile_parties).
enum ProfilePartyList: String {
    /// Kommende Partys, die die Person hostet. Für jeden.
    case upcomingHosted = "upcoming_hosted"
    /// Alle gehosteten, auch vergangene. Nur die Person selbst und Freunde.
    case hosted
    /// Alle zugesagten, auch vergangene. Nur die Person selbst und Freunde.
    case attended
}

enum Friends {
    static func profile(_ user: UUID) async throws -> PublicProfile? {
        let rows: [PublicProfile] = try await supabase.rpc("get_profile", params: ["p_user_id": user]).execute().value
        return rows.first
    }

    static func parties(of user: UUID, list: ProfilePartyList) async throws -> [PartySummary] {
        try await supabase
            .rpc("get_profile_parties", params: ["p_user_id": user.uuidString, "p_list": list.rawValue])
            .execute()
            .value
    }

    static func friends(of user: UUID) async throws -> [PersonSummary] {
        try await supabase.rpc("get_friends", params: ["p_user_id": user]).execute().value
    }

    static func search(_ text: String) async throws -> [PersonSummary] {
        try await supabase.rpc("search_people", params: ["p_query": text]).execute().value
    }

    static func requests() async throws -> [PersonSummary] {
        try await supabase.rpc("get_friend_requests").execute().value
    }

    static func joinRequests() async throws -> [HostJoinRequest] {
        try await supabase.rpc("get_my_join_requests").execute().value
    }

    /// Folgen. Fragt mich die Person schon, sind wir danach direkt Freunde.
    @discardableResult
    static func follow(_ user: UUID) async throws -> Friendship {
        let state: String = try await supabase.rpc("send_friend_request", params: ["p_user_id": user]).execute().value
        return Friendship(rawValue: state) ?? .outgoing
    }

    static func accept(_ user: UUID) async throws {
        try await supabase.rpc("accept_friend_request", params: ["p_user_id": user]).execute()
    }

    /// Anfrage zurückziehen, ablehnen oder Freund entfernen.
    static func remove(_ user: UUID) async throws {
        try await supabase.rpc("remove_friendship", params: ["p_user_id": user]).execute()
    }

    /// `Melden` im Profil einer Person (Nutzungsbedingungen § 13), Art `user` ohne Party.
    static func report(_ user: UUID, reason: String) async throws {
        try await supabase.rpc("submit_report", params: UserReportParams(user: user, reason: reason)).execute()
    }

    /// Der Link zum Teilen eines Profils (www.areuout.com/u/<id>, Universal Link).
    static func shareURL(for user: UUID) -> URL {
        AppConfig.websiteURL.appending(path: "u/\(user.uuidString.lowercased())")
    }
}

enum SavedParties {
    static func list() async throws -> [PartySummary] {
        try await supabase.rpc("get_saved_parties").execute().value
    }

    static func isSaved(_ party: UUID) async -> Bool {
        let rows: [SavedRow]? = try? await supabase
            .from("saved_parties")
            .select("event_id")
            .eq("event_id", value: party)
            .execute()
            .value
        return !(rows ?? []).isEmpty
    }

    static func save(_ party: UUID) async throws {
        try await supabase.from("saved_parties").upsert(["event_id": party], onConflict: "user_id,event_id", ignoreDuplicates: true).execute()
        // Beim ersten Stern um Mitteilungen bitten: ohne sie gibt es keine Erinnerung.
        PushManager.shared.ask()
        PartyReminders.shared.refresh()
    }

    static func remove(_ party: UUID) async throws {
        try await supabase.from("saved_parties").delete(returning: .minimal).eq("event_id", value: party).execute()
        PartyReminders.shared.refresh()
    }
}

private nonisolated struct SavedRow: Decodable {
    let event_id: UUID
}

#if DEBUG
extension PublicProfile {
    static let sample: PublicProfile = {
        let json = ##"{"id":"00000000-0000-4000-8000-000000000001","firstname":"Lena","lastname":"Schmidt","avatar_url":"https://www.areuout.com/website/avatars/lena.jpg","avatar_color":"#1E5CFF","friends_count":22,"attended_count":8,"hosted_count":15,"friendship":"self"}"##
        return try! JSONDecoder().decode(PublicProfile.self, from: Data(json.utf8))
    }()
}
#endif

private nonisolated struct UserReportParams: Encodable {
    let user: UUID
    let reason: String

    enum CodingKeys: String, CodingKey {
        case kind = "p_kind"
        case user = "p_reported_user_id"
        case event = "p_event_id"
        case answer = "p_answer_text"
        case reason = "p_reason"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("user", forKey: .kind)
        try container.encode(user, forKey: .user)
        try container.encodeNil(forKey: .event)
        try container.encodeNil(forKey: .answer)
        try container.encode(reason, forKey: .reason)
    }
}
