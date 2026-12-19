import Foundation
import Observation
import Supabase

// Chat einer Party (Chat Plan, Schritt 2). Wer schreiben und lesen darf, entscheidet der
// Server (private.may_use_chat): der Host und jeder mit einer Antwort, nie bei Agent-Events.

/// Eine Nachricht aus get_chat_messages. Nachname wie in der Gästeliste: bei öffentlichen
/// Partys nur der erste Buchstabe.
nonisolated struct ChatMessage: Decodable, Identifiable, Equatable {
    let id: UUID
    let senderID: UUID
    let firstname: String?
    let lastname: String?
    let avatarURL: String?
    let avatarColor: String?
    let body: String
    var reactionCounts: [String: Int]
    var myReaction: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, firstname, lastname, body
        case senderID = "sender_id"
        case avatarURL = "avatar_url"
        case avatarColor = "avatar_color"
        case reactionCounts = "reaction_counts"
        case myReaction = "my_reaction"
        case createdAt = "created_at"
    }

    var name: String { [firstname, lastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }

    /// Die Emojis mit den meisten Reaktionen zuerst.
    var reactions: [(emoji: String, count: Int)] {
        reactionCounts.filter { $0.value > 0 }
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .map { ($0.key, $0.value) }
    }
}

/// Für die Chat-Karte im Party-Detail (get_chat_summary).
nonisolated struct ChatSummary: Decodable {
    let canChat: Bool
    let lastFirstname: String?
    let lastBody: String?
    let lastAt: Date?
    let unreadCount: Int
    let muted: Bool

    enum CodingKeys: String, CodingKey {
        case muted
        case canChat = "can_chat"
        case lastFirstname = "last_firstname"
        case lastBody = "last_body"
        case lastAt = "last_at"
        case unreadCount = "unread_count"
    }

    /// `Lena: Bring ich mit!` oder `Noch keine Nachrichten`.
    var preview: String {
        guard let lastBody else { return "Noch keine Nachrichten" }
        guard let lastFirstname, !lastFirstname.isEmpty else { return lastBody }
        return "\(lastFirstname): \(lastBody)"
    }
}

/// Lädt die Nachrichten, schreibt, löscht, reagiert und hört live mit (Realtime).
/// Für den Chat einer Party und für Direktnachrichten (Direct Messages Plan, 2026-12-07):
/// dieselben Funktionen, nur mit `dm` statt `chat` und dem Gespräch statt der Party.
@Observable
final class PartyChatModel {
    enum Kind {
        case party, dm
    }
    /// Die sechs Reaktionen wie in Apples Nachrichten-App (chat_reactions_emoji).
    static let emojis = ["❤️", "👍", "👎", "😂", "‼️", "❓"]
    static let maxLength = 500
    private static let pageSize = 50

    let kind: Kind
    /// Die Party oder das Gespräch.
    let chatID: UUID
    /// Älteste zuerst, wie sie im Chat stehen.
    private(set) var messages: [ChatMessage] = []
    private(set) var isLoading = true
    private(set) var loadFailed = false
    private(set) var hasOlder = false
    private var isLoadingOlder = false
    private var isSample = false

    init(partyID: UUID) {
        kind = .party
        chatID = partyID
    }

    init(threadID: UUID) {
        kind = .dm
        chatID = threadID
    }

    /// `get_chat_messages` oder `get_dm_messages` usw.
    private func rpc(_ name: String) -> String {
        kind == .party ? name : name.replacingOccurrences(of: "_chat_", with: "_dm_")
    }

    /// p_event_id oder p_thread_id, dazu weitere Werte.
    private func scoped(_ extra: [String: AnyJSON] = [:]) -> [String: AnyJSON] {
        var params = extra
        params[kind == .party ? "p_event_id" : "p_thread_id"] = .string(chatID.uuidString.lowercased())
        return params
    }

    // MARK: Laden

    /// Die neuesten Nachrichten. Ältere, schon geladene bleiben.
    func loadNewest() async {
        do {
            let page = try await fetch(before: nil)
            merge(page)
            if isLoading { hasOlder = page.count == Self.pageSize }
            loadFailed = false
        } catch {
            if messages.isEmpty { loadFailed = true }
        }
        isLoading = false
    }

    /// Beim Hochscrollen: die nächsten 50 davor.
    func loadOlder() async {
        guard hasOlder, !isLoadingOlder, let oldest = messages.first?.createdAt else { return }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        guard let page = try? await fetch(before: oldest) else { return }
        hasOlder = page.count == Self.pageSize
        merge(page)
    }

