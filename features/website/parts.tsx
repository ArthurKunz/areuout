import Image from 'next/image'
import Link from 'next/link'
import type { ReactNode } from 'react'
import { APP_STORE_URL } from '@/features/landing/AppLinkScreen'

// Kleine Bausteine, die alle Seiten der Website teilen.

/** Platzhalter, bis das echte Logo feststeht (Arthur 2026-12-08). */
export function LogoPlaceholder({ size, radius, label = false }: { size: number; radius: number; label?: boolean }) {
  return (
    <span
      role='img'
      aria-label='areuout'
      className='inline-flex flex-none items-center justify-center border-[1.5px] border-dashed border-[#A1A1A6] bg-[#E3E3E7] font-medium text-[#636366]'
      style={{ width: size, height: size, borderRadius: radius, fontSize: Math.max(12, Math.round(size / 6)) }}
    >
      {label ? 'Logo' : null}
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

/** Kleine graue Kapsel über einer Überschrift. */
export function Pill({ children, className = '', center = false }: { children: ReactNode; className?: string; center?: boolean }) {
  return (
    <span className={`inline-flex h-[30px] items-center rounded-full ${center ? 'self-center' : 'self-start'} ${className.includes('bg-') ? '' : 'bg-[#EBEBEE]'} px-4 text-[12px] font-medium uppercase tracking-[0.08em] ${className.includes('text-') ? '' : 'text-[#636366]'} ${className}`}>
      {children}
    </span>
  )
}

function Arrow({ down = false }: { down?: boolean }) {
  return (
    <svg width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='2.2' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'>
      <path d={down ? 'M12 4v12M6 11l6 6 6-6M5 20h14' : 'M5 12h14M13 6l6 6-6 6'} />
    </svg>
  )
}

/** Schwarze Kapsel mit weißem Pfeilkreis. `light` dreht die Farben für dunkle Flächen. */
export function ArrowButton({ href, children, light = false, down = false }: { href: string; children: ReactNode; light?: boolean; down?: boolean }) {
  const outer = light ? 'bg-white text-[#1D1D1F] hover:bg-[#F2F2F4]' : 'bg-[#1D1D1F] text-white hover:bg-black'
  const dot = light ? 'bg-[#1D1D1F] text-white' : 'bg-white text-[#1D1D1F]'
  return (
    <Link href={href} className={`inline-flex h-[52px] items-center gap-3 self-start rounded-full pr-2 pl-[22px] text-[15px] font-medium transition-colors ${outer}`}>
      {children}
      <span className={`flex size-[38px] items-center justify-center rounded-full ${dot}`}><Arrow down={down} /></span>
    </Link>
  )
}

/** Überschrift einer Rubrik: Kapsel, Titel, Unterzeile, zentriert. */
export function SectionHead({ pill, title, text }: { pill: string; title: string; text?: string }) {
  return (
    <div className='mb-10 flex flex-col items-center gap-4 text-center md:mb-14'>
      <Pill center>{pill}</Pill>
      <h2 className='m-0 text-[clamp(32px,3.6vw,52px)] leading-[1.05] font-medium tracking-[-0.035em]'>{title}</h2>
      {text ? <p className='m-0 max-w-[520px] text-[17px] leading-normal text-[#636366]'>{text}</p> : null}
    </div>
  )
}

/** Satz mit schwarzem Anfang und grauem Rest, wie in den Mockups. */
export function TwoTone({ lead, rest }: { lead: string; rest: string }) {
  return (
    <>
      {lead} <span className='text-[#7C7C80]'>{rest}</span>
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
      className={`block rounded-t-[40px] border-8 border-b-0 border-[#1D1D1F] object-cover object-top shadow-[0_24px_48px_rgba(0,0,0,0.12)] ${className}`}
    />
  )
}
