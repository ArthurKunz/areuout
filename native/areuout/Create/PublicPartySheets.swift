import PhotosUI
import SwiftUI

// Formular-Sheets für Tickets, Preise, Floors, Musik, Ablauf, weitere Bilder und die
// WhatsApp-Gruppe (Discovery Focus, Arthur 2026-12-17). Alles optional und seit
// 2026-12-18 bei privaten und öffentlichen Partys.

private func hint(_ text: String) -> some View {
    // Hinweise und Meldungen in den Sheets stehen mittig (Arthur 2026-12-18).
    Text(text).font(.footnote).foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
}

private func linkField(_ placeholder: String, text: Binding<String>) -> some View {
    TextField(placeholder, text: text)
        .keyboardType(.URL)
        .textContentType(.URL)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .capsuleField()
}

struct TicketLinkSheet: View {
    let draft: PartyDraft
    @State private var link = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        let url = PartyDraft.normalizedWebsite(link)
        EditorFrame(title: "Ticket-Link", canConfirm: url != nil, confirm: { draft.ticketURL = url }) {
            linkField("Link zum Ticketshop", text: $link).focused($isFocused)
            hint(!link.isEmpty && url == nil ? "Das sieht nicht nach einem Link aus." : "Auf der Party steht dann der Knopf „Tickets holen“.")
        }
        .onAppear {
            link = draft.ticketURL ?? ""
            isFocused = true
        }
    }
}

/// Early Bird, normaler Preis, Abendkasse und ein kurzer Hinweis. Jedes Feld darf leer bleiben.
/// Oben nur der Preis. Early Bird und Abendkasse kommen erst mit ＋ dazu, damit klar ist, dass
/// ein Preis reicht (Arthur 2026-12-18).
struct PricesSheet: View {
    let draft: PartyDraft
    @State private var early = ""
    @State private var regular = ""
    @State private var door = ""
    @State private var note = ""
    @State private var hasEarly = false
    @State private var hasDoor = false
    @FocusState private var focused: Field?

    private enum Field { case regular, early, door }

    var body: some View {
        let valid = [early, regular, door].allSatisfy { $0.isEmpty || Self.price($0) != nil }
        EditorFrame(title: "Eintritt", canConfirm: valid, confirm: apply) {
            FieldGroup {
                field("Preis", text: $regular, focus: .regular)
                if hasEarly {
                    field("Early Bird", text: $early, focus: .early) {
                        hasEarly = false
                        early = ""
                    }
                }
                if hasDoor {
                    field("Abendkasse", text: $door, focus: .door) {
                        hasDoor = false
                        door = ""
                    }
                }
                if !hasEarly {
                    AddEntryButton(title: "Early Bird", alignment: .leading) {
                        withAnimation(.snappy) { hasEarly = true }
                        focused = .early
                    }
                }
                if !hasDoor {
                    AddEntryButton(title: "Abendkasse", alignment: .leading) {
                        withAnimation(.snappy) { hasDoor = true }
                        focused = .door
                    }
                }
            }
            TextField("Hinweis, z. B. bis 23:00 frei", text: $note)
                .capsuleField()
                .onChange(of: note) { _, value in
                    if value.count > PartyDraft.Limits.priceNote { note = String(value.prefix(PartyDraft.Limits.priceNote)) }
                }
            hint(valid ? "0 heißt kostenlos." : "Preise in Euro, z. B. 5,50.")
        }
        .onAppear {
            early = Self.text(draft.priceEarly)
            regular = Self.text(draft.price)
            door = Self.text(draft.priceDoor)
            note = draft.priceNote ?? ""
            hasEarly = draft.priceEarly != nil
            hasDoor = draft.priceDoor != nil
            focused = .regular
        }
    }

    private func field(_ title: String, text: Binding<String>, focus: Field, remove: (() -> Void)? = nil) -> some View {
        HStack {
            Text(title)
            TextField("–", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                .focused($focused, equals: focus)
                .accessibilityLabel(title)
            Text("€").foregroundStyle(.secondary)
            if let remove {
                RemoveEntryButton(action: remove).padding(.trailing, -12)
            } else if hasEarly || hasDoor {
                // Platz wie das × der anderen Zeilen, damit die € untereinander stehen.
                Color.clear.frame(width: 44, height: 1).padding(.trailing, -12).accessibilityHidden(true)
            }
        }
    }

    private func apply() {
        draft.priceEarly = Self.price(early)
        draft.price = Self.price(regular)
        draft.priceDoor = Self.price(door)
        let trimmed = note.trimmingCharacters(in: .whitespaces)
        draft.priceNote = trimmed.isEmpty ? nil : trimmed
    }

    static func price(_ text: String) -> Double? {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == "." })
        guard parts.count <= 2, (parts.dropFirst().first?.count ?? 0) <= 2,
              let value = Double(text.replacingOccurrences(of: ",", with: ".")), (0...9999.99).contains(value) else { return nil }
        return value
    }

    static func text(_ price: Double?) -> String {
        price?.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE")).grouping(.never)) ?? ""
    }
}

