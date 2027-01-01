'use client'

import Link from 'next/link'
import { useState } from 'react'
import { CONTACT_TOPICS, type ContactTopic } from './contact'

const field = 'w-full rounded-2xl border border-transparent bg-[#2C2C2E] px-[18px] py-[15px] text-[16px] text-[#F5F5F7] outline-none placeholder:text-[#8E8E93] focus:border-brand focus:ring-4 focus:ring-brand/20'
const label = 'text-[13px] font-medium text-[#D1D1D6]'

type State = 'idle' | 'sending' | 'sent' | 'error'

export default function ContactForm({ initialTopic }: { initialTopic: ContactTopic }) {
  const [topic, setTopic] = useState<ContactTopic>(initialTopic)
  const [state, setState] = useState<State>('idle')
  const current = CONTACT_TOPICS.find((t) => t.id === topic) ?? CONTACT_TOPICS[0]

  async function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = new FormData(event.currentTarget)
    setState('sending')
    const response = await fetch('/api/kontakt', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ topic, ...Object.fromEntries(form) }),
    }).catch(() => null)
    setState(response?.ok ? 'sent' : 'error')
  }

  if (state === 'sent') {
    return (
      <div role='status' className='flex flex-col items-start gap-3 rounded-[28px] bg-[#1C1C1E] p-8'>
        <div className='flex size-12 items-center justify-center rounded-full bg-brand text-white'>
          <svg width='22' height='22' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='2.2' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'><path d='M5 12.5l4.5 4.5L19 7.5' /></svg>
        </div>
        <p className='m-0 text-[22px] font-semibold tracking-[-0.02em]'>Danke, deine Nachricht ist angekommen</p>
        <p className='m-0 text-[15px] leading-normal text-[#A1A1A6]'>Wir antworten dir an die E-Mail-Adresse, die du angegeben hast.</p>
      </div>
    )
  }

  return (
    <form onSubmit={submit} className='flex flex-col gap-[22px] rounded-[28px] bg-[#1C1C1E] p-6 md:p-8'>
      <fieldset className='m-0 flex flex-col gap-3 border-0 p-0'>
        <legend className={`${label} mb-3 p-0`}>Worum geht’s?</legend>
        <div className='flex flex-wrap gap-2'>
          {CONTACT_TOPICS.map((t) => (
            <button
              key={t.id}
              type='button'
              aria-pressed={topic === t.id}
              onClick={() => setTopic(t.id)}
              className={`inline-flex h-11 items-center rounded-full px-[18px] text-[15px] font-medium transition-colors ${topic === t.id ? 'bg-brand text-white' : 'bg-[#2C2C2E] text-[#F5F5F7] hover:bg-[#3A3A3C]'}`}
            >
              {t.label}
            </button>
          ))}
        </div>
      </fieldset>
      <div className='flex flex-wrap gap-4'>
        <label className='flex flex-[1_1_220px] flex-col gap-2'>
          <span className={label}>Name</span>
          <input name='name' type='text' required maxLength={100} autoComplete='name' placeholder='Vor- und Nachname' className={field} />
        </label>
        <label className='flex flex-[1_1_220px] flex-col gap-2'>
          <span className={label}>E-Mail</span>
          <input name='email' type='email' required maxLength={200} autoComplete='email' placeholder='du@beispiel.de' className={field} />
        </label>
      </div>
      {topic === 'club' ? (
        <label className='flex flex-col gap-2'>
          <span className={label}>Club oder Veranstalter</span>
          <input name='club' type='text' maxLength={100} placeholder='Name des Clubs' className={field} />
        </label>
      ) : null}
      <label className='flex flex-col gap-2'>
        <span className={label}>Nachricht</span>
        <textarea name='message' required rows={6} maxLength={5000} placeholder={current.placeholder} className={`${field} resize-y leading-normal`} />
      </label>
      {/* Für Menschen unsichtbar. Füllt es jemand aus, ist es ein Bot. */}
      <input name='website' type='text' tabIndex={-1} autoComplete='off' aria-hidden='true' className='hidden' />
      <p className='m-0 text-[14px] leading-[1.45] text-[#D1D1D6]'>
        Deine Nachricht wird per E-Mail an uns weitergeleitet. Mehr dazu in der <Link href='/datenschutz' className='underline'>Datenschutzerklärung</Link>.
      </p>
      <div className='flex flex-wrap items-center gap-4'>
        <button
          type='submit'
          disabled={state === 'sending'}
          className='inline-flex h-[52px] items-center gap-3 rounded-full bg-brand pr-2 pl-[22px] text-[15px] font-medium text-white hover:bg-brand-hover disabled:opacity-60'
        >
          {state === 'sending' ? 'Wird gesendet …' : 'Nachricht senden'}
          <span className='flex size-[38px] items-center justify-center rounded-full bg-white text-brand'>
            <svg width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='currentColor' strokeWidth='2.2' strokeLinecap='round' strokeLinejoin='round' aria-hidden='true'><path d='M5 12h14M13 6l6 6-6 6' /></svg>
          </span>
        </button>
        {state === 'error' ? (
          <span role='alert' className='text-[15px] font-medium text-[#FF6961]'>Das hat leider nicht geklappt. Versuch es gleich noch einmal.</span>
        ) : null}
      </div>
    </form>
  )
}
