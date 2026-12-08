import Link from 'next/link'
import { LogoPlaceholder } from './parts'

const COLUMNS = [
  { title: 'App', links: [['/#so', 'So funktioniert’s'], ['/#funktionen', 'Funktionen'], ['/#laden', 'Download']] },
  { title: 'areuout', links: [['/ueber-uns', 'Über uns'], ['/kontakt', 'Kontakt'], ['/ueber-uns#presse', 'Presse']] },
  { title: 'Rechtliches', links: [['/impressum', 'Impressum'], ['/datenschutz', 'Datenschutz'], ['/nutzungsbedingungen', 'Nutzungsbedingungen']] },
]

export default function SiteFooter() {
  return (
    <footer className='mt-20 border-t border-[#E3E3E6] md:mt-[120px]'>
      <div className='mx-auto flex max-w-[1280px] flex-wrap justify-between gap-10 px-5 pt-12 pb-8 md:gap-12 md:px-8 md:pt-14 md:pb-10'>
        <div className='flex max-w-[300px] flex-col gap-3.5'>
          <span className='flex items-center gap-2.5 text-[18px] font-semibold tracking-[-0.02em]'>
            <LogoPlaceholder size={28} radius={8} />
            areuout
          </span>
          <p className='m-0 text-[14px] leading-normal text-[#636366]'>Die Party-App für Leipzig. Gemacht in Leipzig.</p>
        </div>
        <div className='grid w-full grid-cols-2 gap-x-6 gap-y-8 sm:flex sm:w-auto sm:flex-wrap sm:gap-x-[72px] sm:gap-y-10'>
          {COLUMNS.map((column) => (
            <div key={column.title} className='flex flex-col gap-0 text-[15px] md:gap-3 md:text-[14px]'>
              <span className='mb-1 text-[13px] text-[#636366] md:mb-0'>{column.title}</span>
              {column.links.map(([href, label]) => (
                <Link key={href} href={href} className='inline-flex min-h-11 items-center hover:text-[#1E5CFF] md:min-h-0'>{label}</Link>
              ))}
            </div>
          ))}
        </div>
      </div>
      <div className='mx-auto max-w-[1280px] px-5 pb-[max(40px,env(safe-area-inset-bottom))] text-[13px] text-[#636366] md:px-8'>© 2026 areuout · Leipzig</div>
    </footer>
  )
}
