import Image from 'next/image'
import { APP_STORE_URL } from '@/features/landing/AppLinkScreen'
import { LogoSymbol } from './Logo'
import s from './Hero.module.css'

// Hero der Startseite (Arthur 2026-12-11). Die schwebenden Bausteine sind dem dunklen Design
// der App nachgebaut (Upcoming-Karte, Zusage-Leiste, Teilnehmer, Explore-Karten, Party-Chat),
// mit Stockfotos von Unsplash statt Initialen. Sie sind nur Schmuck und für Screenreader
// ausgeblendet.

const GUESTS = [
  { name: 'Lena Hoffmann', photo: 'lena', state: '✓' },
  { name: 'Max Becker', photo: 'max', state: '✓' },
  { name: 'Sophie Wagner', photo: 'sophie', state: '✓' },
  { name: 'Jonas Schulz', photo: 'jonas', state: '?' },
]

const FAN = [
  { title: 'Laser Rave', time: 'Fr. 22:00', photo: 'party-2', style: { left: 6, transform: 'rotate(-11deg) translateY(12px)' } },
  { title: 'Open-air Velvet', time: 'Sa. 20:00', photo: 'party-10', style: { left: 104, zIndex: 1 } },
  { title: 'Lenas Geburtstag', time: 'So. 19:00', photo: 'party-7', style: { left: 202, transform: 'rotate(11deg) translateY(12px)' } },
]

function Avatar({ photo }: { photo: string }) {
  return <Image src={`/website/avatars/${photo}.jpg`} alt='' width={64} height={64} className={s.avatar} />
}

export default function Hero() {
  return (
    <section id='laden' className={`${s.hero} scroll-mt-24`}>
      <span className={s.eyebrow}>
        <span className={s.eyebrowDot}><LogoSymbol className='h-3 w-auto' /></span>
        Die Party-App für Leipzig
      </span>
      <h1 className={s.title}>Was geht heute Abend? <span className={s.soft}>Hier steht’s.</span></h1>
      <p className={s.sub}>Finde Partys in Leipzig und sieh, wer hingeht. Und wenn du selbst feierst, planst du alles in derselben App.</p>
      <div className={s.ctas}>
        <a href={APP_STORE_URL} className={`${s.btn} ${s.dark}`}>App laden</a>
        <a href='#so' className={`${s.btn} ${s.line}`}>So funktioniert’s</a>
      </div>
      <p className={s.note}>Kostenlos. Ohne Werbung. Android folgt.</p>

      <div className={s.stage}>
        <div aria-hidden='true' className={s.arc} />

        <div aria-hidden='true' className={`${s.card} ${s.up}`}>
          <div className={s.upBg} />
          <div className={s.upDate}>
            <div className={s.upMonth}>DEZ</div>
            <div className={s.upDay}>20</div>
            <div className={s.upWeekday}>Sa.</div>
          </div>
          <div className={s.upDivider} />
          <div className={s.upText}>
            <div className={s.upTitle}>Techno Night</div>
            <div className={s.upMeta}>23:00 · Twenty-One</div>
          </div>
          <div className={s.upStar}>
            <svg width='18' height='18' viewBox='0 0 24 24' fill='none' stroke='#fff' strokeWidth='2' strokeLinejoin='round'>
              <path d='M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8-4.3-4.1 5.9-.9z' />
            </svg>
          </div>
        </div>

        <div aria-hidden='true' className={`${s.card} ${s.rsvp}`}>
          <span className={`${s.rsvpItem} ${s.rsvpOn}`}><i className={s.rsvpIcon}>✓</i>Dabei</span>
          <span className={s.rsvpItem}><i className={s.rsvpIcon}>✕</i>Nicht dabei</span>
          <span className={s.rsvpItem}><i className={s.rsvpIcon}>?</i>Vielleicht</span>
        </div>

        <div aria-hidden='true' className={`${s.card} ${s.guests}`}>
          {GUESTS.map((guest) => (
            <div key={guest.name} className={s.guestRow}>
              <Avatar photo={guest.photo} />
              <span className={s.guestName}>{guest.name}</span>
              <span className={s.guestState}>{guest.state}</span>
              <span className={s.chevron}>›</span>
            </div>
          ))}
        </div>

        <div className={s.phone}>
          <Image src='/website/app-parties-2026-12b.jpg' alt='Die Parties-Seite der App' width={603} height={1311} sizes='330px' priority />
        </div>

        <div aria-hidden='true' className={`${s.card} ${s.fan}`}>
          {FAN.map((party) => (
            <div key={party.title} className={s.photoCard} style={{ ...party.style, backgroundImage: `url(/website/${party.photo}.jpg)` }}>
              <div className={s.photoCaption}><b>{party.title}</b><span>{party.time}</span></div>
            </div>
          ))}
          <span className={s.pin} />
        </div>

        <div aria-hidden='true' className={`${s.card} ${s.chat}`}>
          <div className={s.sender}>Max B.</div>
          <div className={s.msg}>
            <span className={s.msgSpacer} />
            <div className={`${s.bubble} ${s.in} ${s.withReaction}`}>Ich bring meine Boxen mit<span className={s.reaction}>❤️‼️ 4</span></div>
          </div>
          <div className={s.msg}>
            <Avatar photo='max' />
            <div className={`${s.bubble} ${s.in}`}>Ab wann kann man kommen?</div>
          </div>
          <div className={s.time}>Heute 13:33</div>
          <div className={s.msg}>
            <div className={`${s.bubble} ${s.out} ${s.withReaction}`}>Ab 20 Uhr. Klingelt einfach unten.<span className={`${s.reaction} ${s.reactionLeft}`}>👍 2</span></div>
          </div>
        </div>
      </div>
    </section>
  )
}
