'use client'

import { useId, useState } from 'react'

// Häufige Fragen auf der Kontaktseite. Eigene Aufklapp-Logik statt <details>, damit die
// Antwort weich auf- und zugeht (grid-template-rows 0fr → 1fr) und das Plus als SVG
// sauber um seine Mitte dreht.

export default function FaqList({ items }: { items: [string, string][] }) {
  const [open, setOpen] = useState<number | null>(0)
  const baseId = useId()

  return (
    <ul className='m-0 list-none p-0'>
      {items.map(([question, answer], index) => {
        const isOpen = open === index
        const panelId = `${baseId}-${index}`
        return (
          <li key={question} className='border-t border-[#38383A]'>
            <button
              type='button'
              aria-expanded={isOpen}
              aria-controls={panelId}
              onClick={() => setOpen(isOpen ? null : index)}
              className='flex min-h-14 w-full cursor-pointer items-center justify-between gap-4 py-4 text-left text-[16px] font-medium text-[#F5F5F7]'
            >
              {question}
              <span aria-hidden='true' className='flex size-7 flex-none items-center justify-center rounded-full bg-brand text-white'>
                <svg
                  width='12'
                  height='12'
                  viewBox='0 0 12 12'
                  fill='none'
                  stroke='currentColor'
                  strokeWidth='1.8'
                  strokeLinecap='round'
                  className={`transition-transform duration-300 ease-out motion-reduce:transition-none ${isOpen ? 'rotate-45' : ''}`}
                >
                  <path d='M6 1v10M1 6h10' />
                </svg>
              </span>
            </button>
            <div
              id={panelId}
              role='region'
              className={`grid transition-[grid-template-rows,opacity] duration-300 ease-out motion-reduce:transition-none ${isOpen ? 'grid-rows-[1fr] opacity-100' : 'grid-rows-[0fr] opacity-0'}`}
            >
              <div className='overflow-hidden' inert={!isOpen}>
                <p className='m-0 max-w-[460px] pb-[18px] text-[15px] leading-relaxed text-[#A1A1A6]'>{answer}</p>
              </div>
            </div>
          </li>
        )
      })}
    </ul>
  )
}
