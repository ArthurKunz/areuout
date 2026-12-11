import Supabase
import SwiftUI

/// Die andere Person einer Direktnachricht (get_dm_thread).
struct ChatPartner: Equatable {
    let userID: UUID
    let firstname: String?
    let lastname: String?
    let avatarURL: String?
    let avatarColor: String?
    /// false, wenn ihr keine Freunde mehr seid: der Verlauf bleibt lesbar.
    let canSend: Bool

    var name: String { [firstname, lastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }
}

/// Chat einer Party wie Apples Nachrichten-App (Chat Plan 2a, Arthur 2026-12-05): das
/// Party-Bild leicht abgedunkelt als Hintergrund, oben Bild und Titel, links graue
/// Glas-Blasen der anderen mit Name und Bild, rechts die eigenen neutral weiß.
/// Mit `partner` eine Direktnachricht: oben Bild und Name der Person, keine Namen über
/// den Blasen, und ohne Freundschaft statt der Eingabe ein kurzer Hinweis.
struct PartyChatView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var model: PartyChatModel
    let title: String
    let subtitle: String?
    let imageURL: URL?
    let myUserID: UUID?
    let partner: ChatPartner?
    @State private var isMuted: Bool

    @State private var text = ""
    @State private var isSending = false
    @State private var selected: UUID?
    @State private var askDelete: ChatMessage?
    @State private var askReport: ChatMessage?
    @State private var askBlock: ChatMessage?
    @State private var askHide = false
    /// Profil des Absenders (Arthur 2026-12-07: fremde Profile auch aus dem Chat).
    @State private var shownProfile: UUID?
    @State private var notice: (title: String, message: String)?
    @State private var errorMessage: String?
    @FocusState private var isTyping: Bool

    init(model: PartyChatModel, title: String, subtitle: String?, imageURL: URL?, myUserID: UUID?, isMuted: Bool = false, partner: ChatPartner? = nil) {
        _isMuted = State(initialValue: isMuted)
        _model = State(initialValue: model)
        self.title = title
        self.subtitle = subtitle
        self.imageURL = imageURL
        self.myUserID = myUserID
        self.partner = partner
    }

