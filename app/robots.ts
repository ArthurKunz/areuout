import type { MetadataRoute } from 'next'
import { siteUrl } from '@/lib/site'

// An invite code is not guessable, but it is also not a password: the moment somebody
// pastes their link into a public post, a crawler may follow it and put the party —
// address included — into a search index that outlives the party itself. Nothing
// under /e/ is meant to be found by searching, only by being handed the link.
//
// Die Sitemap-Zeile braucht eine absolute URL. Die kommt jetzt aus lib/site.ts, also
// aus der Umgebung statt aus einer fest verdrahteten Domain.
export default function robots(): MetadataRoute.Robots {
  return {
    rules: {
      userAgent: '*',
      allow: '/',
      disallow: ['/e/', '/p/', '/u/', '/callback', '/forgot-password'],
    },
    sitemap: `${siteUrl()}/sitemap.xml`,
  }
}
