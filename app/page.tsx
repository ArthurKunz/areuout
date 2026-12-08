import Link from 'next/link'
import AppLinkScreen from '@/features/landing/AppLinkScreen'

// Platzhalter, bis die eigene Website kommt (Arthur 2026-12-08): areuout gibt es nur noch
// als App, die Web-App ist abgeschaltet. Die Rechtstexte bleiben hier erreichbar.
export default function HomePage() {
  return (
    <AppLinkScreen
      title='areuout'
      text='Partys in Leipzig entdecken und selbst feiern. areuout gibt es als App für dein iPhone.'
      footer={
        <nav className='flex w-full justify-center gap-4 text-label-2 text-subheading'>
          <Link href='/impressum'>Impressum</Link>
          <Link href='/datenschutz'>Datenschutz</Link>
          <Link href='/nutzungsbedingungen'>Nutzungsbedingungen</Link>
        </nav>
      }
    />
  )
}
