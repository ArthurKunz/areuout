import Image from 'next/image'
import Link from 'next/link'
import type { ReactNode } from 'react'
import { APP_STORE_URL } from '@/features/landing/AppLinkScreen'
import { LogoSymbol } from './Logo'

// Kleine Bausteine, die alle Seiten der Website teilen.

/** Das Logo als App-Icon: weißes Symbol auf Schwarz, wie das Icon der App. */
export function LogoTile({ size, radius }: { size: number; radius: number }) {
  return (
    <span
      role='img'
      aria-label='areuout'
      className='inline-flex flex-none items-center justify-center border border-white/15 bg-black text-white'
      style={{ width: size, height: size, borderRadius: radius }}
    >
      <LogoSymbol className='h-[56%] w-auto' />
    </span>
  )
}

/** Apples offizielles Badge, unverändert (toolbox.marketingtools.apple.com). Mindesthöhe 40 px. */
export function AppStoreBadge() {
  return (
    <a href={APP_STORE_URL} className='inline-block p-2 leading-none'>
      <Image src='/website/app-store-badge-de.svg' alt='Laden im App Store' width={162} height={54} className='h-[54px] w-auto' />
    </a>
  )
}

function Arrow({ down = false }: { down?: boolean }) {
  return (
    <svg width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='2.2' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'>
      <path d={down ? 'M12 4v12M6 11l6 6 6-6M5 20h14' : 'M5 12h14M13 6l6 6-6 6'} />
    </svg>
  )
}

/** Pinke Kapsel mit weißem Pfeilkreis. `light` dreht die Farben für pinke Flächen. */
export function ArrowButton({ href, children, light = false, down = false }: { href: string; children: ReactNode; light?: boolean; down?: boolean }) {
  const outer = light ? 'bg-white text-[#1D1D1F] hover:bg-[#E5E5EA]' : 'bg-brand text-white hover:bg-brand-hover'
  const dot = light ? 'bg-brand text-white' : 'bg-white text-brand'
  return (
    <Link href={href} className={`inline-flex h-[52px] items-center gap-3 self-start rounded-full pr-2 pl-[22px] text-[15px] font-medium transition-colors ${outer}`}>
      {children}
      <span className={`flex size-[38px] items-center justify-center rounded-full ${dot}`}><Arrow down={down} /></span>
    </Link>
  )
}

/** Überschrift einer Rubrik: Titel und Unterzeile, zentriert. Ohne Label darüber. */
export function SectionHead({ title, text }: { title: string; text?: string }) {
  return (
    <div className='mb-10 flex flex-col items-center gap-4 text-center md:mb-14'>
      <h2 className='m-0 text-[clamp(32px,3.6vw,52px)] leading-[1.05] font-medium tracking-[-0.035em]'>{title}</h2>
      {text ? <p className='m-0 max-w-[520px] text-[17px] leading-normal text-[#A1A1A6]'>{text}</p> : null}
    </div>
  )
}

/** Satz mit weißem Anfang und grauem Rest, wie in den Mockups. */
export function TwoTone({ lead, rest }: { lead: string; rest: string }) {
  return (
    <>
      {lead} <span className='text-[#8E8E93]'>{rest}</span>
    </>
  )
}

/** Handy-Screenshot mit dunklem Rahmen, unten angeschnitten. */
export function PhoneShot({ src, alt, className = '' }: { src: string; alt: string; className?: string }) {
  return (
    <Image
      src={src}
      alt={alt}
      width={603}
      height={1311}
      sizes='300px'
      className={`block rounded-t-[40px] border-8 border-b-0 border-[#3A3A3C] object-cover object-top shadow-[0_24px_48px_rgba(0,0,0,0.4)] ${className}`}
    />
  )
}
