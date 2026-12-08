'use client'

import { useState } from 'react'
import ChangePasswordForm from '@/features/settings/components/ChangePasswordForm'
import AppLinkScreen from '@/features/landing/AppLinkScreen'

// Neues Passwort setzen, danach zurück in die App. Ist der Link abgelaufen, gibt es hier
// nichts zu tun: einen neuen fordert man in der App an.
export default function ResetPasswordScreen({ expired }: { expired: boolean }) {
  const [done, setDone] = useState(false)

  if (expired) {
    return (
      <AppLinkScreen
        title='Link abgelaufen'
        text='Dieser Link funktioniert nicht mehr. Fordere in der areuout-App einen neuen an.'
      />
    )
  }
  if (done) {
    return (
      <AppLinkScreen
        title='Passwort geändert'
        text='Dein neues Passwort ist gespeichert. Melde dich damit in der areuout-App an.'
      />
    )
  }
  return (
    <div className='mx-auto flex min-h-dvh w-shell-width flex-col pt-6 pb-safe-rsvp'>
      <ChangePasswordForm onSuccess={() => setDone(true)} />
    </div>
  )
}
