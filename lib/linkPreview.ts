import type { Metadata } from 'next'
import { siteUrl } from '@/lib/site'

// Bausteine für die Link-Vorschau in WhatsApp, iMessage und Co. (Open Graph).
//
// Eine Seite, die openGraph selbst setzt, ersetzt das openGraph des Root-Layouts ganz,
// das Standardbild erbt sie also nicht. Darum geht jede Vorschau über preview() und
// bekommt ohne eigenes Bild immer /og.png (Logo auf Schwarz).

export const DEFAULT_OG_IMAGE = { url: '/og.png', width: 1200, height: 630, alt: 'areuout' }

type Preview = {
  title: string
  description: string
  image?: string | null
  // Ein Profilbild ist quadratisch: als großes Bild wäre es abgeschnitten.
  smallImage?: boolean
  // Der geteilte Link: das App-Banner in Safari öffnet nach dem Laden genau ihn in der App.
  appPath?: string
}

export function preview({ title, description, image, smallImage, appPath }: Preview): Metadata {
  const images = image ? [{ url: image }] : [DEFAULT_OG_IMAGE]
  return {
    title,
    description,
    ...(appPath ? { itunes: { appId: '6830150673', appArgument: `${siteUrl()}${appPath}` } } : {}),
    openGraph: {
      title,
      description,
      type: 'website',
      locale: 'de_DE',
      siteName: 'areuout',
      images,
    },
    twitter: {
      card: image && smallImage ? 'summary' : 'summary_large_image',
      title,
      description,
      images: images.map((i) => i.url),
    },
    // Geteilte Links gehören in keinen Suchindex.
    robots: { index: false, follow: false },
  }
}

// "Sa., 20.12. · 22:00 Uhr" in deutscher Zeit.
export function partyWhen(eventDate: string): string {
  const d = new Date(eventDate)
  const day = d.toLocaleDateString('de-DE', {
    weekday: 'short',
    day: '2-digit',
    month: '2-digit',
    timeZone: 'Europe/Berlin',
  })
  const time = d.toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Berlin' })
  return `${day} · ${time} Uhr`
}