    private func fetch(before: Date?) async throws -> [ChatMessage] {
        guard !isSample else { return [] }
        return try await supabase.rpc(rpc("get_chat_messages"), params: scoped([
            "p_before": before.map { .string(Self.timestamp.string(from: $0)) } ?? .null,
            "p_limit": .integer(Self.pageSize),
        ])).execute().value
    }

    private func merge(_ page: [ChatMessage]) {
        var byID = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        for message in page { byID[message.id] = message }
        messages = byID.values.sorted { $0.createdAt < $1.createdAt }
    }

    private static let timestamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    // MARK: Live

    /// Läuft, bis die Aufgabe endet (der Chat schließt). Neue Nachricht: die neuesten neu
    /// laden (Namen und Blockierungen kommen vom Server). Reaktion: die Zahlen übernehmen.
    /// Gelöscht: die Nachricht entfernen. Die Rechte prüft Realtime über die RLS-Policy.
    func listen() async {
        guard !isSample else { return }
        let table = kind == .party ? "chat_messages" : "dm_messages"
        let channel = supabase.channel("\(table)-\(chatID.uuidString.lowercased())")
        let filter = RealtimePostgresFilter.eq(kind == .party ? "event_id" : "thread_id", value: chatID.uuidString.lowercased())
        let inserts = channel.postgresChange(InsertAction.self, schema: "public", table: table, filter: filter)
        let updates = channel.postgresChange(UpdateAction.self, schema: "public", table: table, filter: filter)
        // Löschungen lassen sich nicht filtern; sie tragen nur die ID.
        let deletes = channel.postgresChange(DeleteAction.self, schema: "public", table: table)
        do {
            try await channel.subscribeWithError()
        } catch {
            await supabase.removeChannel(channel)
            return
        }
        // Was zwischen dem ersten Laden und dem Verbinden kam.
        await loadNewest()

        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                for await _ in inserts {
                    await self.loadNewest()
                    await self.markRead()
                }
            }
            group.addTask { @MainActor in
                for await update in updates { self.apply(update.record) }
            }
            group.addTask { @MainActor in
                for await delete in deletes {
                    if let id = delete.oldRecord["id"]?.stringValue.flatMap(UUID.init(uuidString:)) {
                        self.messages.removeAll { $0.id == id }
                    }
                }
            }
        }
        await supabase.removeChannel(channel)
    }

    private func apply(_ record: [String: AnyJSON]) {
        guard let id = record["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
              let index = messages.firstIndex(where: { $0.id == id }),
              case let .object(counts)? = record["reaction_counts"] else { return }
        messages[index].reactionCounts = counts.compactMapValues { $0.intValue ?? $0.doubleValue.map(Int.init) }
    }

    // MARK: Aktionen

    func send(_ text: String) async throws {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        guard !isSample else { return }
        try await supabase.rpc(rpc("send_chat_message"), params: scoped(["p_body": .string(String(body.prefix(Self.maxLength)))])).execute()
        await loadNewest()
    }

    func delete(_ message: ChatMessage) async throws {
        messages.removeAll { $0.id == message.id }
        guard !isSample else { return }
        do {
            try await supabase.rpc(rpc("delete_chat_message"), params: ["p_message_id": message.id]).execute()
        } catch {
            merge([message])
            throw error
        }
    }

    /// Dieselbe Reaktion nochmal nimmt sie weg, wie bei Apple.
    func react(_ emoji: String, to message: ChatMessage) async throws {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        let new = message.myReaction == emoji ? nil : emoji
        // Sofort zeigen, der Server zählt danach richtig.
        var changed = messages[index]
        if let old = changed.myReaction { changed.reactionCounts[old, default: 1] -= 1 }
        if let new { changed.reactionCounts[new, default: 0] += 1 }
        changed.myReaction = new
        messages[index] = changed
        guard !isSample else { return }
        do {
            try await supabase.rpc(rpc("set_chat_reaction"), params: ReactionParams(pMessageID: message.id, pEmoji: new)).execute()
        } catch {
            if let index = messages.firstIndex(where: { $0.id == message.id }) { messages[index] = message }
            throw error
        }
    }

    enum ReportReason: String, CaseIterable {
        case spam, harassment, inappropriate, other

        var label: String {
            switch self {
            case .spam: "Spam"
            case .harassment: "Belästigung"
            case .inappropriate: "Unangemessene Inhalte"
            case .other: "Etwas anderes"
            }
        }
    }

    /// Der Server nimmt Absender, Party und Text selbst aus der Nachricht.
    func report(_ message: ChatMessage, reason: ReportReason) async throws {
        guard !isSample else { return }
        try await supabase.rpc(rpc("report_chat_message"), params: ReportParams(pMessageID: message.id, pReason: reason.rawValue)).execute()
    }

    /// Nach dem Blockieren sofort weg; der Server liefert sie ohnehin nicht mehr.
    func hideMessages(from sender: UUID) {
        messages.removeAll { $0.senderID == sender }
    }

    func setMuted(_ muted: Bool) async throws {
        guard !isSample else { return }
        try await supabase.rpc(rpc("set_chat_muted"), params: scoped(["p_muted": .bool(muted)])).execute()
    }

    /// Nur aus meinem Posteingang: keine Nachricht wird gelöscht. Öffnen holt ihn zurück.
    func hide() async throws {
        guard !isSample else { return }
        try await supabase.rpc(kind == .party ? "hide_chat" : "hide_dm", params: scoped()).execute()
    }

    func markRead() async {
        guard !isSample else { return }
        _ = try? await supabase.rpc(rpc("mark_chat_read"), params: scoped()).execute()
    }

    #if DEBUG
    /// Nur zum Ansehen im Simulator ohne Login (-uiPreviewChat).
    static let sampleMe = UUID(uuidString: "00000000-0000-4000-8000-000000000009")!

    static let sampleAvatars = ["Lena": "https://www.areuout.com/website/avatars/lena.jpg", "Max": "https://www.areuout.com/website/avatars/max.jpg", "Jonas": "https://www.areuout.com/website/avatars/jonas.jpg"]

    static func sample() -> PartyChatModel {
        let model = PartyChatModel(partyID: UUID())
        model.isSample = true
        model.isLoading = false
        let lena = UUID(), max = UUID()
        let now = Date()
        func message(_ sender: UUID, _ first: String, _ last: String, _ color: String, _ body: String, minutesAgo: Double, reactions: [String: Int] = [:], mine: String? = nil) -> ChatMessage {
            ChatMessage(id: UUID(), senderID: sender, firstname: first, lastname: last, avatarURL: Self.sampleAvatars[first], avatarColor: color,
                        body: body, reactionCounts: reactions, myReaction: mine, createdAt: now.addingTimeInterval(-minutesAgo * 60))
        }
        model.messages = [
            message(lena, "Lena", "S.", "#F27BA6", "Hey, freu mich schon richtig auf Samstag 🎉", minutesAgo: 1500),
            message(lena, "Lena", "S.", "#F27BA6", "Soll ich was mitbringen?", minutesAgo: 1499),
            message(sampleMe, "Jonas", "Weber", "#1E5CFF", "Gerne Chips oder was zu trinken", minutesAgo: 1490, reactions: ["👍": 2]),
            message(max, "Max", "B.", "#65C466", "Ich bring meine Boxen mit", minutesAgo: 42, reactions: ["❤️": 3, "‼️": 1], mine: "❤️"),
            message(max, "Max", "B.", "#65C466", "Ab wann kann man kommen?", minutesAgo: 41),
            message(sampleMe, "Jonas", "Weber", "#1E5CFF", "Ab 20 Uhr, vorher bauen wir noch auf. Klingelt einfach unten bei Weber.", minutesAgo: 5),
            message(sampleMe, "Jonas", "Weber", "#1E5CFF", "Bis dann!", minutesAgo: 4),
        ]
        return model
    }
    #endif
}

nonisolated private struct ReportParams: Encodable {
    let pMessageID: UUID
    let pReason: String

    enum CodingKeys: String, CodingKey {
        case pMessageID = "p_message_id"
        case pReason = "p_reason"
    }
}

/// p_emoji muss auch als null mitgehen, sonst findet PostgREST die Funktion nicht.
nonisolated private struct ReactionParams: Encodable {
    let pMessageID: UUID
    let pEmoji: String?

    enum CodingKeys: String, CodingKey {
        case pMessageID = "p_message_id"
        case pEmoji = "p_emoji"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pMessageID, forKey: .pMessageID)
        try container.encode(pEmoji, forKey: .pEmoji)
    }
}
