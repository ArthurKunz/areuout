'use client'

import { useState, type FormEvent } from 'react'
import { Eye, EyeOff } from 'lucide-react'
import { supabase } from '@/lib/supabase/client'
import Spinner from '@/components/shared/Spinner'
import { usePasswordValidation } from '@/features/auth/hooks/usePasswordValidation'
import { authBannerMessage } from '@/features/auth/services/auth-errors'
import styles from './ResetPassword.module.css'

interface ChangePasswordFormProps {
  onSuccess: () => void
}

function PasswordInput({ placeholder, value, onChange }: { placeholder: string; value: string; onChange: (value: string) => void }) {
  const [visible, setVisible] = useState(false)
  return (
    <div className={styles.field}>
      {/* Gleich breit wie das Auge rechts, damit der Text genau in der Mitte steht. */}
      <span className={styles.spacer} />
      <input
        className={styles.input}
        type={visible ? 'text' : 'password'}
        value={value}
        onChange={(event) => onChange(event.target.value)}
        placeholder={placeholder}
        aria-label={placeholder}
        autoComplete='new-password'
        autoCapitalize='none'
        autoCorrect='off'
        spellCheck={false}
      />
      <button
        type='button'
        className={styles.eye}
        onClick={() => setVisible((v) => !v)}
        aria-label={visible ? 'Passwort verstecken' : 'Passwort anzeigen'}
      >
        {visible ? <EyeOff size={19} /> : <Eye size={19} />}
      </button>
    </div>
  )
}

// The last step of the reset flow, reached from the link in the email the iOS app asks
// for: two fields with live warnings, styled like the sign-in in the app.
export default function ChangePasswordForm({ onSuccess }: ChangePasswordFormProps) {
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [saving, setSaving] = useState(false)
  const [serverWarning, setServerWarning] = useState<string | null>(null)
  const { passwordWarning, isPasswordValid } = usePasswordValidation(password)

  // Both warnings are live rather than waiting for the save: a mismatch beats a
  // weak-password hint, since it is the one that blocks the button.
  const mismatch = confirm.length > 0 && password !== confirm
  const warning = serverWarning
    ?? (mismatch
      ? 'Passwörter stimmen nicht überein'
      : password.length > 0 && passwordWarning
        ? passwordWarning
        : null)
  const canSave = password.length > 0 && confirm.length > 0 && !mismatch && isPasswordValid

  const handleSave = async (event: FormEvent) => {
    event.preventDefault()
    if (!canSave || saving) return
    setSaving(true)
    setServerWarning(null)
    const { error } = await supabase.auth.updateUser({ password })
    setSaving(false)
    if (error) {
      // Without a banner text it is not fixable here: a dead recovery link needs a fresh one.
      setServerWarning(authBannerMessage(error) ?? 'Dein Passwort konnte nicht geändert werden. Fordere in der App einen neuen Link an.')
      return
    }
    onSuccess()
  }

  return (
    <form className={styles.column} onSubmit={handleSave}>
      <div className={styles.head}>
        <h1 className={styles.title}>Neues Passwort</h1>
        <p className={styles.subtitle}>Damit meldest du dich ab jetzt an.</p>
      </div>
      <PasswordInput
        placeholder='Neues Passwort'
        value={password}
        onChange={(value) => {
          setPassword(value)
          setServerWarning(null)
        }}
      />
      <PasswordInput placeholder='Passwort wiederholen' value={confirm} onChange={setConfirm} />
      {warning && <p className={styles.warning} role='status'>{warning}</p>}
      <button type='submit' className={styles.button} disabled={!canSave || saving}>
        {saving ? <Spinner /> : 'Speichern'}
      </button>
    </form>
  )
}
