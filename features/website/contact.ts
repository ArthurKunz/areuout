// Die Themen des Kontaktformulars. Geteilt zwischen dem Formular und app/api/kontakt.
// `to`: das Postfach (iCloud, areuout.com), das dieses Thema bekommt (Arthur 2026-12-18).
export const CONTACT_TOPICS = [
  { id: 'support', label: 'Hilfe zur App', to: 'support@areuout.com', placeholder: 'Was funktioniert nicht? Beschreib kurz, was du gemacht hast.' },
  { id: 'club', label: 'Club oder Veranstalter', to: 'partners@areuout.com', placeholder: 'Erzähl uns von deinem Club und deinen Partys.' },
  { id: 'presse', label: 'Presse', to: 'hello@areuout.com', placeholder: 'Für welches Medium schreibst du und was brauchst du?' },
  { id: 'feedback', label: 'Feedback und Ideen', to: 'hello@areuout.com', placeholder: 'Was sollen wir als Nächstes bauen?' },
] as const

export type ContactTopic = (typeof CONTACT_TOPICS)[number]['id']

export function isContactTopic(value: unknown): value is ContactTopic {
  return CONTACT_TOPICS.some((t) => t.id === value)
}
