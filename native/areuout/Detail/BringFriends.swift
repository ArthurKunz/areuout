import SwiftUI

/// Der Text, der mit einem Party-Link mitgeht. Ohne Ort: der Chat, in dem er landet, ist fremd.
enum PartyShare {
    static func message(_ detail: PartyDetail, isHost: Bool) -> Text {
        let when = PartyFormat.longDay(detail.eventDate, allDay: detail.isAllDay == true)
        return Text(isHost ? "Ich lade dich ein: \(detail.title), \(when). Sag kurz zu:" : "Kommst du mit? \(detail.title), \(when)")
    }
}

extension View {
    /// Zählt nur, dass geteilt wurde, nicht was und nicht von wem.
    func countsShare() -> some View {
        simultaneousGesture(TapGesture().onEnded { Growth.count(.share) })
    }
}

/// Direkt nach `Ich bin dabei` bei einer öffentlichen Party: allein geht kaum jemand feiern.
/// Kommt einmal pro Party, statt der Frage nach dem Kalender, die hier mit drin ist.
struct BringFriendsSheet: View {
    let detail: PartyDetail
    let url: URL
    let addToCalendar: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            SheetTitle(text: "Du bist dabei. Wer kommt mit?", subtitle: "Schick \(detail.title) an deine Freunde oder in eure Gruppe.")
                .padding(.bottom, 8)
            ShareLink(item: url, message: PartyShare.message(detail, isHost: false)) {
                Label("Freunde fragen", systemImage: "paperplane.fill")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.appOnPrimaryButton)
                    .frame(maxWidth: .infinity)
            }
            .countsShare()
            .buttonStyle(.glassProminent)
            .tint(Color.appPrimaryButton)
            .buttonBorderShape(.capsule)
            .controlSize(.extraLarge)
            Button {
                dismiss()
                addToCalendar()
            } label: {
                Label("In den Kalender", systemImage: "calendar.badge.plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.label))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.top, 36)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(300), .medium])
        .presentationDragIndicator(.visible)
    }
}
