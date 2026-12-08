import ResetPasswordScreen from '@/features/landing/ResetPasswordScreen'

// Das Ende des Passwort-Resets aus der iOS-App: der Link in der Mail führt über /callback
// hierher, mit Sitzung im Cookie. Die einzige Seite der früheren Web-App, die bleibt.
export default async function ResetPasswordPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error } = await searchParams
  return <ResetPasswordScreen expired={error === 'expired'} />
}
