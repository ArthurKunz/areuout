'use client'

import { useEffect, useRef, useState, type ReactNode } from 'react'
import { CalendarX, UserPlus, X } from 'lucide-react'
import BigButton from '@/components/shared/BigButton'
import IconButton from '@/components/shared/IconButton'
import LoadError from '@/components/shared/LoadError'
import Spinner from '@/components/shared/Spinner'
import { Alert, AlertDescription } from '@/components/shared/Alert'
import { rsvpErrorText, setRsvp } from '@/features/parties/services/parties.service'
import { askForPush } from '@/features/push/push.service'
import { getDetailPolls, type DetailPoll } from '@/features/parties/services/pools.service'
import { supabase } from '@/lib/supabase/client'
import type { RsvpStatus } from '@/features/parties/types/parties.types'
import { alertError, isPartyOver } from '@/lib/utils'
import DetailCards, { type AgentInfo, type DetailPage, type PartyDetailRow } from './DetailCards'
import DetailHeader from './DetailHeader'
import GuestsPage from './GuestsPage'
import HostActions from './HostActions'
import PageHeader from './PageHeader'
import PartyMenu from './PartyMenu'
import PollPage from './PollPage'
import ProfilePage, { type ProfileUser } from './ProfilePage'
import QuestionPage from './QuestionPage'
import RequestsPage, { type JoinRequest } from './RequestsPage'
import RsvpControl from './RsvpControl'

// Who is looking. 'host' gets ⋯ and share; get_party_detail and get_party_poll_data
// already decide what each viewer may see. Everyone else gets the RSVP button once
// my_status holds an answer, and ✗ alone with the bar at the bottom until then.
export type Viewer = 'host' | 'guest' | 'stranger'

const RSVP_STATUSES: readonly string[] = ['going', 'maybe', 'not_going', 'waitlisted'] satisfies RsvpStatus[]
export const isRsvpStatus = (status: string | null): status is RsvpStatus =>
  status !== null && RSVP_STATUSES.includes(status)

// One open page and whether it is on its way out.
type PageEntry = { id: number; page: DetailPage; leaving: boolean }

type Loaded = {
  party: PartyDetailRow
  polls: DetailPoll[]
  questions: DetailPoll[]
  inviteCode: string | null
  userId: string | null
  // A join request is pending (my_status 'requested'): no answer yet, the bar waits.
  requested: boolean
  // A private party without room for the viewer: `Anfragen` is disabled.
  full: boolean
  // Host only: the open join requests for the card `Anfragen`.
  requests: JoinRequest[]
  // An agent event (Party Agent step 5): get_agent_event_details answers only for those.
  agent: AgentInfo | null
}

