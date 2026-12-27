'use client'

import type { ReactNode } from 'react'
import StepFrame from '@/features/create-party/StepFrame'
import { LogoSymbol } from '@/features/website/Logo'

// areuout gibt es nur noch als App (Arthur 2026-12-08): die Web-App ist abgeschaltet, bis
// eine eigene Website kommt. Jede öffentliche Seite, die übrig ist (Startseite, Einladungs-,
// Gast- und Profil-Link), fragt deshalb nur nach der App. Mit installierter App öffnet iOS
// die Links über den Universal Link direkt dort, und diese Seite erscheint nicht.
export const APP_STORE_URL = 'https://apps.apple.com/de/app/id6830150673'
// Führt je nach Handy in den passenden Store, siehe next.config.ts.
const GET_APP_PATH = '/app'

export default function AppLinkScreen({ title, text, footer }: { title: string; text: string; footer?: ReactNode }) {
  return (
    <div className='mx-auto flex min-h-dvh w-shell-width flex-col pt-6 pb-safe-rsvp'>
      <StepFrame
        title={title}
        // Echter Seitenaufruf, kein router.push: der Server leitet nach Gerät in den Store weiter.
        // eslint-disable-next-line @next/next/no-location-assign-relative-destination
        button={{ label: 'App laden', onClick: () => window.location.assign(GET_APP_PATH) }}
      >
        <LogoSymbol title='areuout' className='h-16 w-auto text-main-white' />
        <p className='w-full text-center text-text-2 text-main-white'>{text}</p>
        {footer}
      </StepFrame>
    </div>
  )
}