/// Kurze Einträge untereinander (Floors, Musik). Leere Zeilen fallen beim Sichern weg.
struct TextListSheet: View {
    private struct Entry: Identifiable {
        let id = UUID()
        var text: String
    }

    let title: String
    let placeholder: String
    let values: [String]
    let save: ([String]) -> Void
    @State private var entries: [Entry] = []
    @FocusState private var focused: UUID?

    var body: some View {
        EditorFrame(title: title, confirm: {
            save(entries.map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        }) {
            FieldGroup {
                ForEach($entries) { $entry in
                    HStack {
                        TextField(placeholder, text: $entry.text)
                            .focused($focused, equals: entry.id)
                            .submitLabel(.next)
                            .onSubmit(add)
                            .onChange(of: entry.text) { _, value in
                                if value.count > PartyDraft.Limits.listEntry { entry.text = String(value.prefix(PartyDraft.Limits.listEntry)) }
                            }
                        RemoveEntryButton { entries.removeAll { $0.id == entry.id } }
                            .padding(.trailing, -12)
                    }
                }
                if entries.count < PartyDraft.Limits.listEntries { AddEntryButton(alignment: .leading, action: add) }
            }
        }
        .onAppear {
            entries = (values.isEmpty ? [""] : values).map { Entry(text: $0) }
            focused = entries.last?.id
        }
    }

    private func add() {
        guard entries.count < PartyDraft.Limits.listEntries else { return }
        let new = Entry(text: "")
        withAnimation(.snappy) { entries.append(new) }
        focused = new.id
    }
}

struct ScheduleSheet: View {
    private struct Entry: Identifiable {
        let id = UUID()
        var time: Date
        var title: String
    }

    let draft: PartyDraft
    @State private var entries: [Entry] = []

