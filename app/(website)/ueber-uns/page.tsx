import type { Metadata } from 'next'
import Image from 'next/image'
import SwipeRow from '@/features/website/SwipeRow'
import { ArrowButton, LogoPlaceholder, Pill, SectionHead, TwoTone } from '@/features/website/parts'

// „Über uns“ (Arthur 2026-12-08). Vorlage: Artboard „Über uns“ auf dem Canvas
// „areuout Website Mockups“.

export const metadata: Metadata = {
  title: 'Über uns · areuout',
  description: 'areuout ist eine Party-App aus Leipzig, für alle, die hier feiern. Kostenlos und ohne Werbung.',
}

const wrap = 'mx-auto max-w-[1280px] px-5 md:px-8'
const tile = 'relative overflow-hidden rounded-[28px] bg-[#EDEDF0]'

const VALUES = [
  { lead: 'Kostenlos.', rest: 'Für immer. areuout verdient kein Geld und will es auch nicht.', icon: 'M17.5 6.5A7 7 0 1 0 17.5 17.5M4 10h10M4 14h10' },
  { lead: 'Keine Werbung.', rest: 'Keine Anzeigen, keine gekauften Platzierungen.', icon: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM5.6 5.6l12.8 12.8' },
  { lead: 'Deine Daten.', rest: 'Wir verkaufen nichts. Private Adressen sieht nur, wer eingeladen ist.', icon: 'M12 3l7 3v6c0 4.5-3 7.5-7 9-4-1.5-7-4.5-7-9V6z' },
]

const ROADMAP = [
  { when: 'Jetzt', title: 'iPhone-App für Leipzig', text: 'Partys entdecken, erstellen und mit Freunden hingehen.' },
  { when: 'Als Nächstes', title: 'Android', text: 'Damit niemand aus der Gruppe außen vor bleibt.' },
  { when: 'Später', title: 'Dashboard für Clubs', text: 'Clubs und Veranstalter stellen ihre Partys selbst ein.' },
]

export default function AboutPage() {
  return (
    <>
      <section className='mx-auto flex max-w-[980px] flex-col items-center gap-6 px-5 pt-16 pb-14 text-center md:px-8 md:pt-28 md:pb-[88px]'>
        <Pill center>Über uns</Pill>
        <h1 className='m-0 text-[clamp(48px,6vw,84px)] leading-none font-semibold tracking-[-0.05em]'>
          <TwoTone lead='Gebaut in Leipzig.' rest='Für alle, die hier feiern.' />
        </h1>
      </section>

      {/* Die Story */}
      <section className={wrap}>
        <div className='flex flex-wrap gap-4'>
          <div className={`${tile} flex min-h-[360px] flex-[1_1_360px] flex-col items-center justify-center gap-3.5 text-[#636366] md:min-h-[560px]`}>
            <svg width='40' height='40' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='1.5' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'><circle cx='12' cy='8' r='4' /><path d='M4 21v-1a6 6 0 0 1 6-6h4a6 6 0 0 1 6 6v1' /></svg>
            <span className='text-[14px]'>Foto folgt</span>
          </div>
          <div className={`${tile} flex flex-[2_1_560px] flex-col justify-between gap-10 p-8 md:p-14`}>
            <Pill className='bg-white'>Die Story</Pill>
            <div className='flex max-w-[640px] flex-col gap-[22px]'>
              <p className='m-0 text-[28px] leading-tight font-medium tracking-[-0.025em]'>
                <TwoTone lead='Partys in Leipzig werden in Gruppenchats geplant.' rest='Wer kommt, wo genau, ab wann: alles verstreut über hunderte Nachrichten.' />
              </p>
              <p className='m-0 text-[17px] leading-relaxed text-[#3A3A3C]'>Und was sonst in der Stadt los ist, erfährt man nur über Stories oder von Freunden. Einen Ort, an dem man sieht, was heute Abend in Leipzig passiert, gab es nicht.</p>
              <p className='m-0 text-[17px] leading-relaxed text-[#3A3A3C]'>Deshalb habe ich areuout gebaut. Eine App, in der eine Party ein einziger Link ist, die Gästeliste immer stimmt und du siehst, was in deiner Stadt los ist.</p>
            </div>
            <div className='flex items-center gap-3.5'>
              <div className='flex size-11 items-center justify-center rounded-full bg-[#1E5CFF] text-[15px] font-semibold text-white'>AK</div>
              <div>
                <p className='m-0 text-[15px] font-semibold'>Arthur Kunz</p>
                <p className='m-0 text-[14px] text-[#636366]'>Gründer von areuout</p>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* Werte */}
      <section className={`${wrap} pt-24 md:pt-36`}>
        <SectionHead pill='Wofür wir stehen' title='Eine App von hier, nicht von einem Konzern' />
        <SwipeRow label='Wofür wir stehen' grid='md:grid md:grid-cols-3'>
          {VALUES.map((value) => (
            <div key={value.lead} className={`${tile} flex min-h-[260px] w-full flex-col justify-between gap-6 p-8`}>
              <svg width='44' height='44' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='1.6' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'><path d={value.icon} /></svg>
              <p className='m-0 text-[22px] leading-tight font-medium tracking-[-0.02em]'><TwoTone lead={value.lead} rest={value.rest} /></p>
            </div>
          ))}
        </SwipeRow>
      </section>

      {/* Wohin es geht */}
      <section className={`${wrap} pt-24 md:pt-36`}>
        <div className='relative overflow-hidden rounded-[36px] bg-[#0B0B0C] text-white'>
          <Image src='/website/party-9.jpg' alt='' fill sizes='1280px' className='object-cover opacity-70' />
          <div aria-hidden='true' className='absolute inset-0 bg-gradient-to-b from-black/70 via-black/20 to-black/60' />
          <div className='relative flex min-h-[560px] flex-col justify-between gap-10 p-8 md:min-h-[600px] md:gap-12 md:p-14'>
            <div className='flex max-w-[640px] flex-col gap-[18px]'>
              <Pill className='bg-white/15 text-white'>Wohin es geht</Pill>
              <h2 className='m-0 text-[clamp(34px,3.4vw,48px)] leading-[1.08] font-medium tracking-[-0.035em]'>
                Leipzig zuerst. <span className='text-white/60'>Dann Schritt für Schritt weiter.</span>
              </h2>
            </div>
            <SwipeRow label='Roadmap' grid='md:grid md:grid-cols-3' bleed='-mx-8 px-8 scroll-px-8' dark>
              {ROADMAP.map((step) => (
                <div key={step.when} className='flex w-full flex-col gap-2.5 rounded-[24px] border border-white/10 bg-black/35 p-6 shadow-[0_16px_40px_rgba(0,0,0,0.25)] backdrop-blur-2xl backdrop-saturate-150'>
                  <span className='text-[13px] font-semibold text-[#6E93FF]'>{step.when}</span>
                  <span className='text-[20px] font-semibold tracking-[-0.015em]'>{step.title}</span>
                  <span className='text-[15px] leading-normal text-white/75'>{step.text}</span>
                </div>
              ))}
            </SwipeRow>
          </div>
        </div>
      </section>

      {/* Presse */}
      <section id='presse' className={`${wrap} scroll-mt-24 pt-24 md:pt-36`}>
        <div className={`${tile} flex flex-wrap items-center justify-between gap-12 p-8 md:p-14`}>
          <div className='flex max-w-[560px] flex-[1_1_420px] flex-col gap-[18px]'>
            <Pill className='bg-white'>Presse</Pill>
            <h2 className='m-0 text-[36px] leading-[1.12] font-medium tracking-[-0.03em]'>
              <TwoTone lead='Du schreibst über areuout?' rest='Schreib uns an, und wir geben dir alles, was du brauchst.' />
            </h2>
            <div className='mt-2'>
              <ArrowButton href='/kontakt?thema=presse'>Presseanfrage</ArrowButton>
            </div>
          </div>
          <div className='flex w-full flex-[0_1_460px] justify-center gap-3 sm:w-auto sm:justify-start'>
            <div className='hidden self-end sm:block'><LogoPlaceholder size={120} radius={28} label /></div>
            <Image src='/website/app-parties.jpg' alt='Screenshot der Parties-Seite' width={603} height={1311} sizes='130px' className='h-auto w-[min(130px,40vw)] rounded-[24px] border-[4px] border-[#1D1D1F]' />
            <Image src='/website/app-detail.jpg' alt='Screenshot einer Party' width={603} height={1311} sizes='130px' className='h-auto w-[min(130px,40vw)] rounded-[24px] border-[4px] border-[#1D1D1F]' />
          </div>
        </div>
      </section>
    </>
  )
}