    var body: some View {
        messageList
            .safeAreaBar(edge: .top) { header }
            .safeAreaBar(edge: .bottom) { inputBar }
            .background { background }
            // Auf dem Foto immer hell auf dunkel, wie Apples Chats mit Hintergrund.
            .environment(\.colorScheme, .dark)
            .task {
                await model.loadNewest()
                await model.markRead()
            }
            .task { await model.listen() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await model.loadNewest(); await model.markRead() } }
            }
            // Solange der Chat offen ist, keine Banner für ihn (PushManager).
            .onAppear { PushManager.shared.openChatID = model.chatID }
            .onDisappear {
                if PushManager.shared.openChatID == model.chatID { PushManager.shared.openChatID = nil }
                Task { await model.markRead() }
            }
            .motion(.snappy, value: selected)
            .sensoryFeedback(.impact(weight: .medium), trigger: selected) { _, new in new != nil }
            .profileSheet(user: $shownProfile)
            .environment(\.openDMPartner, partner?.userID)
            .alert("Nachricht löschen?", isPresented: Binding(get: { askDelete != nil }, set: { if !$0 { askDelete = nil } })) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    if let message = askDelete { Task { await delete(message) } }
                }
            } message: {
                Text(partner == nil ? "Sie verschwindet für alle im Chat." : "Sie verschwindet für euch beide.")
            }
            // Dieselben Gründe wie beim Melden einer Party, ohne `Ich bin der Veranstalter`.
            .alert("Weshalb meldest du die Nachricht?", isPresented: Binding(get: { askReport != nil }, set: { if !$0 { askReport = nil } })) {
                ForEach(PartyChatModel.ReportReason.allCases, id: \.self) { reason in
                    Button(reason.label, role: .destructive) {
                        if let message = askReport { Task { await report(message, reason) } }
                    }
                }
                Button("Abbrechen", role: .cancel) {}
            }
            .alert("\(askBlock?.name ?? "Person") blockieren?", isPresented: Binding(get: { askBlock != nil }, set: { if !$0 { askBlock = nil } })) {
                Button("Abbrechen", role: .cancel) {}
                Button("Blockieren", role: .destructive) {
                    if let message = askBlock { Task { await block(message) } }
                }
            } message: {
                Text("Ihr seht gegenseitig keine Partys und Nachrichten mehr, und eure Zusagen und Anfragen untereinander werden entfernt. Unter Profil, Einstellungen, Blockierte Personen kannst du das rückgängig machen.")
            }
            .alert("Chat löschen?", isPresented: $askHide) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) { Task { await hide() } }
            } message: {
                Text(partner == nil
                     ? "Der Chat verschwindet aus deinen Chats und schickt dir keine Mitteilungen mehr. Die Nachrichten bleiben für alle anderen. Über die Party kannst du jederzeit wieder beitreten."
                     : "Der Chat verschwindet aus deinen Chats, bis eine neue Nachricht kommt. Die Nachrichten bleiben erhalten.")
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

    // MARK: Hintergrund und Kopf

    @ViewBuilder
    private var background: some View {
        if partner != nil {
            LinearGradient(colors: [Color(white: 0.16), Color(white: 0.04)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        } else {
            partyBackground
        }
    }

    private var partyBackground: some View {
        Color.black
            .overlay {
                RemoteImage(url: imageURL, size: .card) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color(white: 0.12)
                }
            }
            .overlay(Color.black.opacity(0.4))
            .clipped()
            .ignoresSafeArea()
    }

    private var header: some View {
        ZStack(alignment: .top) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Zurück")
                Spacer()
                // Stummschalten und Chat löschen (Arthur, 2026-12-08).
                Menu {
                    Button { Task { await toggleMute() } } label: {
                        Label(isMuted ? "Mitteilungen einschalten" : "Stummschalten",
                              systemImage: isMuted ? "bell.fill" : "bell.slash.fill")
                    }
                    Button(role: .destructive) { askHide = true } label: {
                        Label("Chat löschen", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Mehr")
            }

            // Wie bei Apple: das Bild rund, darunter der Name in einer Glas-Kapsel.
            VStack(spacing: -6) {
                headerImage
                    .frame(width: 52, height: 52)
                    .clipShape(Circle())
                    .zIndex(1)
                VStack(spacing: 0) {
                    Text(title)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .glassEffect(.regular, in: Capsule())
                .frame(maxWidth: 220)
            }
            .accessibilityElement(children: .combine)
            // Direktnachricht: ein Tipp auf Bild oder Name öffnet das Profil.
            .contentShape(Rectangle())
            .onTapGesture { if let partner { shownProfile = partner.userID } }
            .accessibilityAddTraits(partner == nil ? [] : .isButton)
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var headerImage: some View {
        if let partner {
            AvatarView(
                url: partner.avatarURL,
                color: partner.avatarColor ?? "#C4C4C6",
                initials: FullName.initials(first: partner.firstname, last: partner.lastname),
                size: 52
            )
        } else {
            Color(white: 0.2)
                .overlay {
                    RemoteImage(url: imageURL, size: .thumb) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: "party.popper.fill").foregroundStyle(.secondary)
                    }
                }
        }
    }

    // MARK: Nachrichten

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // Auch direkt nacheinander geschriebene Nachrichten haben etwas Luft (Arthur 2026-12-05).
                LazyVStack(spacing: 4) {
                    if model.hasOlder {
                        ProgressView()
                            .padding(.vertical, 12)
                            .onAppear { Task { await model.loadOlder() } }
                    }
                    ForEach(Array(model.messages.enumerated()), id: \.element.id) { index, message in
                        row(index: index, message: message)
                            .id(message.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                // Ein Tipp daneben schließt die Reaktionen.
                .contentShape(Rectangle())
                .onTapGesture { selected = nil }
            }
            // Wenige Nachrichten stehen oben und füllen den Chat nach unten auf; ist er länger
            // als der Bildschirm, öffnet er unten bei der neuesten (Arthur 2026-12-05).
            .defaultScrollAnchor(.top, for: .alignment)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            .overlay { emptyState }
            // Reaktionen und Menü liegen über dem ganzen Chat, nicht in der Liste: dort nimmt
            // iOS keine Tipps außerhalb des Inhalts an (Kopieren und Löschen gingen nicht).
            .overlayPreferenceValue(SelectedBubbleKey.self) { anchor in selectionMenu(anchor) }
            .onChange(of: model.messages.last?.id) { _, last in
                guard let last else { return }
                withAnimation(.smooth) { proxy.scrollTo(last, anchor: .bottom) }
            }
            .onChange(of: isTyping) { _, typing in
                guard typing, let last = model.messages.last?.id else { return }
                withAnimation(.smooth) { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.isLoading {
            ProgressView()
        } else if model.loadFailed {
            ContentUnavailableView {
                Label("Nicht geladen", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Der Chat konnte nicht geladen werden.")
            } actions: {
                Button("Nochmal versuchen") { Task { await model.loadNewest() } }
            }
        } else if model.messages.isEmpty {
            ContentUnavailableView(
                "Noch keine Nachrichten",
                systemImage: "bubble.left.and.bubble.right",
                description: Text(partner.map { "Schreib \($0.firstname ?? "ihr") die erste Nachricht." } ?? "Schreib als Erstes etwas in den Chat.")
            )
        }
    }

    private func row(index: Int, message: ChatMessage) -> some View {
        let messages = model.messages
        let previous = index > 0 ? messages[index - 1] : nil
        let next = index + 1 < messages.count ? messages[index + 1] : nil
        let showsTime = ChatFormat.startsNewBlock(message, after: previous)
        let startsGroup = showsTime || previous?.senderID != message.senderID
        let endsGroup = next == nil || ChatFormat.startsNewBlock(next!, after: message) || next?.senderID != message.senderID
        let isMine = message.senderID == myUserID
        let isDimmed = selected != nil && selected != message.id

        return VStack(spacing: 2) {
            if showsTime {
                Text(ChatFormat.separator(message.createdAt))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.top, index == 0 ? 4 : 16)
                    .padding(.bottom, 6)
            }
            if startsGroup, !isMine, partner == nil {
                Text(message.name)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 36 + 12)
                    .padding(.top, showsTime ? 0 : 8)
            }
            HStack(alignment: .bottom, spacing: 8) {
                if isMine {
                    Spacer(minLength: 56)
                } else {
                    // Das Profilbild steht neben der letzten Blase einer Reihe.
                    if endsGroup {
                        Button { shownProfile = message.senderID } label: {
                            AvatarView(
                                url: message.avatarURL,
                                color: message.avatarColor ?? "#C4C4C6",
                                initials: FullName.initials(first: message.firstname, last: message.lastname),
                                size: 28
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Profil von \(message.name)")
                    } else {
                        Color.clear.frame(width: 28, height: 1)
                    }
                }
                ChatBubble(
                    message: message,
                    isMine: isMine,
                    hasTail: endsGroup,
                    isSelected: selected == message.id,
                    select: { selected = message.id; isTyping = false }
                )
                if !isMine { Spacer(minLength: 56) }
            }
            .padding(.top, startsGroup && (isMine || partner != nil) && !showsTime ? 8 : 0)
        }
        .opacity(isDimmed ? 0.35 : 1)
        .blur(radius: isDimmed ? 2 : 0)
        // Ein Tipp auf eine abgedunkelte Nachricht schließt nur die Auswahl.
        .allowsHitTesting(!isDimmed)
    }

    /// Über der gewählten Blase die sechs Reaktionen, darunter Kopieren und (eigene) Löschen.
    /// Bleibt immer ganz im Bild.
    @ViewBuilder
    private func selectionMenu(_ anchor: Anchor<CGRect>?) -> some View {
        if let anchor, let message = model.messages.first(where: { $0.id == selected }) {
            GeometryReader { proxy in
                let rect = proxy[anchor]
                let isMine = message.senderID == myUserID
                let width = proxy.size.width
                let barX = clamp(isMine ? rect.maxX - ReactionBar.size.width / 2 : rect.minX + ReactionBar.size.width / 2,
                                 half: ReactionBar.size.width / 2, in: width)
                let actionsHeight = ChatActions.height(rows: isMine ? 2 : 4)
                let actionsX = clamp(isMine ? rect.maxX - ChatActions.width / 2 : rect.minX + ChatActions.width / 2,
                                     half: ChatActions.width / 2, in: width)
                ZStack {
                    ReactionBar(current: message.myReaction) { emoji in
                        selected = nil
                        Task { await react(emoji, to: message) }
                    }
                    .position(x: barX, y: max(ReactionBar.size.height / 2, rect.minY - 8 - ReactionBar.size.height / 2))
                    .transition(.scale(scale: 0.6, anchor: isMine ? .bottomTrailing : .bottomLeading).combined(with: .opacity))

                    ChatActions(
                        copy: {
                            UIPasteboard.general.string = message.body
                            selected = nil
                        },
                        profile: isMine ? nil : {
                            selected = nil
                            shownProfile = message.senderID
                        },
                        report: isMine ? nil : {
                            selected = nil
                            askReport = message
                        },
                        block: isMine ? nil : {
                            selected = nil
                            askBlock = message
                        },
                        delete: isMine ? {
                            selected = nil
                            askDelete = message
                        } : nil
                    )
                    .position(x: actionsX, y: min(proxy.size.height - actionsHeight / 2, rect.maxY + 8 + actionsHeight / 2))
                    .transition(.scale(scale: 0.6, anchor: isMine ? .topTrailing : .topLeading).combined(with: .opacity))
                }
            }
        }
    }

    private func clamp(_ x: CGFloat, half: CGFloat, in width: CGFloat) -> CGFloat {
        min(max(x, half + 8), width - half - 8)
    }

    // MARK: Eingabe

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    @ViewBuilder
    private var inputBar: some View {
        if let partner, !partner.canSend {
            Text("Ihr seid keine Freunde mehr. Ihr könnt den Verlauf lesen, aber nicht mehr schreiben.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.vertical, 12)
        } else {
            textInput
        }
    }

    private var textInput: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Nachricht", text: $text, axis: .vertical)
                .lineLimit(1...6)
                .focused($isTyping)
                .padding(.leading, 16)
                .padding(.vertical, 11)
                .onChange(of: text) { _, new in
                    if new.count > PartyChatModel.maxLength { text = String(new.prefix(PartyChatModel.maxLength)) }
                }
            if canSend {
                Button { Task { await send() } } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.appOnPrimaryButton)
                        .frame(width: 32, height: 32)
                        .background(Color.appPrimaryButton, in: Circle())
                }
                .padding(.trailing, 5)
                .padding(.bottom, 5)
                .accessibilityLabel("Senden")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(minHeight: 44)
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .motion(.snappy, value: canSend)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    // MARK: Aktionen

    private func send() async {
        let draft = text
        text = ""
        isSending = true
        defer { isSending = false }
        do {
            try await model.send(draft)
        } catch {
            text = draft
            // Der Wortfilter und die Länge sagen selbst, was nicht geht (22023).
            if let error = error as? PostgrestError, error.code == "22023" {
                errorMessage = error.message
            } else {
                errorMessage = "Deine Nachricht konnte nicht gesendet werden."
            }
        }
    }

    private func toggleMute() async {
        let muted = !isMuted
        isMuted = muted
        do {
            try await model.setMuted(muted)
        } catch {
            isMuted = !muted
            errorMessage = muted ? "Der Chat konnte nicht stummgeschaltet werden." : "Die Mitteilungen konnten nicht eingeschaltet werden."
        }
    }

    private func hide() async {
        do {
            try await model.hide()
            dismiss()
        } catch {
            errorMessage = "Der Chat konnte nicht gelöscht werden."
        }
    }

    private func report(_ message: ChatMessage, _ reason: PartyChatModel.ReportReason) async {
        do {
            try await model.report(message, reason: reason)
            notice = ("Danke für deine Meldung", "Wir sehen sie uns innerhalb von 24 Stunden an. Die gemeldete Person erfährt nicht, dass die Meldung von dir kommt.")
        } catch {
            errorMessage = "Deine Meldung konnte nicht gesendet werden."
        }
    }

    private func block(_ message: ChatMessage) async {
        do {
            try await Participation.block(message.senderID)
            model.hideMessages(from: message.senderID)
            // Eine Direktnachricht ist nach dem Blockieren für beide weg.
            if partner != nil { dismiss() }
        } catch {
            errorMessage = "\(message.name.isEmpty ? "Die Person" : message.name) konnte nicht blockiert werden."
        }
    }

    private func react(_ emoji: String, to message: ChatMessage) async {
        do {
            try await model.react(emoji, to: message)
        } catch {
            errorMessage = "Deine Reaktion konnte nicht gespeichert werden."
        }
    }

    private func delete(_ message: ChatMessage) async {
        do {
            try await model.delete(message)
        } catch {
            errorMessage = "Die Nachricht konnte nicht gelöscht werden."
        }
    }
}

// MARK: Blase

/// Wo die gewählte Blase steht, für Reaktionen und Menü über dem Chat.
private struct SelectedBubbleKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Eine Blase mit Schwänzchen an der letzten einer Reihe. Langes Drücken wählt sie aus:
/// darüber die sechs Reaktionen, darunter Kopieren und Löschen, wie bei Apple.
private struct ChatBubble: View {
    let message: ChatMessage
    let isMine: Bool
    let hasTail: Bool
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        let shape = BubbleShape(hasTail: hasTail, isMine: isMine)
        Text(message.body)
            .font(.body)
            .foregroundStyle(isMine ? Color.appOnPrimaryButton : .white)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            // Platz für das Schwänzchen auf der eigenen Seite.
            .padding(isMine ? .trailing : .leading, BubbleShape.tail)
            .background {
                if isMine {
                    shape.fill(Color.appPrimaryButton)
                } else {
                    Color.clear.glassEffect(.regular, in: shape)
                }
            }
            .contentShape(shape)
            .onLongPressGesture(minimumDuration: 0.3) { select() }
            .scaleEffect(isSelected ? 1.03 : 1)
            .anchorPreference(key: SelectedBubbleKey.self, value: .bounds) { isSelected ? $0 : nil }
            .overlay(alignment: isMine ? .topLeading : .topTrailing) {
                if !message.reactions.isEmpty {
                    ReactionBadge(message: message)
                        .offset(x: isMine ? -10 : 10, y: -14)
                }
            }
            .padding(.top, message.reactions.isEmpty ? 0 : 14)
            .accessibilityAction(named: "Reagieren") { select() }
    }
}

/// Kopieren und, bei eigenen Nachrichten, Löschen.
private struct ChatActions: View {
    static let width: CGFloat = 200
    /// 44 pt pro Zeile, dazwischen je eine Trennlinie.
    static func height(rows: Int) -> CGFloat { CGFloat(rows) * 44 + CGFloat(rows - 1) }

    let copy: () -> Void
    /// Fremde Nachrichten: Profil des Absenders.
    let profile: (() -> Void)?
    /// Fremde Nachrichten: melden und den Absender blockieren. Eigene: löschen.
    let report: (() -> Void)?
    let block: (() -> Void)?
    let delete: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            row("Kopieren", icon: "doc.on.doc", action: copy)
            if let profile {
                Divider()
                row("Profil ansehen", icon: "person.crop.circle", action: profile)
            }
            if let report {
                Divider()
                row("Melden", icon: "exclamationmark.bubble", isDestructive: true, action: report)
            }
            if let block {
                Divider()
                row("Blockieren", icon: "hand.raised", isDestructive: true, action: block)
            }
            if let delete {
                Divider()
                row("Löschen", icon: "trash", isDestructive: true, action: delete)
            }
        }
        .foregroundStyle(.white)
        .frame(width: Self.width)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .fixedSize()
    }

    private func row(_ title: String, icon: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(role: isDestructive ? .destructive : nil, action: action) {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .frame(height: 44)
        }
        .foregroundStyle(isDestructive ? Color.appDestructive : .white)
    }
}

/// Die sechs Reaktionen in einer Glas-Kapsel; die eigene ist hinterlegt.
private struct ReactionBar: View {
    /// 6 × 40 pt, 5 × 2 pt Abstand, 4 pt Rand.
    static let size = CGSize(width: 6 * 40 + 5 * 2 + 8, height: 48)
    let current: String?
    let react: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PartyChatModel.emojis, id: \.self) { emoji in
                Button { react(emoji) } label: {
                    Text(emoji)
                        .font(.system(size: 24))
                        .frame(width: 40, height: 40)
                        .background(current == emoji ? Color.white.opacity(0.25) : .clear, in: Circle())
                }
                .accessibilityLabel(current == emoji ? "\(emoji) entfernen" : emoji)
            }
        }
        .padding(4)
        .glassEffect(.regular, in: Capsule())
        .fixedSize()
    }
}

/// Die Reaktionen an der Blase: bis zu drei Emojis, ab zwei Reaktionen mit Zahl. Nur Zahlen,
/// keine Namen (Chat Plan: öffentliche Partys).
private struct ReactionBadge: View {
    let message: ChatMessage

    var body: some View {
        let reactions = message.reactions
        let total = reactions.reduce(0) { $0 + $1.count }
        HStack(spacing: 1) {
            ForEach(reactions.prefix(3), id: \.emoji) { reaction in
                Text(reaction.emoji).font(.system(size: 13))
            }
            if total > 1 {
                Text("\(total)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.leading, 2)
            }
        }
        .padding(.horizontal, 7)
        .frame(height: 26)
        .glassEffect(message.myReaction == nil ? .regular : .regular.tint(.white.opacity(0.35)), in: Capsule())
        .fixedSize()
        .accessibilityLabel(reactions.map { "\($0.emoji) \($0.count)" }.joined(separator: ", "))
    }
}

/// Abgerundete Blase; mit Schwänzchen unten an der eigenen Seite (rechts für die eigenen).
struct BubbleShape: Shape {
    static let tail: CGFloat = 6
    var hasTail: Bool
    var isMine: Bool

    func path(in rect: CGRect) -> Path {
        let t = Self.tail
        let body = CGRect(x: rect.minX + (isMine ? 0 : t), y: rect.minY, width: rect.width - t, height: rect.height)
        let radius = min(18, body.height / 2)
        var path = Path(roundedRect: body, cornerRadius: radius, style: .continuous)
        guard hasTail else { return path }

        // Für die eigene (rechte) Seite gezeichnet, für die anderen gespiegelt.
        let w = rect.width, h = rect.height, edge = w - t
        var tail = Path()
        tail.move(to: CGPoint(x: edge - 10, y: h - 1))
        tail.addLine(to: CGPoint(x: edge - 10, y: h - 16))
        tail.addLine(to: CGPoint(x: edge, y: h - 16))
        tail.addCurve(to: CGPoint(x: w, y: h), control1: CGPoint(x: edge, y: h - 5), control2: CGPoint(x: w - 1, y: h - 0.5))
        tail.addCurve(to: CGPoint(x: edge - 10, y: h - 1), control1: CGPoint(x: w - 4, y: h + 0.5), control2: CGPoint(x: edge - 4, y: h - 3))
        tail.closeSubpath()
        if !isMine {
            tail = tail.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0))
        }
        path = path.union(tail.offsetBy(dx: rect.minX, dy: rect.minY))
        return path
    }
}

// MARK: Zeit

enum ChatFormat {
    private static let berlin = TimeZone(identifier: "Europe/Berlin")!
    /// Nach so langer Pause steht die Zeit wieder zwischen den Nachrichten.
    private static let gap: TimeInterval = 15 * 60

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.timeZone = berlin
        formatter.dateFormat = format
        return formatter
    }

    private static let clock = formatter("HH:mm")
    private static let weekday = formatter("EEEE")
    private static let day = formatter("EE, d. MMM")

    static func startsNewBlock(_ message: ChatMessage, after previous: ChatMessage?) -> Bool {
        guard let previous else { return true }
        return message.createdAt.timeIntervalSince(previous.createdAt) > gap
    }

    /// `Heute 16:40`, `Gestern 20:15`, `Donnerstag 18:00` oder `Sa., 5. Dez. 16:40`.
    static func separator(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        let time = clock.string(from: date)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: Date())).day ?? 0
        switch days {
        case 0: return "Heute \(time)"
        case 1: return "Gestern \(time)"
        case 2..<7: return "\(weekday.string(from: date)) \(time)"
        default: return "\(day.string(from: date)) \(time)"
        }
    }
}