// The party detail container (App Redesign 3.5), built once for every place that opens
// a party: Hosting, My Parties, Explore and the invite page. It replaces the
// list inside the same container, which keeps its height; the header stays and the
// cards scroll. The caller hides the navigation while it is open.
export default function PartyDetail({
  partyId,
  viewer,
  onClose,
  onDeleted,
  onStatusChange,
  onLoaded,
  onBlocked,
  onMissing,
  invite = false,
}: {
  partyId: string
  viewer: Viewer
  // Opened from the invite link (App Redesign 4.3): the link is the invitation, so the
  // bar offers all three answers, also on a private party, instead of Teilnehmen or
  // Anfragen.
  invite?: boolean
  // ✗: the caller shows its list again.
  onClose: () => void
  // Host only: the party is gone; the caller drops it from its list and map.
  onDeleted?: () => void
  // Guest only: the answer changed (or was rolled back); the caller updates its list.
  onStatusChange?: (status: RsvpStatus) => void
  // The party as just loaded: the caller takes over its position, is_exact and my_status,
  // so an accepted request turns the blurred pin exact without reloading the page.
  onLoaded?: (party: PartyDetailRow) => void
  // Someone was blocked from a profile in here: the caller reloads its list, so nothing
  // of theirs stays on screen.
  onBlocked?: () => void
  // get_party_detail found no row: deleted, or its host blocked by the viewer, which
  // the database answers the same way (SCHEMA.md 9c). The invite page shows its dead
  // link instead; without this the detail says the party is gone.
  onMissing?: () => void
}) {
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  // The viewer's answer, shared by the RSVP buttons in the header and on the guest list.
  const [myStatus, setMyStatus] = useState<RsvpStatus | null>(null)
  const [joining, setJoining] = useState(false)
  const [requesting, setRequesting] = useState(false)
  // The answer being written from the invite bar: the spinner sits on that button.
  const [answering, setAnswering] = useState<RsvpStatus | null>(null)
  // The pages opened from the cards, newest last: back returns to the one underneath,
  // the detail itself when none is left. A page that was left stays in the list until
  // its slide out has played (step 11d), then drops on its transitionend.
  const [pages, setPages] = useState<PageEntry[]>([])
  const nextPageId = useRef(0)
  // Bumped by every vote and answer: a re-read that started before the latest one would
  // otherwise overwrite what the viewer just tapped.
  const pollVersion = useRef(0)
  // A failed load shows LoadError under the ✗ instead of closing; each retry loads again.
  const [failed, setFailed] = useState(false)
  const [attempt, setAttempt] = useState(0)
  // No row and no error: there is nothing to retry.
  const [missing, setMissing] = useState(false)

  useEffect(() => {
    let cancelled = false
    Promise.all([
      supabase.rpc('get_party_detail', { p_event_id: partyId }).maybeSingle(),
      getDetailPolls(partyId),
      // Only the host gets the invite code, and only through this function: the column
      // itself is not readable for guests (20261012173022_hide_the_invite_code_of_events.sql).
      viewer === 'host'
        ? supabase.rpc('get_party_invite_code', { p_event_id: partyId })
        : Promise.resolve({ data: null, error: null }),
      viewer === 'host'
        ? supabase.rpc('get_party_join_requests', { p_event_id: partyId })
        : Promise.resolve({ data: null, error: null }),
      supabase.auth.getSession(),
      supabase.rpc('get_agent_event_details', { p_event_id: partyId }).maybeSingle(),
    ]).then(async ([detail, polls, code, requests, session, agent]) => {
      if (cancelled) return
      const error = detail.error ?? polls.error ?? code.error ?? requests.error
      // The agent lookup answers for every party but matters only for agent events, so its
      // error never blocks a normal party; the detail then shows without the agent parts.
      if (agent.error) console.error('[areuout]', agent.error.message)
      if (error) {
        console.error('[areuout]', error.message)
        setFailed(true)
        return
      }
      if (!detail.data) {
        if (onMissing) onMissing()
        else setMissing(true)
        return
      }
      const party = detail.data
      const userId = session.data.session?.user.id ?? null
      // Only someone who could still ask needs to know whether the party is full; the
      // database's own rule, asked for the viewer's own id (it answers no other). On the
      // invite page that is anyone without an answer, a pending request included.
      let full = false
      const couldAsk = invite ? !isRsvpStatus(party.my_status) : !party.is_public && party.my_status === null
      if (viewer !== 'host' && couldAsk && party.max_guests !== null && userId) {
        const room = await supabase.rpc('party_has_room', { p_event_id: partyId, p_user_id: userId })
        if (cancelled) return
        full = room.data === false
      }
      setMyStatus(isRsvpStatus(party.my_status) ? party.my_status : null)
      setLoaded({
        party,
        polls: polls.data?.polls ?? [],
        questions: polls.data?.questions ?? [],
        inviteCode: code.data ?? null,
        userId,
        requested: party.my_status === 'requested',
        full,
        requests: requests.data ?? [],
        agent: agent.data
          ? {
              sourceUrl: agent.data.source_url,
              organizerName: agent.data.organizer_name,
              goingCount: agent.data.going_count,
              cancelled: agent.data.cancelled_at !== null,
            }
          : null,
      })
      onLoaded?.(party)
    })
    return () => {
      cancelled = true
    }
    // onClose, onLoaded and onMissing change identity on every render of the caller; the load
    // depends on the party and the viewer only.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [partyId, viewer, attempt])

  if (!loaded) {
    return (
      <DetailSkeleton
        onClose={onClose}
        error={
          failed ? (
            <LoadError
              text='Die Party konnte nicht geladen werden.'
              onRetry={() => {
                setFailed(false)
                setAttempt((n) => n + 1)
              }}
            />
          ) : missing ? (
            <Alert tone='notice'>
              <CalendarX />
              <AlertDescription>Diese Party gibt es nicht mehr.</AlertDescription>
            </Alert>
          ) : undefined
        }
      />
    )
  }

  const { party, polls, questions, inviteCode, userId, requested, full, requests, agent } = loaded
  // Without a missing part, like ProfilePage: the areuout system account has no last name
  // and showed as `areuout null`.
  const hostName = [party.host_firstname, party.host_lastname].filter(Boolean).join(' ')
  const host: ProfileUser = {
    id: party.host_id,
    firstname: party.host_firstname,
    lastname: party.host_lastname,
    avatarUrl: party.host_avatar_url,
    avatarColor: party.host_avatar_color,
  }
  // The count was read with the viewer's answer at load time; their own taps since then
  // move it, so `Teilnehmen` shows at once without reading it again.
  const agentInfo = agent && {
    ...agent,
    goingCount: agent.goingCount - Number(party.my_status === 'going') + Number(myStatus === 'going'),
  }

  // The host votes and answers in their own party (Polls.md, Question.md); everyone
  // else needs an answer to the party first.
  const canAnswer = viewer === 'host' || myStatus !== null

  const changeStatus = (status: RsvpStatus) => {
    setMyStatus(status)
    onStatusChange?.(status)
  }

  // The vote or answer shows at once; PollOptions and AnswerRow put the old poll back
  // here if their write fails.
  const changePoll = (next: DetailPoll) => {
    pollVersion.current += 1
    const swap = (list: DetailPoll[]) => list.map((poll) => (poll.pool_id === next.pool_id ? next : poll))
    setLoaded((current) => current && { ...current, polls: swap(current.polls), questions: swap(current.questions) })
  }

  // After a write: everyone's votes and answers again, with the names and pictures the
  // optimistic entry could not know. A failed re-read leaves what is shown.
  const reloadPolls = async () => {
    const version = pollVersion.current
    const { data } = await getDetailPolls(party.id)
    if (!data || version !== pollVersion.current) return
    setLoaded((current) => current && { ...current, polls: data.polls, questions: data.questions })
  }

  const over = isPartyOver(party.event_date, party.ends_at)

  // With the last request answered the page `Anfragen` has nothing left to show: it
  // leaves the way back would, and the detail underneath has lost its card too.
  const gone = (entry: PageEntry) => entry.leaving || (requests.length === 0 && entry.page.kind === 'requests')
  const stack = pages.filter((entry) => !gone(entry))
  const top = stack.at(-1)
  const open = (next: DetailPage) => {
    const id = nextPageId.current++
    setPages((current) => [...current, { id, page: next, leaving: false }])
  }
  const back = () => {
    if (top) setPages((current) => current.map((entry) => (entry.id === top.id ? { ...entry, leaving: true } : entry)))
  }
  const openProfile = (user: ProfileUser) => open({ kind: 'profile', user })

  // After block_user (SCHEMA.md 9c). Blocking the host makes the whole party disappear
  // for the viewer, so the detail closes. Anyone else: every open page slides back and
  // the detail loads again, now without their row, votes and answers.
  const blocked = (blockedId: string) => {
    if (blockedId === party.host_id) {
      onClose()
    } else {
      setPages((current) => current.map((entry) => ({ ...entry, leaving: true })))
      setAttempt((n) => n + 1)
    }
    onBlocked?.()
  }

  // A request answered on the page `Anfragen` leaves the list the card counts too. From
  // the current list, not this render's: two answers may be on their way at once.
  const answered = (requestUserId: string) =>
    setLoaded((current) => current && { ...current, requests: current.requests.filter((item) => item.user_id !== requestUserId) })

  // A cancelled agent event takes no answer any more (rsvp_is_open, Party Agent section 8
  // "Cancellation"): no RSVP button and no bar.
  const cancelled = agent?.cancelled ?? false

  // From the data, not the caller: whoever has an answer gets the RSVP button, so a
  // stranger who just tapped Teilnehmen turns into a guest in place.
  const rsvp = viewer !== 'host' && myStatus && !cancelled && (
    <RsvpControl partyId={party.id} initialStatus={myStatus} over={over} onStatusChange={changeStatus} />
  )

  // `Teilnehmen` on a public party: one tap is `zugesagt`, through the same upsert as the
  // RSVP button. A full party refuses it in the database (`Diese Party ist voll.`).
  const join = async () => {
    if (joining) return
    setJoining(true)
    const { error } = await setRsvp(party.id, userId ?? '', 'going')
    setJoining(false)
    if (error) {
      alertError(rsvpErrorText(error), error.message)
      return
    }
    changeStatus('going')
    askForPush()
  }

  // `Anfragen` on a private party (Join Request): request_to_join, then the bar waits.
  // Every refusal comes back as a German sentence from the database.
  const request = async () => {
    if (requesting) return
    setRequesting(true)
    const { error } = await supabase.rpc('request_to_join', { p_event_id: party.id })
    setRequesting(false)
    if (error) {
      alertError('Deine Anfrage konnte nicht gesendet werden.', error.message)
      return
    }
    setLoaded({ ...loaded, requested: true })
    askForPush()
  }

  // The invite bar's three answers, through the same upsert as the RSVP button. The first
  // answer makes the viewer a member, so the polls and questions of a private party,
  // empty until now, are read again.
  const answer = async (status: RsvpStatus) => {
    if (answering) return
    setAnswering(status)
    const { error } = await setRsvp(party.id, userId ?? '', status)
    setAnswering(null)
    if (error) {
      alertError(rsvpErrorText(error), error.message)
      return
    }
    changeStatus(status)
    void reloadPolls()
    // Not after a no: asking for notifications right then reads oddly.
    if (status !== 'not_going') askForPush()
  }

  // The round ✗ and ? either side of the invite bar: as tall as the green button.
  const round = 'flex h-[50px] w-[50px] shrink-0 items-center justify-center rounded-full text-main-white glass-control transition-[opacity,scale] duration-(--duration-press) ease-ios enabled:active:scale-95 disabled:opacity-40'

  // The bar at the bottom (App Redesign 3.5), only for someone without an answer while
  // the party is not over.
  const bar =
    viewer === 'host' || myStatus || over || cancelled ? null : invite ? (
      <div className='flex w-full items-center gap-2'>
        <button type='button' onClick={() => answer('not_going')} disabled={answering !== null} aria-label='Absagen' className={`${round} bg-red`}>
          {answering === 'not_going' ? <Spinner /> : <X size={30} strokeWidth={2.5} />}
        </button>
        {/* A full party keeps no seat to take, but maybe and no stay open. */}
        <div className='flex min-w-0 flex-1 [&>button]:max-w-none'>
          <BigButton variant='green' onClick={() => answer('going')} disabled={answering !== null || full}>
            {answering === 'going' ? <Spinner /> : full ? 'Diese Party ist voll' : 'Teilnehmen'}
          </BigButton>
        </div>
        <button type='button' onClick={() => answer('maybe')} disabled={answering !== null} aria-label='Vielleicht' className={`${round} bg-yellow`}>
          {answering === 'maybe' ? <Spinner /> : <span className='text-[30px] font-bold leading-none'>?</span>}
        </button>
      </div>
    ) : party.is_public ? (
      <BigButton variant='green' onClick={join} disabled={joining}>
        Teilnehmen
      </BigButton>
    ) : requested ? (
      <BigButton variant='green' disabled>
        Warten auf Bestätigung
      </BigButton>
    ) : full ? (
      <BigButton variant='green' disabled>
        Diese Party ist voll
      </BigButton>
    ) : (
      <BigButton variant='green' onClick={request} disabled={requesting}>
        <span className='flex items-center gap-2'>
          <UserPlus size={20} />
          Anfragen
        </span>
      </BigButton>
    )

  const renderPage = (page: DetailPage) => {
    const poll = page.kind === 'poll' ? polls.find((item) => item.pool_id === page.id) : undefined
    const question = page.kind === 'question' ? questions.find((item) => item.pool_id === page.id) : undefined
    return (
      <PageHeader
        title={
          // The profile has no title, only the back button (mockup User Profile 01).
          page.kind === 'guests'
            ? 'Teilnehmer'
            : page.kind === 'requests'
              ? 'Anfragen'
              : page.kind === 'poll'
                ? 'Umfrage'
                : page.kind === 'question'
                  ? 'Frage'
                  : ''
        }
        actions={page.kind === 'guests' ? rsvp : undefined}
        onBack={back}
      >
        {page.kind === 'guests' && (
          <GuestsPage
            partyId={party.id}
            maxGuests={party.max_guests}
            userId={userId}
            myStatus={myStatus}
            canRemove={viewer === 'host'}
            onProfile={openProfile}
          />
        )}
        {page.kind === 'requests' && (
          <RequestsPage partyId={party.id} requests={requests} onAnswered={answered} onProfile={openProfile} />
        )}
        {poll && <PollPage poll={poll} userId={userId} onProfile={openProfile} />}
        {question && (
          <QuestionPage partyId={party.id} question={question} host={host} userId={userId} onProfile={openProfile} />
        )}
        {page.kind === 'profile' && <ProfilePage user={page.user} onBlocked={blocked} />}
      </PageHeader>
    )
  }

  // The detail and every open page are layers of one stack (step 11d): the top one
  // shows, the ones underneath wait a quarter to the left, faded out and inert, and keep
  // their scroll and search for the way back. The detail itself stays in the flow and
  // gives the container its height; the pages lie on top of it.
  return (
    <div className='relative flex min-h-0 flex-1 flex-col'>
      <div data-state={top ? 'under' : 'top'} inert={Boolean(top)} className='page-layer flex min-h-0 flex-1 flex-col'>
        <DetailHeader
          title={party.title}
          hostName={hostName}
          isPublic={party.is_public}
          onClose={onClose}
          // An agent event names no host to open: areuout only lists it (Party Agent
          // section 8 "Display"), and the system account has no profile worth showing.
          onHost={agent || party.host_id === userId ? undefined : () => openProfile(host)}
          byline={
            // The organiser has its own card since step 8b, so the header names only
            // who listed the event.
            agent && <span className='text-text-3 text-text'>gelistet von areuout</span>
          }
          actions={
            viewer === 'host' && inviteCode ? (
              <HostActions
                partyId={party.id}
                hostId={party.host_id}
                title={party.title}
                inviteCode={inviteCode}
                onInviteCode={(code) => setLoaded({ ...loaded, inviteCode: code })}
                onDeleted={() => onDeleted?.()}
              />
            ) : userId && party.host_id !== userId ? (
              // ⋯ to report the party, left of the RSVP button (step 13b).
              <>
                <PartyMenu partyId={party.id} hostId={party.host_id} agent={agent !== null} />
                {rsvp}
              </>
            ) : (
              rsvp || undefined
            )
          }
        >
          {cancelled && (
            <div className='pb-2.5'>
              <Alert tone='notice'>
                <CalendarX />
                <AlertDescription>Abgesagt</AlertDescription>
              </Alert>
            </div>
          )}
          {invite && over && (
            <div className='pb-2.5'>
              <Alert tone='notice'>
                <CalendarX />
                <AlertDescription>Diese Party ist vorbei.</AlertDescription>
              </Alert>
            </div>
          )}
          {/* Fades in where the skeleton's tiles were. The header was already there, and
              nothing in the cards is glass, which a fade would leave flat (Collapse.tsx). */}
          <div className='animate-fade-in-up'>
            <DetailCards
              // Someone's home address: the invite page stops showing it to guests once the
              // party is over, as the old invite page did.
              party={invite && over && viewer !== 'host' ? { ...party, location: '' } : party}
              polls={polls}
              questions={questions}
              userId={userId}
              canAnswer={canAnswer}
              requestCount={viewer === 'host' ? requests.length : 0}
              agent={agentInfo}
              onPollChange={changePoll}
              onPollSaved={reloadPolls}
              onOpen={open}
            />
          </div>
        </DetailHeader>
        {bar && <div className='flex shrink-0 justify-center px-5 pt-3 pb-5'>{bar}</div>}
      </div>
      {pages.map((entry) => {
        const state = gone(entry) ? 'leaving' : entry.id === top?.id ? 'top' : 'under'
        return (
          <div
            key={entry.id}
            data-pushed
            data-state={state}
            inert={state !== 'top'}
            // Only the layer's own slide counts, not a button transition bubbling up.
            onTransitionEnd={(event) => {
              if (event.target === event.currentTarget && gone(entry)) {
                setPages((current) => current.filter((item) => item.id !== entry.id))
              }
            }}
            className='page-layer absolute inset-0 flex min-h-0 flex-col'
          >
            {renderPage(entry.page)}
          </div>
        )
      })}
    </div>
  )
}

// The detail while it loads: header and the first cards as placeholders. Also shown by
// the invite page while it resolves the code, before it knows which party to load.
// With an error, the error takes the place of the placeholders and the ✗ stays.
export function DetailSkeleton({ onClose, error }: { onClose: () => void; error?: ReactNode }) {
  return (
    <div className='flex min-h-0 flex-1 flex-col'>
      <div className='flex shrink-0 items-start justify-between gap-3 px-5'>
        {error ? (
          <div />
        ) : (
          <div className='flex flex-col gap-2 pt-1'>
            <div className='h-6 w-40 rounded-full skeleton' />
            <div className='h-3.5 w-24 rounded-full skeleton' />
          </div>
        )}
        <IconButton icon={X} label='Schließen' onClick={onClose} />
      </div>
      {error ? (
        <div className='px-5 pt-4'>{error}</div>
      ) : (
        <div className='grid grid-cols-2 gap-2.5 px-5 pt-4'>
          <div className='h-28 rounded-[25px] skeleton' />
          <div className='h-28 rounded-[25px] skeleton' />
          <div className='col-span-2 h-28 rounded-[25px] skeleton' />
        </div>
      )}
    </div>
  )
}
