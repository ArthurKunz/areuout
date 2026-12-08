'use client'

import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { APP_STORE_URL } from '@/features/landing/AppLinkScreen'
import { LogoPlaceholder } from './parts'

const LINKS = [
  { href: '/#so', label: 'So funktioniert’s' },
  { href: '/#funktionen', label: 'Funktionen' },
  { href: '/ueber-uns', label: 'Über uns' },
  { href: '/kontakt', label: 'Kontakt' },
]

export default function SiteHeader() {
  const path = usePathname()

  return (
    <header className='mx-auto flex max-w-[1280px] flex-wrap items-center justify-between gap-x-6 gap-y-2 px-5 py-5 md:px-8'>
      <Link href='/' className='flex items-center gap-2.5 text-[20px] font-semibold tracking-[-0.02em]'>
        <LogoPlaceholder size={32} radius={9} />
        areuout
      </Link>
      <nav aria-label='Hauptnavigation' className='order-3 flex w-full flex-wrap gap-x-6 md:order-none md:w-auto md:gap-x-8'>
        {LINKS.map((link) => {
          const current = path === link.href
          return (
            <Link
              key={link.href}
              href={link.href}
              aria-current={current ? 'page' : undefined}
              className={`inline-flex min-h-11 items-center text-[14px] hover:text-[#1E5CFF] ${current ? 'font-semibold text-[#1D1D1F]' : 'text-[#3A3A3C]'}`}
            >
              {link.label}
            </Link>
          )
        })}
      </nav>
      <a href={APP_STORE_URL} className='inline-flex h-11 items-center rounded-full bg-[#1D1D1F] px-5 text-[14px] font-medium text-white hover:bg-black'>
        App laden
      </a>
    </header>
  )
}
