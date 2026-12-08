import type { Metadata } from 'next'
import ContactForm from '@/features/website/ContactForm'
import { isContactTopic } from '@/features/website/contact'
import FaqList from '@/features/website/FaqList'
import { AppStoreBadge, Pill, TwoTone } from '@/features/website/parts'

// Kontakt (Arthur 2026-12-08). Vorlage: Artboard „Kontakt“ auf dem Canvas
// „areuout Website Mockups“. Das Formular schickt über app/api/kontakt eine E-Mail.

export const metadata: Metadata = {
  title: 'Kontakt · areuout',
  description: 'Frage zur App, Feedback oder du willst mit deinem Club dabei sein: Schreib uns.',
}

const FAQ: [string, string][] = [
  ['Was kostet areuout?', 'Nichts. areuout ist kostenlos und bleibt es auch, ohne Werbung und ohne Abo.'],
  ['Gibt es areuout für Android?', 'Noch nicht. Die Android-App ist als Nächstes dran.'],
  ['Wie komme ich auf eine private Party?', 'Über den Einladungslink des Hosts oder per Anfrage in der App. Sobald der Host dich reinlässt, siehst du die Adresse.'],
  ['Wer sieht die Adresse meiner Party?', 'Bei privaten Partys nur die Gäste, die du reinlässt. Alle anderen sehen die genaue Adresse nicht.'],
  ['Wie lösche ich meinen Account?', 'In der App unter Profil, Account, Account löschen. Deine Daten werden dabei gelöscht.'],
  ['Kann mein Club seine Partys einstellen?', 'Bald mit eigenem Dashboard. Schreib uns über das Formular, dann nehmen wir dich vorher schon auf.'],
]

export default async function ContactPage({ searchParams }: { searchParams: Promise<{ thema?: string }> }) {
  const { thema } = await searchParams
  const initialTopic = isContactTopic(thema) ? thema : 'support'

  return (
    <section className='mx-auto flex max-w-[1280px] flex-wrap items-start gap-4 px-5 pt-12 md:px-8 md:pt-24'>
      <div className='flex min-w-0 flex-[1.3_1_520px] flex-col gap-10'>
        <div className='flex flex-col gap-5'>
          <Pill>Kontakt</Pill>
          <h1 className='m-0 text-[clamp(48px,5.4vw,76px)] leading-none font-semibold tracking-[-0.05em]'>
            <TwoTone lead='Schreib uns.' rest='Wir lesen alles.' />
          </h1>
          <p className='m-0 max-w-[480px] text-[17px] leading-normal text-[#636366]'>
            Frage zur App, Idee für eine Funktion oder du willst mit deinem Club dabei sein: Schreib uns, wir melden uns bei dir.
          </p>
        </div>
        <ContactForm initialTopic={initialTopic} />
      </div>

      <aside className='flex min-w-0 flex-[1_1_400px] flex-col gap-4 md:sticky md:top-24'>
        <div className='rounded-[28px] bg-[#EDEDF0] px-7 pt-7 pb-3'>
          <h2 className='m-0 mb-4 text-[24px] font-semibold tracking-[-0.02em]'>Häufige Fragen</h2>
          <FaqList items={FAQ} />
        </div>

        <div className='flex flex-col gap-5 rounded-[28px] bg-[#EDEDF0] p-7'>
          <p className='m-0 text-[22px] leading-tight font-medium tracking-[-0.02em]'>
            <TwoTone lead='Noch nicht dabei?' rest='Lade areuout und sieh, was heute Abend in Leipzig los ist.' />
          </p>
          <div className='-m-2 self-start'>
            <AppStoreBadge />
          </div>
        </div>
      </aside>
    </section>
  )
}
