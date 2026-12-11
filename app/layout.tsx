import type { Metadata, Viewport } from 'next';
import { siteUrl } from '@/lib/site';
import { DEFAULT_OG_IMAGE } from '@/lib/linkPreview';
import './globals.css';

export const metadata: Metadata = {
  // Ohne metadataBase kann Next relative Bildpfade in Open-Graph-Angaben nicht zu
  // absoluten Adressen auflösen und warnt bei jedem Build. Der Wert kommt aus der
  // Umgebung, damit hier keine Domain fest verdrahtet ist — siehe lib/site.ts.
  metadataBase: new URL(siteUrl()),
  title: 'areuout',
  description: 'Partys in Leipzig entdecken und selbst feiern. Als App für dein iPhone.',
  // Der Vorgabetext für alles, was keine eigene Vorschau mitbringt. Die Einladungs-
  // seite überschreibt ihn mit dem Namen der Party.
  openGraph: {
    title: 'areuout',
    description: 'Partys in Leipzig entdecken und selbst feiern. Als App für dein iPhone.',
    type: 'website',
    locale: 'de_DE',
    siteName: 'areuout',
    images: [DEFAULT_OG_IMAGE],
  },
  twitter: {
    card: 'summary_large_image',
    images: [DEFAULT_OG_IMAGE.url],
  },
};

export const viewport: Viewport = {
  width: 'device-width',
  initialScale: 1,
  viewportFit: 'cover',
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    // Google Translate and similar tools rewrite attributes on these two elements
    // before React hydrates, which React reports as a hydration mismatch.
    <html lang='de' suppressHydrationWarning>
      {/* bg-main auf dem body, nicht nur auf den Screens: sonst ist die Flaeche zwischen
          erstem Byte und erstem Paint die Standardfarbe des Browsers — also Weiss, bei
          einer durchgehend schwarzen App ein sichtbares Aufblitzen. */}
      <body className='font-sans bg-main' suppressHydrationWarning>
        {children}
      </body>
    </html>
  );
}