import type { Metadata } from 'next'
import AppLinkScreen from '@/features/landing/AppLinkScreen'
import { createClient } from '@/lib/supabase/server'
import { isPartyOver } from '@/lib/utils'
import { partyWhen, preview } from '@/lib/linkPreview'

type Params = { invite_code: string }

// Der Einladungslink ist das Herzstück der App — er beantwortet die Frage, mit der
// alles anfing: "Events sind unsichtbar, wenn du nicht in der richtigen Gruppe bist."
// Ohne das hier sah genau dieser Link in WhatsApp aus wie jeder andere: Titel und
// Beschreibung kamen aus dem Root-Layout, also "areuout — Entdecke und
// erstelle Partys für Studierende". Nicht der Partyname, nicht das Datum, kein Bild.
//
// Warum serverseitig: ein Vorschau-Crawler führt kein JavaScript aus.
//
// Die Party wird über get_party_by_invite_code gelesen, für anon freigegeben, auf den
// Code geschlüsselt.
export async function generateMetadata({ params }: { params: Promise<Params> }): Promise<Metadata> {
  const { invite_code } = await params

  // Diese Funktion darf unter keinen Umständen die Seite mitreißen. Wirft sie, liefert
  // Next einen Fehler statt der Einladung aus — und das ist die eine Route, bei der
  // das richtig weh tut. Deshalb faengt sie alles ab und faellt auf den Titel aus dem
  // Root-Layout zurueck, was genau der Zustand von vorher ist.
  try {
    const supabase = await createClient()
    const { data } = await supabase.rpc('get_party_by_invite_code', { p_invite_code: invite_code })
    const party = data?.[0]
    if (!party) return {}

    if (isPartyOver(party.event_date, party.ends_at)) {
      return preview({ title: `${party.title} – vorbei`, description: 'Diese Party ist vorbei.', image: party.background_url })
    }

    // Bewusst OHNE Adresse. Die Vorschau erscheint in fremden Chatverläufen und in
    // Benachrichtigungen auf gesperrten Bildschirmen; die Wohnung von jemandem gehört
    // dort nicht hin.
    const about = party.description?.trim()
    return preview({
      title: party.title,
      description: about ? `${partyWhen(party.event_date)} · ${about.slice(0, 160)}` : partyWhen(party.event_date),
      image: party.background_url,
      appPath: `/e/${invite_code}`,
    })
  } catch {
    return {}
  }
}

// Seit die Web-App abgeschaltet ist (2026-12-08), zeigt die Seite selbst keine Party mehr,
// nur noch den Weg in die App. Die Vorschau oben bleibt: sie ist das, was im Chat erscheint.
export default function InvitePage() {
  return (
    <AppLinkScreen
      title='Du bist eingeladen'
      text='Jemand hat dich zu einer Party auf areuout eingeladen. Öffne den Link auf deinem iPhone mit der areuout-App.'
    />
  )
}
