import Link from 'next/link'
import { LogoPlaceholder } from './parts'

const COLUMNS = [
  { title: 'App', links: [['/#so', 'So funktioniert’s'], ['/#funktionen', 'Funktionen'], ['/#laden', 'Download']] },
  { title: 'areuout', links: [['/ueber-uns', 'Über uns'], ['/kontakt', 'Kontakt'], ['/ueber-uns#presse', 'Presse']] },
  { title: 'Rechtliches', links: [['/impressum', 'Impressum'], ['/datenschutz', 'Datenschutz'], ['/nutzungsbedingungen', 'Nutzungsbedingungen']] },
]

export default function SiteFooter() {
  return (
    <footer className='mt-[120px] border-t border-[#E3E3E6]'>
      <div className='mx-auto flex max-w-[1280px] flex-wrap justify-between gap-12 px-5 pt-14 pb-10 md:px-8'>
        <div className='flex max-w-[300px] flex-col gap-3.5'>
          <span className='flex items-center gap-2.5 text-[18px] font-semibold tracking-[-0.02em]'>
            <LogoPlaceholder size={28} radius={8} />
            areuout
          </span>
          <p className='m-0 text-[14px] leading-normal text-[#636366]'>Die Party-App für Leipzig. Gemacht in Leipzig.</p>
        </div>
        <div className='flex flex-wrap gap-x-[72px] gap-y-10'>
          {COLUMNS.map((column) => (
            <div key={column.title} className='flex flex-col gap-3 text-[14px]'>
              <span className='text-[13px] text-[#636366]'>{column.title}</span>
              {column.links.map(([href, label]) => (
                <Link key={href} href={href} className='hover:text-[#1E5CFF]'>{label}</Link>
              ))}
            </div>
          ))}
        </div>
      </div>
      <div className='mx-auto max-w-[1280px] px-5 pb-10 text-[13px] text-[#636366] md:px-8'>© 2026 areuout · Leipzig</div>
    </footer>
  )
}
