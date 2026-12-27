import SwiftUI

// Bild für die Story: eine öffentliche Party als fertiges Hochformat-Bild (1080 × 1920).
// Private Partys haben das nicht, ihre Angaben gehören nicht in eine Story.

/// Das Bild selbst, 360 × 640 Punkte. Ohne Glas: das zeichnet ImageRenderer nicht.
private struct StoryCard: View {
    let detail: PartyDetail
    let image: UIImage?
    let color: Color

    static let size = CGSize(width: 360, height: 640)

    var body: some View {
        VStack(spacing: 0) {
            PartyHeroImage(image: image, background: color, height: 360)
            VStack(spacing: 8) {
                Text(detail.title)
                    .font(.system(size: 34, weight: .heavy))
                    .tracking(-0.7)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                Text(PartyFormat.longDay(detail.eventDate, allDay: detail.isAllDay == true))
                    .font(.system(size: 17, weight: .semibold))
                if let place = detail.organizerName ?? detail.location {
                    Text(place)
                        .font(.system(size: 16))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                }
                if !facts.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(facts, id: \.self) { fact in
                            Text(fact)
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(.white.opacity(0.16), in: Capsule())
                        }
                    }
                    .padding(.top, 6)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.top, -90)
            Spacer(minLength: 16)
            // Die unteren 250 Pixel belegt Instagram mit seinen Knöpfen.
            VStack(spacing: 4) {
                Image("LogoWordmark").resizable().scaledToFit().frame(height: 24)
                Text("Finde Partys in Leipzig")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.bottom, 84)
        }
        .foregroundStyle(.white)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(color)
        .clipped()
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }

    private var facts: [String] {
        [detail.price.map { PartyFormat.price($0) }, detail.minAge.map { "ab \($0)" }].compactMap { $0 }
    }
}

/// Zeigt das Bild vor dem Teilen. Den Link kopiert man dazu, für den Link-Sticker in der Story.
struct StoryShareSheet: View {
    let detail: PartyDetail
    let hero: PartyHero
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var rendered: UIImage?
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Group {
                    if let rendered {
                        Image(uiImage: rendered)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                            .cardBorder(cornerRadius: 26)
                            .accessibilityLabel("Bild für die Story: \(detail.title)")
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let rendered {
                    let picture = Image(uiImage: rendered)
                    ShareLink(item: picture, preview: SharePreview(detail.title, image: picture)) {
                        Text("Bild teilen")
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.appOnPrimaryButton)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Color.appPrimaryButton)
                    .buttonBorderShape(.capsule)
                    .controlSize(.extraLarge)
                }
                Button(action: copyLink) {
                    Label(copied ? "Kopiert" : "Link für den Sticker kopieren", systemImage: copied ? "checkmark" : "link")
                        .font(.subheadline.weight(.semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(Color(.label))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .background(Color.appBackground)
            .navigationTitle("Bild für die Story")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Schließen")
                }
            }
        }
        // Erst das Partybild, falls es noch lädt: sonst ginge eine graue Fläche in die Story.
        .task(id: hero.image) {
            await hero.load(detail.imageURL)
            render()
        }
    }

    private func render() {
        let renderer = ImageRenderer(content: StoryCard(detail: detail, image: hero.image, color: hero.color ?? Color(white: 0.17)))
        renderer.scale = 3
        renderer.isOpaque = true
        rendered = renderer.uiImage
    }

    private func copyLink() {
        UIPasteboard.general.url = url
        withAnimation(.snappy) { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.snappy) { copied = false }
        }
    }
}
