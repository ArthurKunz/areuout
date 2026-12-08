import type { MetadataRoute } from 'next'
import { siteUrl } from '@/lib/site'

// Nur die sechs Seiten, die in einen Suchindex gehören. Einladungs-, Gast- und
// Profil-Links findet man, indem jemand einem den Link gibt, nicht über eine Suchmaschine.
export default function sitemap(): MetadataRoute.Sitemap {
  const base = siteUrl()
  const updated = new Date('2026-08-21')

  return [
    { url: `${base}/`, lastModified: new Date('2026-12-08'), changeFrequency: 'monthly', priority: 1 },
    { url: `${base}/ueber-uns`, lastModified: new Date('2026-12-08'), changeFrequency: 'monthly', priority: 0.6 },
    { url: `${base}/kontakt`, lastModified: new Date('2026-12-08'), changeFrequency: 'monthly', priority: 0.6 },
    { url: `${base}/impressum`, lastModified: updated, changeFrequency: 'yearly', priority: 0.3 },
    { url: `${base}/datenschutz`, lastModified: updated, changeFrequency: 'yearly', priority: 0.3 },
    { url: `${base}/nutzungsbedingungen`, lastModified: updated, changeFrequency: 'yearly', priority: 0.3 },
  ]
}
