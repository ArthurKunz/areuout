import ImageIO
import SwiftUI
import UIKit

/// Lädt Bilder einmal, verkleinert sie auf die Größe, in der sie gezeigt werden, und merkt
/// sie sich (Tempo, Arthur 2026-12-11). Vorher lud jede Karte ihr Bild bei jedem Erscheinen
/// neu und entpackte es in voller Größe auf dem Hauptthread.
/// - Arbeitsspeicher: fertige, verkleinerte Bilder; ein Bild, das schon da ist, steht sofort da.
/// - Platte: die geladenen Dateien (URLCache), nach den Cache-Regeln des Servers.
/// - Lädt dieselbe Adresse gerade schon jemand, wartet man auf dieselbe Anfrage.
nonisolated final class ImagePipeline: @unchecked Sendable {
    static let shared = ImagePipeline()

    /// Längste Kante in Pixeln. Die Partybilder sind höchstens 1200 × 1600.
    enum Size: Int, Sendable {
        /// Avatare, Pins, kleine Vorschaubilder.
        case thumb = 360
        /// Karten in Reihen und im Profil.
        case card = 1000
        /// Große Einladungen, Kopf der Partyseite.
        case full = 1800
    }

    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private let lock = NSLock()
    private var running: [NSString: Task<UIImage?, Never>] = [:]

    private init() {
        memory.totalCostLimit = 160 * 1024 * 1024
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 400 * 1024 * 1024)
        session = URLSession(configuration: config)
    }

    private static func key(_ url: URL, _ size: Size) -> NSString {
        "\(size.rawValue)|\(url.absoluteString)" as NSString
    }

    /// Schon fertig im Speicher? Dann ohne Warten.
    func cached(_ url: URL?, _ size: Size) -> UIImage? {
        guard let url else { return nil }
        return memory.object(forKey: Self.key(url, size))
    }

    func image(_ url: URL, _ size: Size) async -> UIImage? {
        let key = Self.key(url, size)
        if let hit = memory.object(forKey: key) { return hit }
        let task: Task<UIImage?, Never> = lock.withLock {
            if let existing = running[key] { return existing }
            let session = session
            let new = Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let (data, response) = try? await session.data(from: url) else { return nil }
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
                return Self.downsample(data, maxPixels: size.rawValue)
            }
            running[key] = new
            return new
        }
        let result = await task.value
        lock.withLock { running[key] = nil }
        if let result {
            memory.setObject(result, forKey: key, cost: Self.cost(of: result))
        }
        return result
    }

    /// Lädt die Dateien schon im Hintergrund auf die Platte, ohne sie zu entpacken: wer danach
    /// scrollt, bekommt sie ohne Netz.
    func prefetch(_ urls: [URL?], limit: Int = 30) {
        let session = session
        for url in urls.compactMap({ $0 }).prefix(limit) {
            Task.detached(priority: .utility) {
                _ = try? await session.data(from: url)
            }
        }
    }

    /// Verkleinert beim Entpacken (ImageIO), außerhalb des Hauptthreads, und entpackt sofort,
    /// damit das Zeichnen nicht ruckelt.
    private static func downsample(_ data: Data, maxPixels: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    private static func cost(of image: UIImage) -> Int {
        guard let cg = image.cgImage else { return 1 }
        return cg.bytesPerRow * cg.height
    }
}

/// Ersatz für `AsyncImage` mit dem Zwischenspeicher oben: ein Bild, das schon geladen ist,
/// steht beim nächsten Erscheinen sofort da, ohne Platzhalter.
struct RemoteImage<Content: View, Placeholder: View>: View {
    let url: URL?
    let size: ImagePipeline.Size
    private let content: (Image) -> Content
    private let placeholder: () -> Placeholder
    @State private var loaded: Loaded?

    private struct Loaded {
        let url: URL
        let image: UIImage
    }

    init(
        url: URL?,
        size: ImagePipeline.Size = .card,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.size = size
        self.content = content
        self.placeholder = placeholder
    }

    private var image: UIImage? {
        if let loaded, loaded.url == url { return loaded.image }
        return ImagePipeline.shared.cached(url, size)
    }

    var body: some View {
        Group {
            if let image {
                content(Image(uiImage: image))
                    .transition(.opacity)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else { return }
            // Schon im Speicher: sofort zeigen. Aus dem Netz: weich einblenden statt aufploppen.
            let wasCached = ImagePipeline.shared.cached(url, size) != nil
            if let image = await ImagePipeline.shared.image(url, size) {
                if wasCached {
                    loaded = Loaded(url: url, image: image)
                } else {
                    withAnimation(.easeOut(duration: 0.3)) { loaded = Loaded(url: url, image: image) }
                }
            }
        }
    }
}

extension RemoteImage where Placeholder == EmptyView {
    init(url: URL?, size: ImagePipeline.Size = .card, @ViewBuilder content: @escaping (Image) -> Content) {
        self.init(url: url, size: size, content: content, placeholder: { EmptyView() })
    }
}
