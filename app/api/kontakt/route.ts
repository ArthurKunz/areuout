import { NextResponse } from 'next/server'
import { CONTACT_TOPICS, isContactTopic } from '@/features/website/contact'

// Das Kontaktformular der Website (Arthur 2026-12-08): jede Nachricht geht als E-Mail über
// Resend (resend.com) an areuout. Gespeichert wird nichts.
//
// Das Postfach hängt am Thema (features/website/contact.ts): Hilfe → support@, Clubs →
// partners@, Presse und Feedback → hello@areuout.com.
//
// Zwei Variablen in Vercel:
//   RESEND_API_KEY  Schlüssel aus dem Resend-Konto.
//   CONTACT_FROM    Absender. Ohne eigene Domain bei Resend geht nur
//                   'areuout <onboarding@resend.dev>', und das nur an die Adresse des
//                   Resend-Kontos selbst.
// Fehlt eine davon, antwortet die Route mit 503 und das Formular zeigt einen Fehler.

const LIMITS = { name: 100, email: 200, club: 100, message: 5000 }

function text(value: unknown, max: number): string {
  return typeof value === 'string' ? value.trim().slice(0, max) : ''
}

export async function POST(request: Request) {
  const body = await request.json().catch(() => null)
  if (!body || typeof body !== 'object') return NextResponse.json({ error: 'bad_request' }, { status: 400 })

  // Das versteckte Feld füllen nur Bots aus. Sie bekommen ein Ja, damit sie nicht weiterprobieren.
  if (text(body.website, 200)) return NextResponse.json({ ok: true })

  const name = text(body.name, LIMITS.name)
  const email = text(body.email, LIMITS.email)
  const club = text(body.club, LIMITS.club)
  const message = text(body.message, LIMITS.message)
  const topic = isContactTopic(body.topic) ? body.topic : 'support'

  if (!name || !message || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return NextResponse.json({ error: 'invalid' }, { status: 400 })
  }

  const key = process.env.RESEND_API_KEY
  const from = process.env.CONTACT_FROM
  if (!key || !from) return NextResponse.json({ error: 'not_configured' }, { status: 503 })

  const entry = CONTACT_TOPICS.find((t) => t.id === topic) ?? CONTACT_TOPICS[0]
  const label = entry.label
  const lines = [`Thema: ${label}`, `Name: ${name}`, `E-Mail: ${email}`, club ? `Club: ${club}` : null, '', message]

  const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      from,
      to: [entry.to],
      reply_to: email,
      subject: `Kontakt (${label}): ${name}`,
      text: lines.filter((line) => line !== null).join('\n'),
    }),
  }).catch(() => null)

  if (!response?.ok) return NextResponse.json({ error: 'send_failed' }, { status: 502 })
  return NextResponse.json({ ok: true })
}
