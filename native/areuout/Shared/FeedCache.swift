import Foundation

/// Der letzte Stand der Partylisten, pro Konto auf dem Gerät (Tempo, Arthur 2026-12-11).
/// Partys, Explore und Profil zeigen ihn beim Öffnen sofort und laden dahinter neu; der
/// Ladekreis erscheint nur noch, wenn noch gar nichts da ist. Beim Abmelden wird alles gelöscht.
@MainActor
final class FeedCache {
    static let shared = FeedCache()

    nonisolated struct Snapshot: Codable {
        var explore: [PartySummary]?
        var mine: [PartySummary]?
        var hosted: [PartySummary]?
        var saved: [PartySummary]?
    }

    private var current = Snapshot()
    private var loadedFor: UUID?
    private var lastWrite: Task<Void, Never>?

    private init() {}

    /// Ohne Konto liegt der Stand unter dieser festen Kennung.
    private static let guest = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    private var user: UUID { supabase.auth.currentUser?.id ?? Self.guest }

    var snapshot: Snapshot {
        let user = user
        if loadedFor != user {
            current = Self.read(user) ?? Snapshot()
            loadedFor = user
        }
        return current
    }

    func update(_ change: (inout Snapshot) -> Void) {
        let user = user
        _ = snapshot
        change(&current)
        let copy = current
        // Nacheinander schreiben, damit nie ein älterer Stand einen neueren überholt.
        let previous = lastWrite
        lastWrite = Task.detached(priority: .utility) {
            await previous?.value
            Self.write(copy, for: user)
        }
    }

    func clear() {
        current = Snapshot()
        loadedFor = nil
        lastWrite?.cancel()
        try? FileManager.default.removeItem(at: Self.folder)
    }

    nonisolated private static var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "feeds")
    }

    nonisolated private static func file(for user: UUID) -> URL {
        folder.appending(path: "\(user.uuidString).json")
    }

    nonisolated private static func read(_ user: UUID) -> Snapshot? {
        guard let data = try? Data(contentsOf: file(for: user)) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    nonisolated private static func write(_ snapshot: Snapshot, for user: UUID) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(for: user), options: [.atomic, .completeFileProtection])
    }
}
