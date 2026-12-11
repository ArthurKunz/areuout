'use client'

import { useState } from 'react'
import ChangePasswordForm from '@/features/settings/components/ChangePasswordForm'
import { APP_STORE_URL } from '@/features/landing/AppLinkScreen'
import styles from '@/features/settings/components/ResetPassword.module.css'

function Message({ title, text }: { title: string; text: string }) {
  return (
    <div className={styles.column}>
      <div className={styles.head}>
        <h1 className={styles.title}>{title}</h1>
        <p className={styles.subtitle}>{text}</p>
      </div>
      <a className={styles.button} href={APP_STORE_URL}>Zur App</a>
    </div>
  )
}

// Neues Passwort setzen, danach zurück in die App. Ist der Link abgelaufen, gibt es hier
// nichts zu tun: einen neuen fordert man in der App an.
export default function ResetPasswordScreen({ expired }: { expired: boolean }) {
  const [done, setDone] = useState(false)

  return (
    <main className={styles.page}>
      {expired ? (
        <Message title='Link abgelaufen' text='Dieser Link funktioniert nicht mehr. Fordere in der areuout-App einen neuen an.' />
      ) : done ? (
        <Message title='Passwort geändert' text='Dein neues Passwort ist gespeichert. Melde dich damit in der areuout-App an.' />
      ) : (
        <ChangePasswordForm onSuccess={() => setDone(true)} />
      )}
    </main>
  )
}
