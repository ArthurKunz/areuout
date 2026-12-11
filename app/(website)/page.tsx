import Image from 'next/image'
import SwipeRow from '@/features/website/SwipeRow'
import { LogoWordmark } from '@/features/website/Logo'
import { AppStoreBadge, ArrowButton, LogoTile, Pill, PhoneShot, SectionHead, TwoTone } from '@/features/website/parts'

// Startseite der Website (Arthur 2026-12-08). Vorlage: „Startseite“ auf dem Canvas
// „areuout Website Mockups“.

const HERO = [
  { src: '/website/party-2.jpg', alt: 'Tanzfläche mit Lasern', cell: 'col-span-2' },
  { src: '/website/party-4.jpg', alt: 'Hände in blauem Bühnenlicht', cell: '' },
  { src: '/website/party-7.jpg', alt: 'Freunde mit Wunderkerzen', cell: '' },
  { src: '/website/party-6.jpg', alt: 'Zwei Silhouetten im violetten Licht', cell: 'hidden md:block', bottom: true },
  { src: '/website/party-1.jpg', alt: 'Menge vor der Bühne', cell: 'col-span-2', bottom: true },
  { src: '/website/party-3.jpg', alt: 'Frau tanzt im roten Licht', cell: 'hidden md:block', bottom: true },
]

