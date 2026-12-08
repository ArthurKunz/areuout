// Die Themen des Kontaktformulars. Geteilt zwischen dem Formular und app/api/kontakt.
export const CONTACT_TOPICS = [
  { id: 'support', label: 'Hilfe zur App', placeholder: 'Was funktioniert nicht? Beschreib kurz, was du gemacht hast.' },
  { id: 'club', label: 'Club oder Veranstalter', placeholder: 'Erzähl uns von deinem Club und deinen Partys.' },
  { id: 'presse', label: 'Presse', placeholder: 'Für welches Medium schreibst du und was brauchst du?' },
  { id: 'feedback', label: 'Feedback und Ideen', placeholder: 'Was sollen wir als Nächstes bauen?' },
] as const

export type ContactTopic = (typeof CONTACT_TOPICS)[number]['id']

export function isContactTopic(value: unknown): value is ContactTopic {
  return CONTACT_TOPICS.some((t) => t.id === value)
}
