'use client'

import StepFrame from '@/features/create-party/StepFrame'

// The profile link (/u/<user id>) is what the iOS app shares from a profile (Arthur
// 2026-12-07). Like the guest link, iOS opens it in the app through the Universal Link; without
// the app this page only asks for the app and shows nothing about the person.
const APP_STORE_URL = 'https://apps.apple.com/de/app/id6830150673'

export default function ProfileLinkScreen() {
  return (
    <div className='mx-auto flex min-h-dvh w-shell-width flex-col pt-6 pb-safe-rsvp'>
      <StepFrame
        title='Jemand auf areuout'
        button={{ label: 'App laden', onClick: () => window.location.assign(APP_STORE_URL) }}
      >
        <p className='w-full text-center text-text-2 text-main-white'>
          Jemand hat dir sein Profil auf areuout geschickt. Öffne den Link auf deinem iPhone mit der areuout-App, um zu folgen.
        </p>
      </StepFrame>
    </div>
  )
}
