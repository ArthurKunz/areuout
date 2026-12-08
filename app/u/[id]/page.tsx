import type { Metadata } from 'next'
import AppLinkScreen from '@/features/landing/AppLinkScreen'

export const metadata: Metadata = {
  title: 'Ein Profil auf areuout',
  description: 'Öffne den Link mit der areuout-App.',
}

// The profile link of the iOS app. The user id in the path is not used here; the app reads
// it when the Universal Link opens there.
export default function ProfileLinkPage() {
  return (
    <AppLinkScreen
      title='Jemand auf areuout'
      text='Jemand hat dir sein Profil auf areuout geschickt. Öffne den Link auf deinem iPhone mit der areuout-App, um zu folgen.'
    />
  )
}