    var body: some View {
        let filled = entries.allSatisfy { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        let ordered = PartyDraft.scheduleIsOrdered(entries.map { Self.clock.string(from: $0.time) })
        let valid = filled && ordered
        EditorFrame(title: "Ablauf", canConfirm: valid, confirm: {
            draft.schedule = entries.map {
                PartyScheduleItem(time: Self.clock.string(from: $0.time), title: $0.title.trimmingCharacters(in: .whitespaces))
            }
        }) {
            ForEach($entries) { $entry in
                // Uhrzeit links und × rechts sitzen mit demselben Abstand oben, unten und
                // seitlich in der Kapsel: Kapsel in Kapsel, konzentrisch wie bei Apple.
                HStack(spacing: 12) {
                    DatePicker("Uhrzeit", selection: $entry.time, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .environment(\.timeZone, Self.berlin)
                        .environment(\.locale, Locale(identifier: "de_DE"))
                    TextField("z. B. Einlass", text: $entry.title)
                        .onChange(of: entry.title) { _, value in
                            if value.count > PartyDraft.Limits.scheduleTitle { entry.title = String(value.prefix(PartyDraft.Limits.scheduleTitle)) }
                        }
                    RemoveEntryButton(size: Self.chipHeight) { entries.removeAll { $0.id == entry.id } }
                }
                .padding(Self.inset)
                .background(Color.appSurface, in: Capsule())
            }
            if entries.count < PartyDraft.Limits.scheduleEntries { AddEntryButton(action: add) }
            if !filled {
                hint("Jeder Punkt braucht einen Text.")
            } else if !ordered {
                hint("Die Uhrzeiten müssen der Reihe nach gehen. Nach Mitternacht geht es mit dem nächsten Morgen weiter.")
            }
        }
        .onAppear {
            entries = draft.schedule.map { Entry(time: Self.clock.date(from: $0.time) ?? Date(), title: $0.title) }
            if entries.isEmpty { add() }
        }
    }

    private func add() {
        // Der nächste Punkt beginnt eine Stunde nach dem letzten, der erste beim Start der Party.
        let time = entries.last.map { $0.time.addingTimeInterval(3600) } ?? draft.start ?? Date()
        withAnimation(.snappy) { entries.append(Entry(time: time, title: "")) }
    }

    /// Höhe des Uhrzeit-Chips (kompakter DatePicker) und der Abstand ringsum.
    private static let chipHeight: CGFloat = 36
    private static let inset: CGFloat = 7

    private static let berlin = TimeZone(identifier: "Europe/Berlin")!
    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = berlin
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

private struct AddEntryButton: View {
    var title = "Hinzufügen"
    var alignment: Alignment = .center
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .foregroundStyle(Color(.label))
                .frame(maxWidth: .infinity, minHeight: 50, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct RemoveEntryButton: View {
    /// Tippfläche; im Ablauf so hoch wie der Uhrzeit-Chip, damit der Abstand ringsum gleich ist.
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button { withAnimation(.snappy) { action() } } label: {
            // Im Ablauf füllt der Kreis die ganze Fläche, damit er wie der Chip links sitzt.
            Image(systemName: "xmark.circle.fill")
                .font(size < 44 ? .system(size: size * 0.95) : .title3)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color(.label).opacity(0.5))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Entfernen")
    }
}

// MARK: Bilder

/// Bis zu vier weitere Bilder neben dem Titelbild, nur bei öffentlichen Partys.
struct MorePicturesCard: View {
    let draft: PartyDraft
    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        // Die Bilder laufen bis zum Rand der Karte und verschwinden erst dort.
        GlassCard(padding: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(draft.morePictures) { picture in
                        thumbnail(picture)
                            .frame(width: 84, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                Button { withAnimation(.snappy) { draft.morePictures.removeAll { $0.id == picture.id } } } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(.white, .black.opacity(0.5))
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Bild entfernen")
                            }
                    }
                    if draft.morePictures.count < PartyDraft.Limits.morePictures {
                        PhotosPicker(selection: $picked, maxSelectionCount: PartyDraft.Limits.morePictures - draft.morePictures.count, matching: .images) {
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(Color(.label).opacity(0.6))
                                .frame(width: 84, height: 112)
                                .background(Color(.label).opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .accessibilityLabel("Bilder hinzufügen")
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .padding(.vertical, 16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                          draft.morePictures.count < PartyDraft.Limits.morePictures else { continue }
                    withAnimation(.snappy) { draft.morePictures.append(.init(image: image, url: nil)) }
                }
            }
        }
    }

    @ViewBuilder
    private func thumbnail(_ picture: PartyDraft.Picture) -> some View {
        if let image = picture.image {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            RemoteImage(url: picture.url.flatMap { PartyFormView.pictureURL($0) }, size: .thumb) { $0.resizable().scaledToFill() } placeholder: { Color.appPlaceholder }
        }
    }
}

// MARK: WhatsApp

struct WhatsAppSheet: View {
    let draft: PartyDraft
    @State private var link = ""
    @State private var showHelp = false
    @FocusState private var isFocused: Bool

    var body: some View {
        let url = PartyDraft.whatsAppLink(link)
        EditorFrame(title: "WhatsApp-Gruppe", canConfirm: url != nil, confirm: {
            draft.whatsAppURL = url
            draft.whatsAppKnown = true
        }) {
            linkField("https://chat.whatsapp.com/…", text: $link).focused($isFocused)
            if !link.isEmpty && url == nil {
                Text(verbatim: "Das ist kein Gruppenlink. Er muss mit https://chat.whatsapp.com/ anfangen.")
                    .font(.footnote)
                    .foregroundStyle(Color.appDestructive)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
            } else {
                hint("Nur wer dabei ist, sieht den Link.")
            }
            Button { showHelp = true } label: {
                Label("Wie bekomme ich den Link?", systemImage: "questionmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.label))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $showHelp) { WhatsAppHelpSheet() }
        .onAppear {
            link = draft.whatsAppURL ?? ""
            isFocused = true
        }
    }
}

struct WhatsAppHelpSheet: View {
    private let steps = [
        "Öffne die Gruppe in WhatsApp.",
        "Tippe oben auf den Gruppennamen.",
        "Wähle „Per Link einladen“ und dann „Link kopieren“.",
        "Komm zurück zu areuout und füg den Link ein.",
    ]

    var body: some View {
        EditorFrame(title: "So bekommst du den Link") {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 14) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .frame(width: 38, height: 38)
                            .background(Color(.label).opacity(0.14), in: Circle())
                        Text(step).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(18)
            .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .presentationDetents([.medium])
    }
}
