@AGENTS.md

# CLAUDE.md

areuout — a party app for 16 to 26 year olds in Leipzig. Hosts create a party, guests
RSVP through a shared link. Arthur runs it as a private individual: no business, no
monetisation, running costs paid privately. Free tiers are preferred, paid plans are
allowed where needed (see `Constraints.md` in the vault).

This file holds what you cannot read off the code — how to work, and the rules that
outlive any single change. Everything factual has a home elsewhere; see 'Where to look'.

Sections 1 to 4 are adapted from `multica-ai/andrej-karpathy-skills`. **Tradeoff:** they
bias toward caution over speed. For trivial tasks, use judgment.

## Working with Arthur

- Address him as Arthur in every reply.
- Ask before committing, before pushing, and before writing anything into the vault.
- End every reply with a summary of all changes in bullet points.
- Keep this file current after a change. Never add a 'Current state' section, and never
  reintroduce one.

Commit format: `KEYWORD(file or feature): what changed and why`

`feat` new feature · `fix` bug fix · `refactor` no behaviour change · `style` formatting
and small UI · `docs` · `test` · `chore` maintenance · `perf` · `build` build config ·
`ci` GitHub Actions. Always push after a commit.

## 1. Think before coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them — don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

## 2. Simplicity first

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No 'flexibility' or 'configurability' that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: 'Would a senior engineer say this is overcomplicated?' If yes, simplify.

## 3. Surgical changes

**Touch only what you must. Clean up only your own mess.**

- Don't 'improve' adjacent code, comments or formatting.
- Don't refactor what isn't broken. Match the surrounding style, even where you would
  do it differently.
- If you notice unrelated dead code, mention it — don't delete it.
- Remove the imports, variables and functions that YOUR changes made unused. Nothing
  else.

The test: every changed line traces directly to the request.

## 4. Goal-driven execution

**Define success criteria. Loop until verified.**

- 'Add validation' → 'write the failing case first, then make it pass'
- 'Fix the bug' → 'reproduce it, then make the reproduction pass'
- 'Refactor X' → 'green before and after'

For multi-step work, state the plan as steps with a check each:

```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
```

This repo has no test suite. The three checks below are the criteria — run them before
calling anything done, and say so plainly if one of them fails.

## Stack and commands

Next.js 16, App Router only · React 19 · TypeScript strict · Tailwind CSS v4
Supabase — Postgres, Auth via `@supabase/ssr`, Storage

```bash
npm run dev          # localhost:3000
npm run build        # production build
npm run lint         # eslint
npm run type-check   # tsc --noEmit
```

`AGENTS.md` applies: this Next.js version differs from your training data. Read the
relevant guide in `node_modules/next/dist/docs/` before writing anything
framework-specific. `proxy.ts` is the Next 16 name for what you know as middleware, and
the auth check in it is optimistic — every screen still guards itself, and RLS is what
actually protects the data.

## Hard rules

- Never `any`. Never `"` where `'` works.
- App Router only. Never a Pages Router pattern.
- Server components by default. `'use client'` only where the component needs it.
- `createServerClient` on the server, `createBrowserClient` in the browser — both in
  `lib/supabase/`. Only the anon key, in both. The service role key never appears.
- Every table has RLS. Every column with a fixed set of values has a CHECK. RLS decides
  WHO writes a row, never WHAT is in it: the anon key ships in the browser bundle, so
  anything the UI merely declines to offer needs a CHECK, a UNIQUE, an FK or a trigger
  behind it.
- `public.push_tokens` holds device tokens and is written only through
  `register_push_token`. Push messages show the party title and never a person's name,
  because the text lands on the lock screen and passes through Apple. The one
  exception, decided by Arthur: friends see the host's first name when a new party is created. The `.p8` key lives
  only in Supabase secrets, never in the repo, a log or the vault.
- After a schema change, regenerate `types/database.types.ts` in the same commit. All
  three clients carry `<Database>`, so a stale file breaks the typecheck instead of
  rotting quietly.
- No date of birth, no age, no gender — not as a column, not as a sign-up question. The
  16+ minimum lives in the terms of use. The Datenschutzerklärung names these as not
  collected, and `supabase/migrations/README.md` records three migrations deleted to
  stop them coming back. Reintroducing one contradicts a published legal text.
- `PARTY_VISIBLE_HOURS` in `lib/utils.ts` and `private.party_visible_until` in the
  migrations are the same 24 hours written twice. Change one, change the other —
  together they decide when a party leaves every map and list, when requests close, and
  when nobody but the host gets its address any more.
- `MAX_PARTY_DAYS` in `features/create-party/draft.ts` and the two `interval '30 days'`
  checks in `create_party` and `update_party` are the same cap written twice. Change one,
  change the other. It is a separate rule from the pair above: it decides how long a
  party may be declared to run, not when it is over.
