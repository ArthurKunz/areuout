import type { Metadata } from 'next'
import AppLinkScreen from '@/features/landing/AppLinkScreen'

export const metadata: Metadata = {
  title: 'Eine Party auf areuout',
  description: 'Öffne den Link mit der areuout-App.',
}

// The guest link of the iOS app. The party id in the path is not used here; the app reads
// it when the Universal Link opens there.
export default function GuestLinkPage() {
  return (
    <AppLinkScreen
      title='Eine Party für dich'
      text='Jemand hat dir eine Party auf areuout geschickt. Öffne den Link auf deinem iPhone mit der areuout-App.'
    />
  )
}
