import type { Metadata } from 'next'
import AppLinkScreen from '@/features/landing/AppLinkScreen'
import { createClient } from '@/lib/supabase/server'
import { isPartyOver } from '@/lib/utils'
import { partyWhen, preview } from '@/lib/linkPreview'

type Params = { id: string }

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const FALLBACK = preview({ title: 'Eine Party auf areuout', description: 'Öffne den Link mit der areuout-App.' })

// Der Gast-Link, den jeder in der App teilen kann. Die Vorschau zeigt immer das Partybild.
// Name und Zeit nur bei öffentlichen Partys: ein weitergeleiteter Link zu einer privaten
// Party verrät nicht, was wann ist. Nie die Adresse (siehe get_party_preview).
export async function generateMetadata({ params }: { params: Promise<Params> }): Promise<Metadata> {
  const { id } = await params
  if (!UUID.test(id)) return FALLBACK

  // Darf die Seite nie mitreißen: bei jedem Fehler die allgemeine Vorschau.
  try {
    const supabase = await createClient()
    const { data } = await supabase.rpc('get_party_preview', { p_event_id: id })
    const party = data?.[0]
    if (!party) return FALLBACK

    if (!party.is_public || !party.title || !party.event_date) {
      return preview({
        title: 'Eine private Party auf areuout',
        description: 'Öffne den Link mit der areuout-App.',
        image: party.background_url,
        appPath: `/p/${id}`,
      })
    }

    if (isPartyOver(party.event_date, party.ends_at)) {
      return preview({ title: `${party.title} – vorbei`, description: 'Diese Party ist vorbei.', image: party.background_url })
    }

    const about = party.description?.trim()
    return preview({
      title: party.title,
      description: about ? `${partyWhen(party.event_date)} · ${about.slice(0, 160)}` : partyWhen(party.event_date),
      image: party.background_url,
      appPath: `/p/${id}`,
    })
  } catch {
    return FALLBACK
  }
}

// The guest link of the iOS app. The app reads the party id when the Universal Link opens there.
export default function GuestLinkPage() {
  return (
    <AppLinkScreen
      title='Eine Party für dich'
      text='Jemand hat dir eine Party auf areuout geschickt. Öffne den Link auf deinem iPhone mit der areuout-App.'
    />
  )
}
