import { Inter } from 'next/font/google'
import SiteFooter from '@/features/website/SiteFooter'
import SiteHeader from '@/features/website/SiteHeader'

// Die Website (Arthur 2026-12-08, Mockups auf dem Canvas „areuout Website Mockups“): hell,
// ruhig, Apple-nah. Sie hat bewusst ein eigenes Aussehen und nicht das dunkle Glas der
// früheren Web-App aus DESIGN.md. Apple-Geräte bekommen San Francisco, alle anderen Inter.
const inter = Inter({ subsets: ['latin'], variable: '--font-inter', display: 'swap' })

export default function WebsiteLayout({ children }: { children: React.ReactNode }) {
  return (
    <div
      className={`${inter.variable} min-h-dvh bg-[#F7F7F8] pr-[env(safe-area-inset-right)] pl-[env(safe-area-inset-left)] text-[#1D1D1F] antialiased [-webkit-tap-highlight-color:transparent]`}
      style={{ fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Text", var(--font-inter), system-ui, sans-serif' }}
    >
      <SiteHeader />
      <main>{children}</main>
      <SiteFooter />
    </div>
  )
}
