import type { Metadata } from 'next'
import ProfileLinkScreen from '@/features/explore/ProfileLinkScreen'

export const metadata: Metadata = {
  title: 'Ein Profil auf areuout',
  description: 'Öffne den Link mit der areuout-App.',
}

// Public like the guest link (proxy.ts). The user id in the path is not used here; the iOS
// app reads it when the Universal Link opens there.
export default function ProfileLinkPage() {
  return <ProfileLinkScreen />
}
