'use client'

import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { useEffect, useRef, useState } from 'react'
import { APP_STORE_URL } from '@/features/landing/AppLinkScreen'
import { AppStoreBadge, LogoPlaceholder } from './parts'

const LINKS = [
  { href: '/#so', label: 'So funktioniert’s' },
  { href: '/#funktionen', label: 'Funktionen' },
  { href: '/ueber-uns', label: 'Über uns' },
  { href: '/kontakt', label: 'Kontakt' },
]

// Kopfzeile der Website. Klebt oben mit Milchglas. Auf dem Handy (unter md) liegen die Links
// hinter einem Menü-Knopf: ein Vollbild-Menü, das sich wie ein Dialog verhält (Fokus bleibt
// drin, Escape schließt, die Seite dahinter scrollt nicht mit).

export default function SiteHeader() {
  const path = usePathname()
  // Das Menü merkt sich, auf welcher Seite es geöffnet wurde. Ein Seitenwechsel schließt es so
  // von selbst.
  const [openOn, setOpenOn] = useState<string | null>(null)
  const open = openOn === path
  const close = () => setOpenOn(null)
  const toggleRef = useRef<HTMLButtonElement>(null)
  const panelRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    if (!open) return
    const root = document.documentElement
    const previous = root.style.overflow
    root.style.overflow = 'hidden'
    // Kurz warten: erst dann ist das Menü sichtbar und fokussierbar.
    const timer = window.setTimeout(() => panelRef.current?.querySelector<HTMLElement>('a, button')?.focus(), 30)

    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setOpenOn(null)
        toggleRef.current?.focus()
        return
      }
      if (event.key !== 'Tab' || !panelRef.current) return
      const items = [
        ...panelRef.current.querySelectorAll<HTMLElement>('a, button'),
      ]
      const first = items[0]
      const last = items[items.length - 1]
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault()
        last.focus()
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault()
        first.focus()
      }
    }
    // Wird das Fenster breit, gibt es das Menü nicht mehr.
    const wide = window.matchMedia('(min-width: 768px)')
    const onWide = () => {
      if (wide.matches) setOpenOn(null)
    }

    document.addEventListener('keydown', onKey)
    wide.addEventListener('change', onWide)
    return () => {
      window.clearTimeout(timer)
      root.style.overflow = previous
      document.removeEventListener('keydown', onKey)
      wide.removeEventListener('change', onWide)
    }
  }, [open])

  return (
    <>
      <div className='sticky top-0 z-40 bg-[#F7F7F8]/80 backdrop-blur-xl backdrop-saturate-150'>
        <header className='mx-auto flex h-[68px] max-w-[1280px] items-center justify-between gap-6 px-5 md:h-20 md:px-8'>
          <Link
            href='/'
            className='flex min-h-11 items-center gap-2.5 text-[20px] font-semibold tracking-[-0.02em]'
          >
            <LogoPlaceholder size={32} radius={9} />
            areuout
          </Link>

          <nav aria-label='Hauptnavigation' className='hidden gap-x-8 md:flex'>
            {LINKS.map((link) => (
              <Link
                key={link.href}
                href={link.href}
                aria-current={path === link.href ? 'page' : undefined}
                className={`inline-flex min-h-11 items-center text-[14px] hover:text-[#1E5CFF] ${path === link.href ? 'font-semibold text-[#1D1D1F]' : 'text-[#3A3A3C]'}`}
              >
                {link.label}
              </Link>
            ))}
          </nav>

          <div className='flex items-center gap-2'>
            <a
              href={APP_STORE_URL}
              className='inline-flex h-11 items-center rounded-full bg-[#1D1D1F] px-5 text-[14px] font-medium text-white hover:bg-black'
            >
              App laden
            </a>
            <button
              ref={toggleRef}
              type='button'
              aria-expanded={open}
              aria-controls='mobile-menu'
              aria-label='Menü öffnen'
              onClick={() => setOpenOn(path)}
              className='-mr-2 flex size-11 items-center justify-center rounded-full md:hidden'
            >
              <svg
                width='22'
                height='22'
                viewBox='0 0 24 24'
                fill='none'
                stroke='currentColor'
                strokeWidth='1.8'
                strokeLinecap='round'
                aria-hidden='true'
              >
                <path d='M4 8h16M4 16h16' />
              </svg>
            </button>
          </div>
        </header>
      </div>

      {/* Vollbild-Menü fürs Handy. Bewusst außerhalb der Leiste: deren backdrop-filter würde
          sonst `fixed` auf die Leiste statt aufs Fenster beziehen. */}
      <div
        ref={panelRef}
        id='mobile-menu'
        role='dialog'
        aria-modal='true'
        aria-label='Menü'
        inert={!open}
        className={`fixed inset-0 z-50 flex h-dvh flex-col bg-[#F7F7F8]/95 backdrop-blur-2xl transition-[opacity,visibility] duration-200 ease-out motion-reduce:transition-none md:hidden ${open ? 'visible opacity-100' : 'invisible opacity-0'}`}
      >
        <div className='flex h-[68px] flex-none items-center justify-between px-5'>
          <Link
            href='/'
            onClick={close}
            className='flex min-h-11 items-center gap-2.5 text-[20px] font-semibold tracking-[-0.02em]'
          >
            <LogoPlaceholder size={32} radius={9} />
            areuout
          </Link>
          <button
            type='button'
            aria-label='Menü schließen'
            onClick={() => {
              close()
              toggleRef.current?.focus()
            }}
            className='-mr-2 flex size-11 items-center justify-center rounded-full'
          >
            <svg
              width='22'
              height='22'
              viewBox='0 0 24 24'
              fill='none'
              stroke='currentColor'
              strokeWidth='1.8'
              strokeLinecap='round'
              aria-hidden='true'
            >
              <path d='M6 6l12 12M18 6L6 18' />
            </svg>
          </button>
        </div>

        <nav
          aria-label='Menü'
          className='flex flex-1 flex-col overflow-y-auto px-5 pt-6'
        >
          {LINKS.map((link, index) => (
            <Link
              key={link.href}
              href={link.href}
              onClick={close}
              aria-current={path === link.href ? 'page' : undefined}
              style={{ transitionDelay: open ? `${60 + index * 40}ms` : '0ms' }}
              className={`flex min-h-16 items-center border-b border-[#E3E3E6] text-[30px] font-semibold tracking-[-0.03em] transition-[opacity,translate] duration-300 ease-out motion-reduce:transition-none ${open ? 'translate-y-0 opacity-100' : 'translate-y-2 opacity-0'} ${path === link.href ? 'text-[#1E5CFF]' : 'text-[#1D1D1F]'}`}
            >
              {link.label}
            </Link>
          ))}
        </nav>

        <div className='flex flex-none flex-col items-start gap-2 px-5 pt-6 pb-[max(24px,env(safe-area-inset-bottom))]'>
          <p className='m-0 text-[15px] leading-normal text-[#636366]'>
            Kostenlos. Ohne Werbung.
          </p>
          <div className='-ml-2'>
            <AppStoreBadge />
          </div>
        </div>
      </div>
    </>
  )
}