const FEATURES = [
  { title: 'Explore', text: 'Alle Partys in Leipzig an einem Ort. Filter einfach nach dem, was dir wichtig ist.', icon: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM15.5 8.5l-2 5-5 2 2-5z' },
  { title: 'Private Partys', text: 'Rein per Einladungslink oder auf Anfrage. Die Adresse siehst du erst, wenn der Host dich reinlässt.', icon: 'M5 11h14v10H5zM8 11V8a4 4 0 0 1 8 0v3' },
  { title: 'Alles auf einen Blick', text: 'Datum, Ort, Beschreibung, Dresscode, Motto und Preis. Alle Infos zur Party in einer App.', icon: 'M4 6h16v14H4zM4 10h16M8 3v4M16 3v4' },
  { title: 'Gästeliste', text: 'Zusagen, vielleicht, abgesagt und Warteliste, immer aktuell.', icon: 'M16 20v-1.5a3.5 3.5 0 0 0-3.5-3.5h-5A3.5 3.5 0 0 0 4 18.5V20M10 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM20 20v-1.5a3.5 3.5 0 0 0-2.5-3.35M15.5 4.15a3.5 3.5 0 0 1 0 6.7' },
  { title: 'Umfragen', text: 'Musik, Essen oder Uhrzeit: Lass deine Gäste direkt in der Party abstimmen.', icon: 'M5 20V11M12 20V4M19 20v-7' },
  { title: 'Party-Chat', text: 'Ein Chat pro Party, nur für die Gäste. Kein neuer Gruppenchat nötig.', icon: 'M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.4A8 8 0 1 1 21 12z' },
  { title: 'Freunde', text: 'Sieh, zu welchen Partys deine Freunde gehen, und schreib ihnen direkt.', icon: 'M12 21s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 11c0 5.6-7 10-7 10z' },
  { title: 'Merken', text: 'Speicher Partys, die dich interessieren, und entscheide später.', icon: 'M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8-4.3-4.1 5.9-.9z' },
  { title: 'Einladungslink', text: 'Verschick deine Einladung überall hin: per Messenger, Mail oder Social Media. Wer tippt, landet direkt bei deiner Party.', icon: 'M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1' },
]

const HOST_FEATURES = ['Beschreibung', 'Partytyp', 'Dresscode & Motto', 'Umfragen', 'Party-Chat', 'Gästelimit & Warteliste', 'Anfragen annehmen']

const wrap = 'mx-auto max-w-[1280px] px-5 md:px-8'
const tile = 'relative overflow-hidden rounded-[28px] bg-[#EDEDF0]'

export default function HomePage() {
  return (
    <>
      {/* Hero: Fotokarten direkt auf der Seite. Der Schriftzug färbt sich über den Fotos hell
          und über den Lücken dunkel (mix-blend-mode: difference). */}
      <section className={`${wrap} pt-2`}>
        <div className='relative'>
          <div className='grid auto-rows-[160px] grid-cols-2 gap-2 md:auto-rows-[240px] md:grid-cols-4 md:gap-3'>
            {HERO.map((photo) => (
              <div key={photo.src} className={`relative overflow-hidden rounded-[22px] md:rounded-[28px] ${photo.cell}`}>
                <Image src={photo.src} alt={photo.alt} fill priority sizes='(min-width: 768px) 50vw, 100vw' className='object-cover' />
                {photo.bottom ? <div aria-hidden='true' className='absolute inset-x-0 bottom-0 h-3/5 bg-gradient-to-t from-black/55 to-transparent' /> : null}
              </div>
            ))}
          </div>
          <div className='pointer-events-none absolute inset-x-6 bottom-5 flex justify-center text-white mix-blend-difference md:inset-x-10 md:bottom-[30px]'>
            <h1 className='m-0 flex justify-center'>
              <span className='sr-only'>areuout</span>
              <LogoWordmark className='h-[clamp(40px,7.4vw,112px)] w-auto' />
            </h1>
          </div>
        </div>
      </section>

      {/* Einleitung */}
      <section id='laden' className='mx-auto flex max-w-[760px] scroll-mt-24 flex-col items-center gap-7 px-5 pt-16 pb-6 md:pt-24 md:pb-10 text-center md:px-8'>
        <span className='text-[13px] text-[#636366]'>( areuout )</span>
        <p className='m-0 text-[clamp(26px,2.6vw,36px)] leading-tight font-medium tracking-[-0.025em]'>
          Die Party-App für Leipzig. Finde heraus, was heute Abend los ist, plane deine eigene Party und sieh, wer kommt.
        </p>
        <AppStoreBadge />
        <span className='text-[13px] text-[#636366]'>Kostenlos. Ohne Werbung. Android folgt.</span>
      </section>

      {/* So funktioniert’s */}
      <section id='so' className={`${wrap} scroll-mt-24 pt-20 md:pt-24`}>
        <SectionHead pill='So funktioniert’s' title='Ein Link statt Gruppenchat' text='Datum, Ort, Gästeliste und Chat: alles zu deiner Party an einem Ort.' />
        <div className='flex flex-wrap gap-4'>
          <div className={`${tile} flex min-h-[560px] flex-[1_1_380px] flex-col md:min-h-[640px]`}>
            <div className='flex min-h-[340px] flex-1 items-end justify-center overflow-hidden pt-10 md:min-h-[380px]'>
              <PhoneShot src='/website/app-parties-2026-12.jpg' alt='Die Parties-Seite der App' className='h-full max-h-[420px] w-[min(300px,72%)]' />
            </div>
            <div className='flex flex-col gap-6 p-8'>
              <h3 className='m-0 text-[28px] leading-[1.18] font-medium tracking-[-0.025em]'>
                <TwoTone lead='Entdecken.' rest='Sieh auf einen Blick, welche Partys in Leipzig anstehen, gefiltert nach Tag, Preis und Art.' />
              </h3>
              <ArrowButton href='#funktionen'>Alle Funktionen</ArrowButton>
            </div>
          </div>

          <div className='flex min-w-0 flex-[2_1_560px] flex-col gap-4'>
            <div className='flex flex-wrap gap-4'>
              <div className={`${tile} flex h-[312px] flex-[1_1_300px] flex-col`}>
                {/* Ausschnitt aus der Partyseite: Titel und die drei Antworten. */}
                <div className='relative h-[150px] overflow-hidden bg-black'>
                  <Image src='/website/app-detail-2026-12.jpg' alt='Partyseite mit den Antworten Dabei, Nicht dabei und Vielleicht' width={300} height={652} sizes='300px' className='absolute top-[-196px] left-1/2 w-[300px] max-w-none -translate-x-1/2' />
                </div>
                <h3 className='m-0 px-7 py-[22px] text-[24px] leading-[1.2] font-medium tracking-[-0.02em]'>
                  <TwoTone lead='Zusagen.' rest='Dabei, nicht dabei oder vielleicht. Der Host sieht es sofort.' />
                </h3>
              </div>
              <div className={`${tile} flex h-[312px] flex-[1_1_240px] flex-col justify-between p-7`}>
                <div className='flex size-16 items-center justify-center rounded-[20px] bg-[#1E5CFF] text-white'>
                  <svg width='30' height='30' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='1.8' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'><rect x='4' y='11' width='16' height='10' rx='2.5' /><path d='M8 11V8a4 4 0 0 1 8 0v3' /></svg>
                </div>
                <div>
                  <p className='m-0 mb-1.5 text-[44px] font-semibold tracking-[-0.04em]'>Privat</p>
                  <p className='m-0 text-[14px] leading-[1.45] text-[#636366]'>Die genaue Adresse sehen nur Gäste, die der Host reinlässt.</p>
                </div>
              </div>
            </div>
            <div className={`${tile} flex min-h-[312px] flex-1 flex-wrap items-stretch`}>
              <div className='flex flex-[1_1_300px] flex-col justify-end p-8'>
                <h3 className='m-0 text-[28px] leading-[1.18] font-medium tracking-[-0.025em]'>
                  <TwoTone lead='Hingehen.' rest='Mit Freunden, im Party-Chat abgesprochen, bevor es losgeht.' />
                </h3>
              </div>
              <div className='flex max-h-[312px] flex-[0_1_300px] items-end justify-center overflow-hidden pt-7'>
                <PhoneShot src='/website/app-chat-2026-12.jpg' alt='Party-Chat in der App' className='h-[284px] w-[250px]' />
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* Funktionen */}
      <section id='funktionen' className={`${wrap} scroll-mt-24 pt-24 md:pt-36`}>
        <SectionHead pill='Funktionen' title='Alles für deinen Abend' text='Alle Infos zu deiner Party in einer App. Für Gäste, die etwas suchen, und für Hosts, die etwas planen.' />
        <SwipeRow label='Funktionen' grid='md:grid md:grid-cols-2 lg:grid-cols-3'>
          {FEATURES.map((feature) => (
            <div key={feature.title} className={`${tile} flex min-h-[240px] w-full flex-col justify-between gap-7 p-7`}>
              <div className='flex size-12 items-center justify-center rounded-full bg-white'>
                <svg width='22' height='22' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='1.8' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'><path d={feature.icon} /></svg>
              </div>
              <div>
                <h3 className='m-0 mb-2 text-[20px] font-semibold tracking-[-0.015em]'>{feature.title}</h3>
                <p className='m-0 text-[15px] leading-normal text-[#636366]'>{feature.text}</p>
              </div>
            </div>
          ))}
        </SwipeRow>
      </section>

      {/* Für Hosts */}
      <section className={`${wrap} pt-24 md:pt-36`}>
        <div className='relative flex min-h-[520px] items-end overflow-hidden rounded-[36px] bg-[#0B0B0C]'>
          <Image src='/website/party-8.jpg' alt='' fill sizes='1280px' className='object-cover opacity-75' />
          <div aria-hidden='true' className='absolute inset-0 bg-gradient-to-r from-black/80 to-black/10' />
          <div className='relative flex max-w-[600px] flex-col gap-6 p-8 text-white md:p-14'>
            <Pill className='bg-white/15 text-white'>Für Hosts</Pill>
            <h2 className='m-0 text-[clamp(34px,3.4vw,48px)] leading-[1.08] font-medium tracking-[-0.035em]'>
              Du schmeißt eine Party? <span className='text-white/60'>Erstell sie in einer Minute und teil deinen Einladungslink.</span>
            </h2>
            <p className='m-0 text-[17px] leading-normal text-white/80'>Alles, was deine Gäste wissen müssen, auf einen Blick. Du siehst, wer zusagt, wer noch überlegt und wer auf der Warteliste steht, und nimmst Anfragen mit einem Tippen an.</p>
            <ul className='m-0 flex list-none flex-wrap gap-2 p-0'>
              {HOST_FEATURES.map((item) => (
                <li key={item} className='rounded-full bg-white/15 px-3.5 py-1.5 text-[14px] text-white backdrop-blur-md'>{item}</li>
              ))}
            </ul>
            <ArrowButton href='#laden' light>Party erstellen</ArrowButton>
          </div>
        </div>
      </section>

      {/* Für Clubs */}
      <section className={`${wrap} pt-4`}>
        <div className={`${tile} flex flex-wrap justify-between gap-8 px-8 py-12 md:px-14`}>
          <div className='flex max-w-[640px] flex-col gap-[18px]'>
            <Pill className='bg-white'>Bald</Pill>
            <h2 className='m-0 text-[32px] leading-[1.15] font-medium tracking-[-0.03em]'>
              <TwoTone lead='Für Clubs und Veranstalter.' rest='Stell deine Partys bald selbst auf areuout ein, mit eigenem Dashboard.' />
            </h2>
          </div>
          <div className='flex self-end'>
            <ArrowButton href='/kontakt'>Kontakt aufnehmen</ArrowButton>
          </div>
        </div>
      </section>

      {/* Schluss */}
      <section className='mx-auto flex max-w-[900px] flex-col items-center gap-8 px-5 pt-28 pb-6 md:pt-44 md:pb-10 text-center md:px-8'>
        <LogoTile size={96} radius={22} />
        <h2 className='m-0 text-[clamp(48px,6vw,88px)] leading-[0.98] font-semibold tracking-[-0.05em]'>Bist du heute<br />Abend dabei?</h2>
        <AppStoreBadge />
      </section>
    </>
  )
}
