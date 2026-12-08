'use client'

import { Children, useRef, useState, type ReactNode } from 'react'

// Kachel-Reihe, die auf dem Handy seitlich wischbar ist und ab md als Raster steht.
// Auf dem Handy: Karten rasten ein (scroll-snap), die nächste Karte schaut am Rand hervor,
// damit klar ist, dass es weitergeht, und Punkte darunter zeigen, wo man gerade ist.
// `bleed` lässt die Reihe bis an den Rand ihres Containers laufen; es muss zum Innenabstand
// des Containers passen (Standard: Seitenrand px-5).

export default function SwipeRow({
  children,
  label,
  grid,
  bleed = '-mx-5 px-5 scroll-px-5',
  dark = false,
}: {
  children: ReactNode
  label: string
  grid: string
  bleed?: string
  dark?: boolean
}) {
  const items = Children.toArray(children)
  const rowRef = useRef<HTMLUListElement>(null)
  const [active, setActive] = useState(0)

  const onScroll = () => {
    const row = rowRef.current
    if (!row || !row.firstElementChild) return
    const step = (row.firstElementChild as HTMLElement).offsetWidth + 12
    const atEnd = row.scrollLeft + row.clientWidth >= row.scrollWidth - 4
    setActive(atEnd ? items.length - 1 : Math.round(row.scrollLeft / step))
  }

  return (
    <div>
      <ul
        ref={rowRef}
        aria-label={label}
        onScroll={onScroll}
        className={`m-0 flex list-none snap-x snap-mandatory gap-3 overflow-x-auto overscroll-x-contain p-0 [scrollbar-width:none] md:mx-0 md:snap-none md:gap-4 md:overflow-visible md:px-0 [&::-webkit-scrollbar]:hidden ${bleed} ${grid}`}
      >
        {items.map((item, index) => (
          <li key={index} className='flex w-[84%] max-w-[360px] flex-none snap-start md:w-auto md:max-w-none'>
            {item}
          </li>
        ))}
      </ul>
      <div aria-hidden='true' className='mt-5 flex justify-center gap-2 md:hidden'>
        {items.map((_, index) => (
          <span
            key={index}
            className={`h-[7px] rounded-full transition-all duration-300 ${index === active ? `w-5 ${dark ? 'bg-white' : 'bg-[#1D1D1F]'}` : `w-[7px] ${dark ? 'bg-white/35' : 'bg-[#C7C7CC]'}`}`}
          />
        ))}
      </div>
    </div>
  )
}
