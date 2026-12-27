import CoreImage
import SwiftUI
import UIKit

/// Das Partybild oben im Detail wie bei Apple Invites (Arthur 2026-12-08): unten geht es über
/// einen reinen Blur in die Farbe des Bildes über, und die Seite darunter trägt diese Farbe weiter.
@Observable
final class PartyHero {
    private(set) var image: UIImage?
    /// Abgedunkelte Durchschnittsfarbe des unteren Bildrands; nil, solange kein Bild da ist.
    private(set) var color: Color?
    private var loadedURL: URL?

    /// Farben schon geladener Bilder: dieselbe Party zeigt ihre Farbe sofort wieder (Tempo).
    private final class Tint {
        let color: Color?
        init(_ color: Color?) { self.color = color }
    }
    private static let tints = NSCache<NSURL, Tint>()

    /// Bild und Farbe, falls beides schon im Speicher ist: dann ohne Warten und ohne Einblenden.
    static func cached(_ url: URL?) -> (image: UIImage, color: Color?)? {
        guard let url, let image = ImagePipeline.shared.cached(url, .full),
              let tint = tints.object(forKey: url as NSURL) else { return nil }
        return (image, tint.color)
    }

    func load(_ url: URL?) async {
        guard let url, url != loadedURL else { return }
        if let hit = Self.cached(url) {
            image = hit.image
            color = hit.color
            loadedURL = url
            return
        }
        // Erst nach dem Laden merken: wird die Aufgabe abgebrochen, versucht es der nächste Aufruf.
        guard let loaded = await ImagePipeline.shared.image(url, .full) else { return }
        let tint = await Task.detached { Self.bottomColor(of: loaded) }.value
        // Inzwischen ein anderes Bild gewählt: das hier nicht mehr zeigen.
        guard !Task.isCancelled else { return }
        loadedURL = url
        Self.tints.setObject(Tint(tint), forKey: url as NSURL)
        image = loaded
        color = tint
    }

    /// Die Farbe eines weiteren Bildes im Karussell, damit die Seite beim Wischen mitgeht.
    static func tint(of url: URL) async -> Color? {
        if let tint = tints.object(forKey: url as NSURL) { return tint.color }
        guard let loaded = await ImagePipeline.shared.image(url, .full) else { return nil }
        let tint = await Task.detached { bottomColor(of: loaded) }.value
        tints.setObject(Tint(tint), forKey: url as NSURL)
        return tint
    }

    /// Ein Bild, das schon im Speicher ist (z. B. gerade in Erstellen gewählt).
    func use(_ loaded: UIImage) async {
        let tint = await Task.detached { Self.bottomColor(of: loaded) }.value
        guard !Task.isCancelled else { return }
        loadedURL = nil
        image = loaded
        color = tint
    }

    /// Einmal anlegen: ein CIContext ist teuer und darf von mehreren Threads benutzt werden.
    nonisolated private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    /// Mittelwert der unteren 25 % des Bildes, dunkel genug für weiße Schrift.
    nonisolated private static func bottomColor(of image: UIImage) -> Color? {
        guard let input = CIImage(image: image) else { return nil }
        let extent = input.extent
        // Core Image zählt von unten: der untere Streifen beginnt bei minY.
        let strip = CGRect(x: extent.minX, y: extent.minY, width: extent.width, height: extent.height * 0.25)
        guard let filter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: input,
            kCIInputExtentKey: CIVector(cgRect: strip),
        ]), let output = filter.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(
            output, toBitmap: &pixel, rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil
        )
        let average = UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                              blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return Color(hue: hue, saturation: min(saturation * 1.1, 0.85),
                     brightness: min(max(brightness * 0.6, 0.16), 0.38))
    }
}

/// Bild mit Blur-Übergang und Farbverlauf nach unten in `background`.
struct PartyHeroImage: View {
    let image: UIImage?
    let background: Color
    let height: CGFloat

    var body: some View {
        // Das Bild füllt die Fläche, bestimmt aber nicht die Breite der Seite.
        Color.appPlaceholder
            .frame(height: height)
            .overlay { layers }
            .clipped()
    }

    private var layers: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                // Nur Blur, ohne Farbe: dieselbe Aufnahme verschwommen, nach unten eingeblendet.
                Image(uiImage: image).resizable().scaledToFill()
                    .blur(radius: 28, opaque: true)
                    .mask(LinearGradient(stops: [
                        .init(color: .clear, location: 0.42),
                        .init(color: .black, location: 0.72),
                    ], startPoint: .top, endPoint: .bottom))
            }
            // Unten kommt die Farbe dazu und läuft in die Seite weiter. Sie ist schon vor dem
            // Bildende ganz deckend und steigt sanft an, sonst bleibt bei hellen Bildern eine
            // Kante zur Seite (Arthur 2026-12-18).
            LinearGradient(stops: [
                .init(color: background.opacity(0), location: 0.45),
                .init(color: background.opacity(0.12), location: 0.58),
                .init(color: background.opacity(0.35), location: 0.68),
                .init(color: background.opacity(0.62), location: 0.77),
                .init(color: background.opacity(0.85), location: 0.85),
                .init(color: background.opacity(0.97), location: 0.92),
                .init(color: background, location: 0.96),
            ], startPoint: .top, endPoint: .bottom)
        }
    }
}

extension EnvironmentValues {
    /// Füllung der Karten im Detail; auf der farbigen Seite durchscheinend wie bei Apple.
    @Entry var detailCardFill: Color = .appSurface
}
