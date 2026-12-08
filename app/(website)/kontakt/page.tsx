import type { Metadata } from 'next'
import Image from 'next/image'
import ContactForm from '@/features/website/ContactForm'
import { isContactTopic } from '@/features/website/contact'
import { Pill, TwoTone } from '@/features/website/parts'

// Kontakt (Arthur 2026-12-08). Vorlage: Artboard „Kontakt“ auf dem Canvas
// „areuout Website Mockups“. Das Formular schickt über app/api/kontakt eine E-Mail.

export const metadata: Metadata = {
  title: 'Kontakt · areuout',
  description: 'Frage zur App, Feedback oder du willst mit deinem Club dabei sein: Schreib uns.',
}

const FAQ = [
  ['Was kostet areuout?', 'Nichts. areuout ist kostenlos und bleibt es auch, ohne Werbung und ohne Abo.'],
  ['Gibt es areuout für Android?', 'Noch nicht. Die Android-App ist als Nächstes dran.'],
  ['Wer sieht die Adresse meiner Party?', 'Bei privaten Partys nur die Gäste, die du reinlässt. Alle anderen sehen die genaue Adresse nicht.'],
  ['Wie lösche ich meinen Account?', 'In der App unter Profil, Account, Account löschen. Deine Daten werden dabei gelöscht.'],
  ['Kann mein Club seine Partys einstellen?', 'Bald mit eigenem Dashboard. Schreib uns über das Formular, dann nehmen wir dich vorher schon auf.'],
]

export default async function ContactPage({ searchParams }: { searchParams: Promise<{ thema?: string }> }) {
  const { thema } = await searchParams
  const initialTopic = isContactTopic(thema) ? thema : 'support'

  return (
    <section className='mx-auto flex max-w-[1280px] flex-wrap items-start gap-4 px-5 pt-24 md:px-8'>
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

      <aside className='flex min-w-0 flex-[1_1_400px] flex-col gap-4'>
        <div className='relative flex min-h-[220px] items-end overflow-hidden rounded-[28px] bg-[#0B0B0C] text-white'>
          <Image src='/website/party-10.jpg' alt='' fill sizes='520px' className='object-cover' />
          <div aria-hidden='true' className='absolute inset-0 bg-gradient-to-t from-black/70 to-transparent' />
          <p className='relative m-0 p-7 text-[22px] leading-tight font-medium tracking-[-0.02em]'>
            Lieber direkt in der App? <span className='text-white/70'>Unter Profil findest du alles zu deinem Account.</span>
          </p>
        </div>

        <div className='rounded-[28px] bg-[#EDEDF0] px-7 py-3'>
          <h2 className='mt-4 mb-2 text-[22px] font-semibold tracking-[-0.02em]'>Häufige Fragen</h2>
          {FAQ.map(([question, answer], index) => (
            <details key={question} open={index === 0} className='group border-t border-[#DCDCE0]'>
              <summary className='flex min-h-14 cursor-pointer list-none items-center justify-between gap-4 py-4 text-[16px] font-medium [&::-webkit-details-marker]:hidden'>
                {question}
                <span aria-hidden='true' className='flex size-7 flex-none items-center justify-center rounded-full bg-white text-[18px] leading-none transition-transform group-open:rotate-45'>+</span>
              </summary>
              <p className='m-0 mb-[18px] max-w-[440px] text-[15px] leading-relaxed text-[#636366]'>{answer}</p>
            </details>
          ))}
        </div>
      </aside>
    </section>
  )
}
