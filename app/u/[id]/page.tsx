import type { Metadata } from 'next'
import AppLinkScreen from '@/features/landing/AppLinkScreen'
import { createClient } from '@/lib/supabase/server'
import { preview } from '@/lib/linkPreview'

type Params = { id: string }

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const FALLBACK = preview({ title: 'Ein Profil auf areuout', description: 'Öffne den Link mit der areuout-App.' })

// Der Profil-Link. Die Vorschau zeigt nur Vorname und Profilbild (get_profile_preview).
export async function generateMetadata({ params }: { params: Promise<Params> }): Promise<Metadata> {
  const { id } = await params
  if (!UUID.test(id)) return FALLBACK

  try {
    const supabase = await createClient()
    const { data } = await supabase.rpc('get_profile_preview', { p_user_id: id })
    const name = data?.[0]?.firstname?.trim()
    if (!name) return FALLBACK

    return preview({
      title: `${name} auf areuout`,
      description: 'Schau dir das Profil in der areuout-App an.',
      image: data?.[0]?.avatar_url,
      smallImage: true,
    })
  } catch {
    return FALLBACK
  }
}

// The profile link of the iOS app. The app reads the user id when the Universal Link opens there.
export default function ProfileLinkPage() {
  return (
    <AppLinkScreen
      title='Jemand auf areuout'
      text='Jemand hat dir sein Profil auf areuout geschickt. Öffne den Link auf deinem iPhone mit der areuout-App, um zu folgen.'
    />
  )
}