- Colours, sizes, spacing, durations and curves come from the variables in `app/globals.css`. If no variable fits, ask before adding one.
- The look in `DESIGN.md` is locked: container width, glass tiers, header rule, motion.
  Never change a value in it and never add a new surface style or animation without
  asking Arthur.
- Icons come from `lucide-react`. Never hand-roll an `<svg>` for an icon.
  Sole exception: Apple's official logo file in `public/images/apple-logo.svg`, required on the Sign in with Apple button.
- No monetisation. Not ads, not paid tiers, not a payment provider, not an affiliate
  link. If a change would push past a free tier, say so before writing it.
- Do not suggest: Prisma, Firebase, PlanetScale, Clerk, NextAuth, React Router, Redux,
  Zustand.

## Where to look before you write

| Question | Where |
|---|---|
| Tables, columns, RPC signatures | `types/database.types.ts` |
| Why the database is built the way it is — RLS, anon, storage, the traps | `SCHEMA.md` |
| The live truth: policies, grants, triggers, constraints | the database itself, over the Supabase MCP. `SCHEMA.md` carries the queries |
| Which migrations are actually on the database | `supabase/migrations/README.md` |
| Width, glass tiers, header rule: the locked look | `DESIGN.md` |
| Environment variables and what each one is for | `.env.example` |
| Setup and deployment | `README.md` |
| Product, audience, tone, scope, roadmap, dates | the vault, below |

Read the relevant one before you write. Do not copy its contents back into this file.

## Second Brain context

Arthur keeps the product side in an Obsidian vault ('Arthur's Second Brain'), registered
for this project as an additional working directory in `.claude/settings.local.json`.
The paths below are relative to the vault root. The files are readable from here, but
nothing in the vault loads automatically — not even its own CLAUDE.md. Go and read the
file.

### Start here for any feature or UI work

Read these three, in this order, before planning anything:

1. `02 Projects/areuout/App Redesign.md` — the V2 redesign: navigation, the map behind
   every screen, list and detail containers, every screen with its texts, states and
   rules. Mockups are linked in it and live in `07 Attachments/Redesign *.png`. Where
   it contradicts an older spec, it wins.
2. `02 Projects/areuout/Feature Index.md` — every feature with its version, status and
   spec. The only place a status lives.
3. `02 Projects/areuout/Features/<Feature>.md` — one spec per feature. A shipped spec
   describes the live app; a 'Planned change' banner at its top says what the redesign
   changes and links to where.

### Product context

All under `02 Projects/areuout/`:

- `Writing Style.md` — READ BEFORE writing any text a user will see: UI strings, button
  labels, empty states, error messages, prose in the legal pages, Open Graph text. For
  the redesign, the texts in `App Redesign.md` (taken from the mockups) come first.
- `About areuout.md` — what it is and for whom.
- `Audience.md` — who areuout is for and what they actually struggle with.
- `Positioning.md` — what makes it different.
- `Branding.md` — colours, fonts, logo.
- `Scope.md` — what is permanently out, and why.
- `Constraints.md` — how it is operated and what that rules out.
- `User Flows.md` — the chains through the shipped app, screen by screen.
- `October Plan.md` — the current plan and its order: design, map, agent, native app.
- `Releases/V1.md`, `Releases/V2.md`, `Releases/V3.md` — the release pages.
- `Context.md` — index of all of the above.

Elsewhere in the vault:

- `00 Context/About Me.md` — who Arthur is and how he works.
- `05 The Plan/Plan.md` and `05 The Plan/Phase 1/Phase 1.md` — the long-term roadmap.
  This file carries no dates on purpose.
- Not for areuout: `00 Context/Writing Style.md` is Arthur's personal voice, used for
  his own posts. Never use it for text inside the app.

### Rules

The vault decides product, audience, tone, scope and dates. This file decides the stack
and the rules above. The hard rules outrank anything the vault describes as a future
feature. If the vault contradicts one of them, report it instead of resolving it quietly.

Two rules look like they collide and do not: the areuout `Writing Style.md` keeps emoji
out of prose and copy, while this app uses Apple emoji as interface flavour and lucide
for the interface itself. Prose follows the vault, interface chrome follows this file.

Reading the vault is free. Writing to it is not: ask first, exactly as for a commit here,
and follow the vault's own conventions — read its CLAUDE.md at the vault root. In short:
YAML frontmatter (`tags`, `status`, `date`), `[[Wikilinks]]` between notes, English
content, `Descriptive Name.md` file names, daily notes as `YYYY-MM-DD.md` in
`05 Daily Notes/`, and never move anything into `06 Archive/` unasked.

---

**These guidelines are working if:** fewer unnecessary changes in diffs, fewer rewrites
due to overcomplication, and clarifying questions come before implementation rather than
after mistakes.
