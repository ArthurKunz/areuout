import type { NextConfig } from 'next'

// Fuenf Kopfzeilen auf jeder Antwort. Vercel setzt von sich aus keine davon, und Next
// auch nicht — ohne sie liefert die App genau die Vorgaben aus, die ein Browser
// annimmt, wenn ihm niemand etwas sagt.
//
// Was hier BEWUSST fehlt, ist eine Content-Security-Policy. Sie muesste Google Maps
// (Static-Bilder), Photon (fetch), Supabase (REST, Storage, Realtime) und die eigenen
// Inline-Styles einzeln erlauben; eine zu enge Regel bricht die Karte oder die
// Adresssuche, ohne dass es beim Bauen auffaellt. Das gehoert in eine eigene Runde mit
// Report-Only-Modus davor, nicht in eine Zeile nebenbei.
const SECURITY_HEADERS = [
  // Clickjacking. Die App hat Schaltflaechen, die ein Konto samt aller Partys
  // unwiderruflich loeschen — die haben in einem fremden iframe nichts zu suchen.
  { key: 'X-Frame-Options', value: 'DENY' },
  // Der moderne Zwilling davon, den Firefox und Chrome bevorzugt lesen.
  { key: 'Content-Security-Policy', value: 'frame-ancestors \'none\'' },
  // Ein Einladungslink traegt den Code, der die Party schuetzt. Ohne diese Zeile
  // schickt der Browser die volle Adresse als Referer mit, sobald jemand auf der
  // Party-Seite die Karte antippt — der Code stuende dann in Googles Protokoll.
  { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
  // Kein MIME-Sniffing: ein hochgeladenes Bild bleibt ein Bild, auch wenn jemand
  // etwas anderes hineingeschrieben hat.
  { key: 'X-Content-Type-Options', value: 'nosniff' },
  // Die App fragt nie nach Standort, Kamera oder Mikrofon. Dann soll auch nichts, was
  // in ihr laeuft, danach fragen koennen.
  { key: 'Permissions-Policy', value: 'geolocation=(), camera=(), microphone=(), payment=(), usb=()' },
]

// Die Web-App gibt es seit 2026-12-08 nicht mehr, nur noch die iOS-App. Wer noch eine
// alte Adresse der Web-App offen hat, landet auf der Startseite statt auf einer 404.
const OLD_APP_PATHS = ['/login', '/onboarding', '/explore', '/my-parties', '/hosting', '/create', '/me', '/admin']

// Ziel der QR-Codes auf den gedruckten Stickern: /s/1, /s/2, /s/3, ein Pfad je Motiv.
// Die Pfade stehen auf Papier und duerfen nie wegfallen. Das Ziel darf sich aendern,
// deshalb ist die Weiterleitung nicht permanent.
const APP_STORE_URL = 'https://apps.apple.com/de/app/id6830150673'
const STICKER_PATHS = ['/s', '/s/:motif']

// Android-Handys landen auf der Startseite („Android folgt“), bis die App im Play Store ist.
// Dann hier die Adresse aus dem Play Store eintragen: Sticker, QR-Codes und der Knopf
// „App laden“ auf den Einladungsseiten (/app) führen danach alle dorthin.
const ANDROID_URL = '/'
const GET_APP_PATHS = [...STICKER_PATHS, '/app']

// Hauptadresse ist seit 2026-12-19 www.areuout.com (Arthur). www.areuout.de bleibt für
// immer erreichbar, weil gedruckte QR-Codes (areuout.de/s/…) und ältere App-Versionen
// darauf zeigen, und leitet hier alles dauerhaft auf .com weiter.
// Ausnahme /.well-known/: Apple lädt dort die Datei, die geteilte Links in der App öffnet,
// und folgt dabei keiner Weiterleitung. Ohne sie öffneten Links in älteren Apps nur noch
// die Website. Die übrigen .de-Varianten (ohne www, areyouout.de) leitet Vercel selbst um.
const OLD_DOMAIN = 'www\\.areuout\\.de'
const NEW_ORIGIN = 'https://www.areuout.com'

const nextConfig: NextConfig = {
  allowedDevOrigins: ['192.168.188.167', '192.168.0.*', '192.168.1.*', '10.0.0.*', 'survive-congenial-survival.ngrok-free.dev'],
  async redirects() {
    return [
      {
        source: '/:path((?!\\.well-known/).*)',
        has: [{ type: 'host' as const, value: OLD_DOMAIN }],
        destination: `${NEW_ORIGIN}/:path`,
        permanent: true,
      },
      ...GET_APP_PATHS.map((source) => ({
        source,
        has: [{ type: 'header' as const, key: 'user-agent', value: '.*Android.*' }],
        destination: ANDROID_URL,
        permanent: false,
      })),
      ...GET_APP_PATHS.map((source) => ({ source, destination: APP_STORE_URL, permanent: false })),
      ...OLD_APP_PATHS.flatMap((path) => [
        { source: path, destination: '/', permanent: false },
        { source: `${path}/:rest*`, destination: '/', permanent: false },
      ]),
    ]
  },
  async headers() {
    return [
      { source: '/:path*', headers: SECURITY_HEADERS },
      // Apple liest diese Datei, um zu entscheiden, welche Links die App oeffnen. Sie hat
      // keine Endung, also nennt ihr niemand einen Typ — Apple erwartet JSON.
      { source: '/.well-known/apple-app-site-association', headers: [{ key: 'Content-Type', value: 'application/json' }] },
    ]
  },
}

export default nextConfig
