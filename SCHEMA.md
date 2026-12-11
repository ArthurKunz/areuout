# SCHEMA.md

What this database does that you cannot read off `types/database.types.ts`.

The columns, types and RPC signatures live in that generated file, and the live
policies, grants and constraints live in the database itself — ask it, don't trust a
document. So nothing of that kind is repeated here. Every line below had to pass one
test:

> Would this still be missing after querying the database?

What is left is the reasoning: why it is built this way, and the traps that cost a bug
each. Section 8 has the queries to check the rest.

Verified against the live database on 2026-09-01; section 8 added and verified 2026-10-02.

## 1. How security works here, in four sentences

RLS is on for every table in `public`, and every policy is written for the
`authenticated` role. A signed-in person reaches their own rows and the rows of parties
they belong to — nothing else. Everything an anonymous visitor sees comes from
`SECURITY DEFINER` functions, never from a table. Host and guest are not stored
anywhere: host is `events.host_id`, guest is a row in `rsvps`, and both are derived on
every screen, because the same person hosts one party and attends another in the same
session.

## 2. The anon trap

**`anon` holds SELECT, INSERT, UPDATE and DELETE on six of the nine tables** — all
but `join_requests` (section 9b), `blocks` and `reports` (section 9c). That is the Supabase default and it has never been
revoked.

What stops it is that **no policy for the `anon` role exists**. RLS denies whatever no
policy allows, so anon gets zero rows and zero writes. The protection is an absence, not
a wall.

Which means: a single policy written `TO public` — or with the role left off, which is
the same thing — opens that table to the whole internet immediately, because the GRANT
is already in place. There is no second line of defence behind it.

**Rule: every policy names its role explicitly, and that role is `authenticated`.** If
you ever want an exception, that is a security decision, not an implementation detail.

**`events` is the exception for SELECT (step 12).** Neither `anon` nor `authenticated`
holds SELECT on the table. `authenticated` holds it per column, on every column except
`location`, `lat` and `lng`, so a host or guest reading the table directly cannot get
past the rules in section 8. Address and exact point come only from the functions.
**A new column on `events` is unreadable until it gets its own `GRANT SELECT (...)`.**
Migration `20261009173733_hide_the_address_columns_of_events.sql`.
`invite_code` leaves that grant too (`20261012173022_hide_the_invite_code_of_events.sql`):
column rights are per role, not per row, so the grant gave every guest the code. The host
reads it through `get_party_invite_code` (`20261012171505_add_get_party_invite_code.sql`),
which answers only for the caller's own party.

## 3. What RLS cannot do

**It cannot serialise.** A policy is an expression Postgres evaluates. It takes no lock
and knows nothing about the other transaction doing the same thing right now, so two
guests can both pass a capacity check and both take the last seat. Anything that has to
hold across concurrent writers — a capacity, a quota, an 'only one of these may exist' —
needs a BEFORE trigger that locks first. `rsvps_enforce_capacity` is the worked example:
it takes a `pg_advisory_xact_lock` on the event id before counting. `party_has_room` in
the INSERT policy counts along, but it does not replace the trigger.

**It checks `INSERT ... RETURNING` against the SELECT policy.** `.insert(...).select(...)`
in the client becomes exactly that, and Postgres checks the returned row against the
SELECT policy while the row is still invisible to any function that looks it up again.
So a SELECT policy has to be satisfiable from the row's own columns.

**And it never decides what is in a row, only who writes it.** The anon key ships in the
browser bundle, so anything the interface merely declines to offer needs a CHECK, a
UNIQUE, an FK or a trigger behind it. The UI is not a constraint.

Example: the interface only ever stores a preset or an upload as a party's cover, but
`events.background_url` took any URL until `events_background_url_check`
(`20261012171512_check_the_background_url_of_events.sql`). A foreign URL there is a
tracking pixel for everyone who sees the party. The CHECK pins this project's ref on
purpose; a generic `*.supabase.co` would let another Supabase project through.
`profiles.avatar_url` still has the generic pattern (follow-up, Google avatars to check).

## 4. The three RPCs anon can reach

This is the complete public attack surface:

- `get_party_by_invite_code`
- `get_event_host_by_invite_code`
- `get_rsvp_counts_by_status_by_invite_code`

Every other function is `authenticated` and up. Two things are worth knowing about the
first one, because both are load-bearing:

It carries the brake. Thirty failed lookups per IP per calendar minute, counted in
`private.invite_lookup_misses`, then it raises `PT429`. The IP comes from
`cf-connecting-ip` with `x-forwarded-for` as the fallback. That table has RLS switched
off and is still unreachable, because neither `anon` nor `authenticated` holds USAGE on
the `private` schema — the schema is the boundary, not the policy.

And it hands out no address. Until step 12 it returned `location` to anyone holding the
code, logged out included; since `20261009180100_stop_handing_out_the_address_with_the_invite_code.sql`
the column is gone from its result. A signed-in guest gets the address from
`get_party_detail` once this function has recorded the invite open (section 8). It is
granted to `anon` and `authenticated`, no longer to PUBLIC.

## 5. Storage: public means public

Both buckets, `avatars` and `event-backgrounds`, are `public = true`. **Every file in
them is fetchable by URL with no login at all.**

The SELECT policies on `storage.objects` govern *listing* through the API, not fetching.
They stop a signed-in account from enumerating other people's files; they do not stop
anyone who has the URL. If something ever needs to be genuinely private, it needs a
private bucket and signed URLs — a policy will not get you there.

All eight storage policies hang on one convention: the first path segment is the
uploader's `auth.uid()`, so a file lives at `{uid}/...`. Uploads carry a timestamp in
the name (`{host}/{party}/background-{ms}.jpg`) because a fixed name is the same URL, and
the cache would serve the old image for hours after a change.

## 6. PostgREST traps

**Embeds resolve by the real table name, not by the app's wording.** The table is
`events` and the app calls it a party everywhere, so an embed is written
`parties:events(...)`, never `parties(...)`.

**Never read a list one request per row.** Every screen showing many parties goes
through the `_for_events(uuid[])` RPCs — an array of ids in, one round trip back. A
per-party loop turns ten parties into twenty network hops, and on a phone that is the
whole loading experience.

**A SQLSTATE of the form `PTxxx` becomes HTTP status `xxx`.** That is how the invite
brake returns a 429 instead of a 500.

## 7. Deletion: the cascade from auth.users

`delete_self()` deletes exactly one row — from `auth.users`. Everything else follows,
because every foreign key in `public` is ON DELETE CASCADE, with one exception:
`pool_responses.option_id` is SET NULL. `profiles.id` is `auth.users.id` and cascades
from it, and every other table cascades from `profiles` or `events`.

That chain is the whole reason account deletion is complete. A new table holding
anything personal has to join it — an FK without CASCADE makes the erasure silently
partial, and nothing will fail to tell you.

**Pictures do not follow the cascade, so a trigger holds the account back.** Storage
files are not rows of `public`: nothing points at them with a foreign key, and an SQL
delete on `storage.objects` would not remove them either. `storage.protect_delete()`
refuses it, and the docs say why: "Deleting objects via a SQL query will not remove the
object from the bucket and will result in the object being orphaned"
(https://supabase.com/docs/guides/storage/management/delete-objects, and
https://supabase.com/docs/guides/storage/schema/design). Files only go through the
Storage API. So the app removes `avatars/{uid}/` and `event-backgrounds/{uid}/` itself,
under the user's own RLS (`removeStorageFolder` in `lib/storage.ts`, which recurses into
the party folders), before it calls `delete_self`. The BEFORE DELETE trigger
`users_keep_while_files_remain` on `auth.users`
(`private.refuse_user_delete_while_files_remain`, migration `20261101230652`) refuses
any deletion while either folder still holds an object, with SQLSTATE `PT409` and a
message the alert shows. That makes the cleanup impossible to skip. A client that leaves
files behind keeps its account, and tapping again finishes the job. The worst case is
"pictures gone, account still there", never the reverse.

The trigger covers every path that ends in `auth.users`: `delete_self`, the Dashboard,
the Admin API. **To delete a user in the Dashboard, first empty `avatars/{id}/` and
`event-backgrounds/{id}/` in Storage.** Otherwise Auth answers "Database error deleting
user". That is the guard working: the orphans from 27.08.2026 and October 2026 came from
deletions that never touched storage.

Tested end to end on 01.11.2026 for email sign-up on the web: one account with 1 avatar
and 2 parties, each with an uploaded background (3 files in 2 party folders), deleted in
the app. Afterwards, no user, profile, party or object was left. Google and Apple end to
end are not tested yet and go to the device pass.

**Apple users (iOS app) revoke first.** App Store guideline 5.1.1(v) wants the Sign in with
Apple authorization revoked on deletion. No Apple token is stored anywhere: before
`delete_self`, the app asks the user to confirm with Apple once more and sends the fresh
authorization code to the Edge Function `revoke-apple` (`verify_jwt = true`). The function
exchanges the code at Apple, checks that the `sub` in Apple's `id_token` equals the
caller's `identity_data.sub` (the same value as `auth.identities.provider_id`), and revokes
the refresh token. Secrets: `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` (the `.p8`),
`APPLE_CLIENT_ID`. If the revoke fails, the app offers to delete anyway: deletion never
depends on Apple being up. Email and Google users skip all of this.

## 8. The map (Step 2 of the redesign)

Every upcoming party, public and private, sits on one map. A visitor without access to
a private party sees everything about it except its address and exact position — a
stored, blurred point (200 m) instead. "Access" means host, any RSVP (including
declined), or having opened the invite link.

**`events.lat`/`lng`** hold the exact position, set when the address is geocoded (not
yet wired into any screen — `main` never writes them, so its parties stay invisible to
every function in this section until a later step teaches Create/Edit Party to geocode).
**`fuzzy_lat`/`fuzzy_lng`** hold a point drawn once, uniformly within 200 m, by the
`BEFORE INSERT OR UPDATE` trigger `private.set_fuzzy_position()`. It re-rolls only when
`lat`/`lng` actually change; on any other update it copies the stored point back, so a
client write to the fuzzy columns directly is silently overwritten, never a client-
chosen value. When a write leaves `lat` NULL (the old edit screen's path: the address
changes without new coordinates), the trigger sets `fuzzy_lat`/`fuzzy_lng` to NULL
rather than leaving a stale point. It does not touch `lat`/`lng` themselves — the writer
nulls those, and `events_lat_lng_pair_check` keeps the two NULL together.

**`events.is_public`** (default `false`) does not change who can read a row —
`events_select_member` is untouched, still host-or-member-only, on purpose. Every
stranger-facing read goes through a new `SECURITY DEFINER` function instead, each
choosing its own columns:

- `get_explore_parties()`, `get_my_parties()`, `get_hosting_parties()` — one per map
  tab. Return id, title, picture, host (full name for every caller since step 5 —
  App Redesign 3.6; only the older `get_party_guests` still shortens last names through
  `private.visible_lastname`), the position the caller may see, a flag `is_exact`, and the
  caller's own RSVP status. Filtered to parties with coordinates and still inside
  `private.party_visible_until(...)`. Never take a position or distance parameter, sort
  by date only, never added to `supabase_realtime`.
- `get_party_detail(event_id)` — the full party row minus the address: `location` is
  only included with access, and for everyone but the host only until
  `private.party_visible_until` (after that: NULL, the blurred point, `is_exact`
  false), and `invite_code` is **never** in the result at all, not
  even blanked. Answers "exists, no access" with the same shape it would for a party
  that truly doesn't exist, except the non-address fields are visible to any logged-in
  caller regardless of access. `price` (step 11c) is such a non-address field, so it
  needed no branch of its own: a stranger on a private party sees the price exactly as
  they already see the title and the motto, and still no address, no exact point and no
  row through `events_select_member`.
- `get_party_guests(event_id)`, `get_party_polls(event_id)` — guest names and poll
  answers follow the same access rule as the address: truncated or hidden without it,
  full with it. Unlike the older `get_event_attendees`/`get_pool_responses_by_event`,
  these two are NOT member-gated — a stranger can call them, just with less in the
  result — because the redesign puts every private party's guest list and polls on
  Explore too, not only in front of people who already have access.
  Step 7 narrowed the polls side: the screens read `get_party_poll_data` instead, and
  `get_party_polls` is no longer callable (section 9a).

All six are reachable only by `authenticated` (`REVOKE ... FROM PUBLIC, anon` on each).
The exact-vs-blurred decision itself lives once, in `private.has_party_access(event_id)`
and `private.has_exact_access(event_id, is_public)` — every function above calls these
rather than repeating the host-or-rsvp-or-invite_opens check, so the privacy rule can't
drift out of sync between them. Being public grants exact access to everyone; being
private does not grant it even to a public party's host-adjacent reasoning — access
still requires host, RSVP, or `invite_opens`.

**`private.invite_opens(event_id, user_id, opened_at)`**, `PRIMARY KEY (event_id,
user_id)`, records who has opened a party's invite link — the thing "access" needed but
that was previously stored nowhere. `get_party_by_invite_code` writes to it (one extra
`INSERT ... ON CONFLICT DO NOTHING`, only when a code matched and the caller is signed
in) without changing its `RETURNS TABLE` shape or its two call sites' behaviour at all.
Like `invite_lookup_misses`, this table has RLS switched off and is still unreachable by
`anon` or `authenticated`, because neither holds `USAGE` on the `private` schema — the
schema is the boundary, the same trap as section 2, worked correctly this time.

A row is not forever. Two triggers delete it
(`20261012140000_drop_invite_opens_on_link_reset_and_removal.sql`):
`events_drop_invite_opens` drops every row of a party when its `invite_code` changes
(Link-reset), and `rsvps_drop_invite_open` drops a person's row when their RSVP is
deleted (the host removes them, or the cascade). Guests with an RSVP keep access through
`rsvps`; anyone else has to open the current link again.

**The RSVP insert policy now checks access, not just capacity.**
`rsvps_insert_authenticated`'s `WITH CHECK` used to accept any authenticated non-host
for any event id, gated only by `party_has_room`. It now additionally requires
`public.can_rsvp_to_event(event_id)` — public, OR already has a row in `rsvps`, OR has a
row in `invite_opens`. This function exists because the policy expression runs with the
**caller's** privileges: a direct `EXISTS (... FROM events WHERE is_public)` inside the
policy would itself be filtered by `events_select_member` (no `is_public` branch), so a
stranger could never satisfy it even on a public party; and a direct read of
`private.invite_opens` from inside the policy would error on every single RSVP insert,
because `authenticated` has no `USAGE` on `private`. The function is `SECURITY DEFINER`,
bypassing both problems, same pattern as the pre-existing `party_has_room`.

**An RSVP stays on its party.** The insert policy above was only half the gate:
`rsvps_update_own` checks that the row is yours, and `authenticated` holds UPDATE on
every column, `event_id` included. So an RSVP on any reachable party could be moved
onto a private one — and a row in `rsvps` is membership, which `events_select_member`
answers with the full row, address and exact position. The `BEFORE UPDATE` trigger
`rsvps_keep_party_and_owner` (`private.keep_rsvp_party_and_owner()`) refuses any change
of `event_id` or `user_id` with 42501. It is a trigger and not a column REVOKE because
the client's upsert on `(event_id, user_id)` writes both columns back with the same
values, which the trigger lets through and a REVOKE would not. Checked 2026-10-05 for
every other table: no other UPDATE path can move a row into a party the writer is not
already a member or host of.

**The 30-day cap on an end** (step 11c) lives in `create_party` and `update_party`, not
in a CHECK on `events`. Until then `ends_at` was a clock time the client turned into a
day, so an end was always within a day of the start and an absurd one was not enterable;
once the host picks the end's date, it is. The cap matters because
`private.party_visible_until` counts its 24 hours from the **end**: without it a party
could sit on the map for months. It is not a table constraint because a CHECK across two
columns would also bind the old app, which still writes `events` directly and builds
`ends_at` the old way — a save there could fail on a party that was legal when it was
created. Existing rows are untouched either way. Mirrored by `MAX_PARTY_DAYS` in
`features/create-party/draft.ts`.

**One "how long" rule.** `PARTY_VISIBLE_HOURS`/`private.party_visible_until` (24 hours
after the end, or after the start without an end) decide when a party leaves the map and
every list, when requests close, and when `get_party_detail` stops handing the address
and exact point to anyone but the host. The six-hour pair that used to decide the
address on the invite page is gone since step 12 — see the hard rule in `CLAUDE.md`.

## 9. Creating a party (Step 3 of the redesign)

**`create_party(...)`** saves a party, its polls with their options and its questions in
one call, so the save is atomic: if anything fails, nothing is written, and there is
never a party without the polls its host just entered. It is `SECURITY INVOKER` — every
insert still passes the caller's own RLS (`events` only with `host_id = auth.uid()`,
`pools`/`pool_options` only for the host of the parent event) — and `host_id` is always
`auth.uid()`, never a parameter. The client generates the party's `id` and `invite_code`.
`fuzzy_lat`/`fuzzy_lng` are left to the trigger in section 8.

It validates before the first insert and raises `check_violation` (23514) with a
readable message. The limits mirror the create flow's `LIMITS`: title, motto and
dresscode 1–20 characters after trimming, description up to 500, `max_guests` 1–500,
location and coordinates and background picture required, `ends_at` after `event_date`
and at most 30 days later, `price` above 0 and at most 9999.99,
up to 5 polls (question 1–60, 2–10 options of 1–30 each) and up to 5 questions (1–60).
`p_polls` is a JSON array of `{question, options, allow_multiple}`, `p_questions` a
JSON array of strings. A poll becomes a `pools` row with `type = 'options'` and its
options get `position` 0..n in array order; a question becomes `type = 'text_only'`,
`allow_text_response = true`. Each `pools` row gets `created_at = clock_timestamp()`,
because `get_party_polls` sorts by `created_at` and `now()` would tie every row of the
transaction. `authenticated` only (`REVOKE ... FROM PUBLIC, anon`).

**Two caps hold for every insert path**, since a direct insert into `pools` or
`pool_options` skips the function: `private.cap_pools_per_event()` (trigger
`pools_cap_per_event`) allows at most 5 pools per party **per type** — 5 polls and 5
questions side by side — and `private.cap_options_per_pool()` (trigger
`pool_options_cap_per_pool`) at most 10 options per poll. Both are `BEFORE INSERT`, lock
the parent row `FOR UPDATE` before counting (section 3), and are `SECURITY DEFINER` so
the count is not filtered by RLS. The old app's edit path deletes before it inserts, so
it never hits them. The 2-option minimum lives only in `create_party`: a row trigger
sees one option at a time and cannot know whether a second follows.

**`update_party(...)`** (Step 4) is the edit counterpart, for the redesigned Edit Party
form: the same parameters minus `p_invite_code`, the same validation and messages, and
`SECURITY INVOKER` for the same reason. It updates only a row with `host_id = auth.uid()`
and raises 42501 otherwise. `invite_code` is left alone (Link-reset writes it directly),
`is_public` is a plain column — `rsvps` and `invite_opens` stay, so switching to private
removes no guest — and the blurred point is the trigger's business as on create: same
`lat`/`lng` keeps it, moved coordinates roll a new one.

Polls and questions are **matched by text**: an incoming poll keeps the first not yet
kept existing poll with the same question, and inside it an option keeps the row with
the same label, so their votes and answers stay; changed text counts as new. Unmatched
rows are deleted **before** anything is inserted, because both caps above are
`BEFORE INSERT`. Kept rows get a fresh `created_at` (and options their new `position`),
so the order follows the host's list. A deleted option's votes keep their
`pool_responses` row with `option_id` null (`ON DELETE SET NULL`), as on the old edit
path — under RLS the host cannot delete other users' responses. The old
`EditPartyScreen` still saves in separate requests and does not use this function.

## 9a. Votes, answers and the guest list (Step 7 of the redesign)

**Who reads what.** A stranger is anyone without an RSVP row who is not the host — a
user who only opened the invite link counts as one here, and so will a pending join
request. Members (host, any RSVP) read everything.

- **Guest list**: `get_party_guest_list(event_id)`: full names, pictures and answers,
  nothing else. **Private party:** for every viewer, a stranger included (App Redesign
  3.6; the native app offers strangers no link). **Public party:** the host only,
  everyone else gets no rows (Arthur, 2026-11-28; `private.may_see_guest_list`, also in
  `get_party_guests` and the three `get_event_attendees*` functions). The native app shows
  the whole `Teilnehmer` card of a public party to the host only; the count functions are
  unchanged. Not covered: poll voters below. Same rows as `get_party_guests` (section 8), which stays unchanged and
  still shortens last names without access; the host name in `get_party_detail` and the
  map functions is still shortened that way too, until the Explore step decides it.
  `SECURITY DEFINER`, `authenticated` only.
- **Polls and questions**: `get_party_poll_data(event_id)` returns every poll and
  question with its options and all responses (option, user, name, picture, answer
  text) — full data on a public party for every signed-in user, and on a private party
  for members only. **Anyone else on a private party gets no rows at all.** The
  visibility is decided inside the function, from `events.is_public` and
  `is_party_member`; it reads nothing else from `events`, so no address, coordinates,
  invite code or email can appear. `SECURITY DEFINER`, `authenticated` only.
  Why not `get_party_polls`: it hands a stranger the questions, options and vote counts
  of a private party. The redesign no longer calls it (Edit Party switched too), so
  `20261005161226_revoke_get_party_polls.sql` took its `EXECUTE` from `authenticated`
  right after step 7 was merged; the function itself stays. The production app on
  `main` never called it.

**Writes** are unchanged and ride on RLS: `pool_responses_insert_member` (host or RSVP)
for votes and answers, `set_single_pool_response` for a single vote or an answer,
`pool_responses_delete_own` for taking a vote back. The host may vote and answer in
their own party. Answers are capped at 25 characters by `pool_responses_text_max_25`
(the older 5000 CHECK stays).

**Removing a guest** is `rsvps_delete_host`: the party's host may delete any RSVP row of
that party. The host never has a row of their own (`rsvps_insert_authenticated` and
`rsvps_update_own` refuse one), so there is nothing of theirs to delete.
`rsvps_delete_own` lets a guest delete their own row; the old app uses it. Removing is
not a ban: the invite link keeps working. Since step 12 a removed guest also loses their
votes and answers on that party: the AFTER DELETE trigger `rsvps_drop_pool_responses`
(`private.drop_pool_responses_on_rsvp_delete()`, SECURITY DEFINER) deletes them, because
the host cannot delete other people's `pool_responses` under RLS.

**Step 8 kept the gate.** A join request lives in its own table (section 9b), never in
`rsvps`, so `is_party_member` does not count a pending request as a member and
`get_party_poll_data` returns nothing to it.

## 9b. Join requests (Step 8 of the redesign)

A signed-in stranger asks the host of a private party to let them in; the host accepts
or declines. Decided in the vault's *Join Request Database Review* (D1 to D4).

**Why a table of its own.** `public.join_requests` (`event_id`, `user_id`, UNIQUE on the
pair, both FKs `on delete cascade`, so a deleted party or account takes its requests
along) sits outside `rsvps` and `private.invite_opens`. That keeps `has_party_access`,
`has_exact_access` and `is_party_member` false for a pending requester, and with them
everything section 8 hands out only with access: no address, no exact point, no polls.
Verified 2026-10-05 as a requester: `get_party_detail`, `get_my_parties` and
`get_explore_parties` return `location` NULL, the blurred point and `is_exact` false;
`get_party_poll_data` 0 rows; `events` 0 rows. Not in `supabase_realtime`.

**Who reads what.** `join_requests_select_own` (the requester's own rows) and
`join_requests_select_host` (every row of a party one hosts), both `authenticated`. anon
holds no privilege at all. The host learns who asked through
`get_party_join_requests(event_id)`: full name, picture, `created_at`, oldest first,
rows only for the party's host. `profiles` stays own-row-only.

**Writing.** `authenticated` has no INSERT or UPDATE on the table; there is no insert
policy. Rows come in only through `request_to_join(event_id)` (SECURITY DEFINER), which
takes the capacity trigger's lock on the party plus a per-person lock and refuses, each
with a German sentence the app can show: a public party, one's own party, anyone with
access already (RSVP or opened invite link), a party past
`private.party_visible_until` (D1: the moment it leaves the map, no third copy of
either hour constant), a second request to the same party, a full party
(`party_has_room`), and an 11th open request (D2; requests to parties past their cutoff
do not count).

**Full parties on the button.** The app asks `party_has_room(event_id, own id)` to show a
disabled `Diese Party ist voll` instead of `Anfragen`. That function used to answer for
any user id, which let a signed-in user probe whether someone holds a place on a full
party; since `answer_party_has_room_only_for_yourself` a foreign id always gets false.
Every caller passes its own id anyway (the two RSVP policies, `request_to_join`).

**Waitlist** (migration `20261128202656_add_the_waitlist`, vault `Warteliste Plan`). `rsvps.status` takes a
fourth value, `waitlisted`, written through the same RLS path as any answer. The BEFORE
trigger `rsvps_guard_waitlist` (`private.guard_waitlist`) allows it only on a full party
before its start, under the capacity lock, and owns `rsvps.waitlisted_at`: set on
entering, kept when `waitlisted` is saved again, cleared on leaving. `going` on a full
party is still refused by `rsvps_enforce_capacity`. `private.promote_waitlist(event_id)`
moves the longest-waiting rows to `going` (order `waitlisted_at`, then `user_id`) while
places are free, only before the start and not on a cancelled agent event, and pushes
`Du bist dabei – ein Platz ist frei geworden`. It runs after a `going` row changes or is
deleted (block, removal, account deletion included) and after `max_guests` or
`event_date` change; while a party is being deleted it finds no event and does nothing.
`get_my_waitlist_position(event_id)` returns the caller's own place or null.
`get_rsvp_counts_by_status` returns `waitlist_count` as a fourth column. The guest list
sorts waiting people last, in queue order. Change and cancel pushes include them. Join
requests to a full party stay refused.

**Accepting** is `accept_join_request(event_id, user_id)`: the caller must be the
party's host (42501 otherwise, checked inside), the party's lock, the cutoff, then the
request is deleted (refused if it is gone) and an RSVP `going` inserted, in one
transaction. A full party is refused by `rsvps_enforce_capacity` with `Diese Party ist
voll.`; the call rolls back and the request stays. The new RSVP is what releases the
address and the exact point. This is the only RSVP the database writes on someone
else's behalf; every other RSVP still goes through the RLS path of section 9a.

**Declining** is `decline_join_request(event_id, user_id)` since push (section 9e): host
only (42501 otherwise, checked inside), the request is deleted (refused if it is gone),
then the person gets a push. The person may ask again. Since
`drop_join_requests_delete_host` (2026-10-26) the function is the only way to decline:
there is no DELETE policy, and `authenticated` holds no DELETE on the table, so a direct
DELETE fails with `permission denied` (42501). Every other delete runs as SECURITY
DEFINER (`accept_join_request`, `block_user`, the two cleanup triggers below), and the
`on delete cascade` FKs run with the owner's rights. **Withdrawing does not exist:** there is no DELETE policy
or function for the requester (Join Request section 8).

**Cleanup** runs in two triggers in `private`, both SECURITY DEFINER and out of reach of
the API roles: `rsvps_drop_join_request` (AFTER INSERT on `rsvps`) removes the request
of someone who got in through the invite link, and
`events_drop_join_requests_when_public` (AFTER UPDATE OF `is_public`) removes every
request when a party turns public. Requests to finished parties are left in place; the
24-hour filter keeps them out of every list and out of the limit of 10.

**On the requester's screens** `get_my_parties`, `get_explore_parties` and
`get_party_detail` return `my_status = 'requested'` when there is a request and no RSVP,
and `get_my_parties` lists such a party (it used to join `rsvps` with an INNER JOIN).
Same return shapes; position logic untouched.

**Applied through the SQL editor.** The MCP tool declines statements containing DELETE,
so `accept_join_request` and the cleanup triggers were run by Arthur in the SQL editor,
with their versions recorded by hand in `supabase_migrations.schema_migrations`
(`supabase/migrations/README.md`).

## 9c. Report and block (step 13b of the stores)

Apple guideline 1.2 and Google's UGC policy want both inside the app. Decided with Arthur
on 2026-10-14: fixed report reasons, no free text; a block also stops RSVPs, not only join
requests; reports land in a table (the email to Arthur came one session later, below); a
list of blocked people so a
block can be undone.

**`public.blocks`** (`blocker_id`, `blocked_id`, primary key on the pair, CHECK against
blocking oneself, both FKs cascade from `profiles`). `blocks_select_own` and
`blocks_delete_own`, both `authenticated` and both on `blocker_id`, so the blocked person
can never read that they are blocked. **No INSERT policy and no INSERT grant:** rows come
in only through `block_user`, because a direct insert would skip its cleanup. anon holds
nothing. `get_my_blocked_users()` hands the blocker name and picture of the people they
blocked, since `profiles` stays own-row-only.

**One rule, two directions.** `private.has_blocked(blocker, blocked)` is the only place
that reads the table. `private.is_blocked_between(a, b)` is both directions of it. Which one
a function calls is the design:

- **Hiding is one-way**, for the blocker only, so the blocked person notices nothing:
  `get_explore_parties`, `get_my_parties` and `get_party_detail` drop parties whose host the
  caller blocked (`get_party_detail` returns 0 rows, the same as a deleted party);
  `get_party_guest_list` drops the blocked person's row and returns nothing for a blocked
  host; `get_party_poll_data` drops their votes and answers and returns nothing for a
  blocked host. The counts in the database (`party_has_room`, `rsvps_enforce_capacity`)
  are untouched. The UI derives its tallies from the rows, so the blocker sees one fewer.
- **Gates are two-way**: `request_to_join` refuses with `Diese Party kannst du gerade
  nicht anfragen.`, `can_rsvp_to_event` (so `rsvps_insert_authenticated`) refuses any
  RSVP, public party and invite link included, and `private.has_party_access` gives
  neither of the two access to a private party of the other's, whatever rows exist. The
  last one matters because the blocked person can open the invite link again, which
  writes `invite_opens` again.
- Skipped: `get_party_guests` (nothing calls it), `get_hosting_parties` (own parties only),
  `get_party_join_requests` and `accept_join_request` (no request can exist between the two).

**`block_user`** inserts the row and, in the same transaction, deletes the join requests
between the two (both directions), and the RSVPs and `invite_opens` between them on parties
of either one still before `private.party_visible_until`. The blocked person is removed
from the blocker's parties like a removed guest (the triggers in 9a and 8 take their votes,
answers and invite row along), and the blocker leaves the blocked person's parties, rather
than keep a seat they can neither see nor change. It takes the same per-person locks as
`request_to_join` (`'join_requests:' || uid`, lower uuid first), so a request racing the
block lands before the cleanup or sees the block. An RSVP racing it cannot be serialised:
a policy takes no lock (section 3). The window is milliseconds, and the next status change
is refused anyway. **`unblock_user`** deletes the row and restores nothing.

**A's public parties stay fully visible to C**, address and exact point included, because
a public party is exact for everyone by design (section 8). C just cannot RSVP.

**`public.reports`**: `kind` party, answer or user; `reason` spam, harassment,
inappropriate or other; `status` open or handled; `answer_text` only for an answer, at most
25 characters, the wording at report time; `event_id` null exactly for a user report. RLS is
on with **no policy at all**, and anon and authenticated hold no privilege: Arthur reads it
through the dashboard or MCP (the advisor reports INFO 0008 for it, which is intended). Rows
come only from `submit_report(kind, reported_user_id, event_id, answer_text, reason)`, which
takes the reporter from `auth.uid()` and checks that the target exists exactly as
described: the party's host, an answer that exists with that text and that the reporter
may see (the `get_party_poll_data` rule, so a report cannot probe private parties), or a
profile. A repeat is a silent no-op (`UNIQUE NULLS NOT DISTINCT` per reporter and target).
`reports_cap_per_day` (BEFORE INSERT, advisory lock per reporter) allows 20 in 24 hours.
All FKs cascade, so a deleted account or party takes its reports along.

**For the UI session.** Two answers carry no German sentence of their own: an RSVP upsert
by a blocked pair fails with the generic RLS error (42501, `new row violates row-level
security policy for table "rsvps"`), because a policy cannot raise a message; and
`get_party_detail` returns 0 rows for a party whose host the caller blocked, exactly like
a deleted party. The UI maps both. The other refusals are German sentences from the
functions.

Verified 2026-10-14 in rolled-back transactions on the live database as blocker, blocked
and stranger, and for every refusal of `submit_report` (self, duplicate, 21st in 24 hours,
unknown target, anon).

The UI session is done (2026-10-15): the 42501 on an RSVP becomes one sentence in
`rsvpErrorText` (`features/parties/services/parties.service.ts`), and the 0-row detail
ends in `PartyDetail`'s missing state (`onMissing`, the dead link on the invite page).

**Every new report emails Arthur** (migration `20261014233956`, Edge Function
`report-email`), because the terms promise a look within 24 hours and nothing else tells him
a report has arrived. The AFTER INSERT trigger `reports_email_new`
(`private.email_new_report`) calls `net.http_post` (pg_net), which only queues the request;
pg_net sends it after COMMIT. So a rolled-back report sends nothing, and the function's
answer can never fail the insert. If queueing itself fails, an inner `exception` block turns
it into a warning, and the report is stored anyway. Fire and forget, no retry.

- **Content:** `id`, `kind`, `reason`, `created_at`, nothing else (Datenschutz section 7).
  No names, no user ids, no party and no wording go through Resend and Gmail. The mail
  carries the lookup query and the `update … set status = 'handled'` for the dashboard.
- **Authentication:** `verify_jwt = false` (also in `supabase/config.toml`, so a CLI deploy
  cannot turn it back on), because the database has no JWT to send except the public anon
  key. Instead the header `x-report-secret` must match the function secret
  `REPORT_EMAIL_SECRET`. The same value lives in Vault as `report_email_secret`, created
  from random bytes inside the database and read only at call time, so it is in no file and
  no trigger argument (unlike a Database Webhook). Anything else gets 403 before Resend is
  touched.
- **The comparison was fixed after the first live test.** The first "wrong secret → 403"
  check ran before `REPORT_EMAIL_SECRET` was set, so it only proved the "no secret
  configured" branch. Once a (deliberately wrong) secret was set, `timingSafeEqual` from
  `@std/crypto` threw on the different lengths and the function answered 500. Both sides
  are now hashed with SHA-256 first (always 32 bytes, no length leak). Re-tested against
  the deployed fix with five calls, all 403: POST without header, GET, a wrong 5-character
  header, a wrong 64-character header, and the trigger's own request with the real Vault
  secret against the wrong function secret.
- **At most 20 emails per reporter per day:** AFTER INSERT fires only for rows actually
  inserted, so a repeat sends nothing, and `reports_cap_per_day` stops the 21st row.
- **pg_net and the API roles:** `supabase_admin` owns schema `net` and grants USAGE to anon
  and authenticated and EXECUTE to PUBLIC itself; `postgres` cannot revoke that (the
  migration's REVOKEs are no-ops, kept because they ran). It is unreachable anyway: the Data
  API exposes only `public` and `graphql_public` (`net` answers PGRST106), and no function
  in `public` runs dynamic SQL or calls `net`. Keep it that way.

**How a failed email shows up.** There is no alarm in this first version. Three places:

```sql
-- pg_net keeps every answer for 6 hours
select created, status_code, content, error_msg from net._http_response
where status_code is distinct from 200 order by created desc;

-- the safety net, also for anything older: every report not yet handled
select id, kind, reason, created_at from public.reports
where status = 'open' order by created_at;
```

The third place is the function log (Dashboard → Edge Functions → report-email → Logs),
which shows `Resend refused <status> <body>`. Resend's free tier sends 100 mails a day: on a
day with more reports, the rest only appear in the open list.

Verified 2026-10-15 on the live database. In rolled-back transactions: 21 reports from one
reporter gave 20 rows and 20 queued requests, the 21st was refused, and the body held only the
four fields; with the Vault secret missing, the report was still stored. Live, with a
short-lived test account: a wrong function secret gave 403 and no email; an invalid Resend
key gave 502 (`API key is invalid`) and no email; in both cases the report was stored and
the user saw a normal success. With the right key, exactly one email with the planned
content. The test rows and the test account were deleted afterwards, and 0 rows were left.

## 9d. Push tokens (push, commit 2 of the stores)

**`public.push_tokens`** (`token`, `user_id`, `platform`, `created_at`, `updated_at`): one
row says "this device belongs to this person". `token` is the APNs device token as lowercase
hex text and the primary key, so a device has exactly one owner. CHECKs pin the token to
`^[0-9a-f]{64,200}$` and `platform` to `'ios'`. `user_id` references `profiles` with ON
DELETE CASCADE, so account deletion takes the tokens along (section 7) and `delete_self`
stays unchanged.

**Who may do what.** RLS is on. `push_tokens_select_own` and `push_tokens_delete_own`, both
`authenticated` and both on `user_id`: a person reads and deletes only their own rows
(sign-out deletes the token of that device). anon holds nothing. authenticated has no
INSERT, UPDATE, TRUNCATE, REFERENCES or TRIGGER, so rows come in only through
`register_push_token(p_token)`. The table is not in a realtime publication.

**`register_push_token`** takes the person from `auth.uid()` (42501 when signed out),
lowercases the token and refuses anything that is not 64 to 200 hex characters (22023). It
takes a `pg_advisory_xact_lock` per person, then:

- a token that belonged to someone else moves to the caller, and the old row is deleted, so
  the previous person on that phone gets nothing more;
- the same token again only refreshes `updated_at`;
- **at most 10 tokens per person:** the oldest by `updated_at` are deleted, so the anon key
  in the browser bundle cannot fill the table.

Granted to `authenticated` only. If two different accounts register the same new token in
the same instant, the first insert wins; that needs two accounts on one phone within a
millisecond, and the next registration moves it.

**Who reads the table to send.** Only `private.queue_push` (section 9e), which collects a
recipient's tokens for the Edge Function `send-push`. `send-push` itself reads no table.
Push messages show the party title and never a person's name (CLAUDE.md).

Rollback: `supabase/rollbacks/20261025130000_create_push_tokens.sql`; later push migrations
hang on the table, so roll those back first.

Verified 2026-10-25 in a rolled-back transaction on the live database (run by Arthur in the
SQL Editor): anon refused on select, insert, update, delete and the function;
authenticated reads and deletes only own rows and cannot insert or update directly; both
CHECKs and the function's own check refuse bad input; a valid token is stored, a repeat only
refreshes `updated_at`, a second user takes the token over, the 11th token removes the
oldest; deleting a profile removes its tokens; the rollback file removes everything. After
applying: RLS on, no anon privileges, table empty.

## 9e. Push for join requests (push, commit 5 of the stores)

Three moments send a push, each to exactly one person, each with the party title as title,
a fixed German sentence as body, and `data` = `{ "event_id": … }` only. Never a name, an
address or a time, because the text lands on the lock screen and passes through Apple.

| Moment | Where | To | Body |
|---|---|---|---|
| New request | trigger `join_requests_push_new` (AFTER INSERT, `private.push_new_join_request`) | host | `Neue Anfrage für deine Party` |
| Accepted | end of `accept_join_request` | requester | `Du bist dabei – deine Anfrage wurde angenommen` |
| Declined | end of `decline_join_request` | requester | `Deine Anfrage wurde leider abgelehnt` |

**`private.queue_push(recipient, actor, event_id, body)`** is the one place that decides and
sends. SECURITY DEFINER, empty `search_path`, executable by its owner only, so the app can
never call it. It sends nothing, without error, when there is no recipient or the recipient
is the actor; when the recipient has no row in `push_tokens`; when either has blocked the
other (`private.is_blocked_between`); when the party is gone or past
`private.party_visible_until`; or when the Vault secret is missing (a warning). Otherwise it
calls `net.http_post` to `send-push` with all of the recipient's tokens (at most 10, section
9d) in one request and the title cut to 100 characters (the function's limit).

**Push can never fail the action.** `net.http_post` only queues a row; pg_net sends it after
COMMIT, so a rolled-back request, accept or decline sends nothing, and `send-push`'s answer
arrives too late to matter. Errors are caught twice: inside `queue_push` (pg_net, Vault, a
table), and around every call to it (the trigger and both RPCs), which also covers a missing
or broken `queue_push`. Both turn into a warning with the party id and the error text,
never a token, title or name. Fire and forget, no retry.

**Authentication.** `send-push` has `verify_jwt` off and checks the header `x-push-secret`
against its secret `PUSH_SECRET`. The same value lives in Vault as `push_secret`, generated
inside the database on 2026-10-26 and copied into the Dashboard by Arthur, read only at call
time, so it is in no file and no trigger argument.

**`decline_join_request(event_id, user_id)`** replaces the direct DELETE in `RequestsPage`,
shaped like `accept_join_request`: `Diese Party gibt es nicht mehr.` (P0002), `Nur der Host
kann Anfragen ablehnen.` (42501), `Diese Anfrage gibt es nicht mehr.` (P0002). No cutoff,
because the DELETE policy has none either; after the cutoff `queue_push` sends nothing. No
advisory lock: an accept and a decline racing each delete the same row, and the row lock lets
one win. Granted to authenticated only; the advisor lists it as intended, like
`accept_join_request`. **`join_requests_delete_host` is gone** since
`20261026130000_drop_join_requests_delete_host.sql`, applied after the app with the function
was live, together with authenticated's DELETE on the table, so the function is the only way
to decline (and the push cannot be skipped).

**pg_net's tables and the API roles.** `net.http_request_queue` holds each request, the
`x-push-secret` header included, until the worker sends it (usually under a second).
`net._http_response` keeps the answer for 6 hours (`pg_net.ttl`): status, headers and the
body `{sent, dead: [tokens], failed}`, so dead device tokens, no names and no titles. Both
belong to `supabase_admin`, which grants all privileges to PUBLIC with RLS off; `postgres`
cannot revoke that (same as section 9c). So at the SQL level anon and authenticated hold
SELECT. They cannot reach it: the Data API exposes only `public` and `graphql_public` (`net`
answers PGRST106), pg_graphql is not installed, and no function in `public` reads `net` or
runs dynamic SQL. Keep it that way. In practice only Arthur (SQL editor, MCP) and Supabase's
own roles read them.

**How a failed push shows up.** No alarm. Status only, never the content (it holds tokens):

```sql
select created, status_code, error_msg from net._http_response
where status_code is distinct from 200 order by created desc;
```

The warnings land in the Postgres log, and `send-push` logs step, HTTP status and Apple's
reason (Dashboard → Edge Functions → send-push → Logs).

Verified 2026-10-26 in one rolled-back transaction on the live database, with throw-away
users, parties and fake tokens, acting as each user through `set local role` and
`request.jwt.claims`; the rows were read from `net.http_request_queue` (url, body without
tokens, token count; never the headers). A new request queued one call to the host, an
accept one to the requester (RSVP `going`, request gone), a decline one to the requester
(request gone), each with the party title, its sentence and only the party id. Nothing was
queued for: a host or requester without tokens (the action still succeeded), actor equal to
recipient, a block in either direction, a finished party. A stranger got `Nur der Host kann
Anfragen ablehnen.` (42501), anon `permission denied` (42501), and the request stayed. Two
tokens of one host went out as one call with both. With the Vault secret renamed, and with
`push_tokens` renamed so that `queue_push` itself raised, request, accept and decline all
succeeded and nothing was queued (the warnings themselves are not visible through MCP).
Afterwards: no test user, party, token or queue row left, and the Vault and table names as
before.

**Not in this version:** pushes for party changes and cancellations, cleanup of dead tokens
(`send-push` reports them, nothing deletes them), opening the party on tap.

Rollback, newest first: `supabase/rollbacks/20261026130000_drop_join_requests_delete_host.sql`
(policy and DELETE back), `20261026120000_add_decline_join_request.sql`
(only after `RequestsPage` deletes directly again), `20261026110000_push_accepted_join_requests.sql`,
`20261026104449_push_new_join_requests.sql`, `20261026103803_add_queue_push.sql`.

## 9f. Party agent (agent steps 2, 2026-11-11)

The party agent finds public events and Arthur approves each one (vault: *Party Agent*,
*Party Agent Database Review*). Two decisions shape the database.

**Drafts never touch `events`.** Everything the agent finds lands in
`private.agent_candidates` (kind `new`, `change` or `cancel`; status `draft`,
`approved`, `discarded`, `expired`). The API roles have no USAGE on `private`, so a draft
is unreachable by construction, and none of the functions that hand out parties needs a
draft filter. Only an approval copies a candidate into `events`. Its CHECKs mirror the
ones on `events` so an approval never fails on one. A certain duplicate is the same
`source_url` on the same `starts_on` (recurring parties share one page), enforced by a
partial unique index on open and approved `new` candidates.

**An agent event is a party hosted by the system account.** `private.agent_config` holds
the one id (`private.agent_system_account()`), `private.is_agent_event(id)` asks it.
Nobody can fake one: RLS on `events` only lets a user write their own `host_id`. No agent
column was added to `events` on purpose, because `authenticated` holds table-level INSERT
and UPDATE there (section 2), so any new column is writable by every user at once.
Agent-only details live in `public.agent_event_details` (source link, start day,
organiser, `last_checked_at`, `cancelled_at`), RLS on with no policy and no privilege for
anon or authenticated; the app reads them through `get_agent_event_details(event_id)`,
which answers only for public, still visible agent events and only for signed-in callers.

**What changes for users.**

- No guest names on agent events: `get_party_guest_list`, `get_party_guests`,
  `get_event_attendees`, `get_event_attendees_for_events` and
  `get_event_attendees_by_invite_code` return no rows for them. The counts still come from
  the count functions. A public event is open to strangers, so a name list would show
  everyone who is going.
- A cancelled agent event (`cancelled_at` set) takes no new RSVP and no change to `going`
  or `maybe`: `public.rsvp_is_open(event_id)` (SECURITY DEFINER, because a policy cannot
  read `private` or the locked table) sits in `rsvps_insert_authenticated` and
  `rsvps_update_own`. Leaving (DELETE) still works.
- `block_user` refuses the system account (`areuout kannst du nicht blockieren.`, 22023):
  a block would hide every agent event without explanation.
- `reports.reason` also takes `organizer` ("Ich bin der Veranstalter").
- `events.website_url` (all parties): CHECK `^https://`, no spaces, at most 500
  characters. No `GRANT SELECT` since agent step 9 (`20261119152029`): like `location`,
  it is readable only through `get_party_detail`, never straight from `events`. Since
  agent step 8 the app reads and
  writes it through the party functions: `get_party_detail` returns `website_url` under
  the same rule as `location` (only with exact access, and for everyone but the host only
  until `private.party_visible_until`), so a stranger on a blurred private party never
  gets it. `create_party` and `update_party` take `p_website_url` (DEFAULT NULL).
  `update_party` keeps the link when the parameter is NULL, because the App Store version
  does not send it; `''` removes the link.
- `events.organizer_name` (all parties, agent step 8b): CHECK 1–40 characters after trim,
  its own `GRANT SELECT`. Returned by `get_party_detail` to everyone who gets the row (like
  motto and price, not tied to the address); `create_party` and `update_party` take
  `p_organizer_name` with the same keep rule as the website (NULL keeps, `''` removes). An
  agent event keeps its organiser in `agent_event_details.organizer_name` (≤ 200); the app
  shows that one when `events.organizer_name` is empty. `get_explore_parties`,
  `get_my_parties` and `get_hosting_parties` return the same choice as their last column
  `organizer_name` (Parties tab, cards `Clubs` and `Highlights`); the agent's name only for
  public parties, like `get_agent_event_details`.

**Admins.** `private.admins (user_id)` and `private.is_admin()`; no role column on
`profiles`. Every admin function (agent step 4) checks `private.is_admin()` first.

**Run log and blocked sources.** `private.agent_runs` (one row per run and category,
counts, tokens, cost, error) and `private.agent_blocked_sources` (source links of removed
events; the agent never adds them again).

Applied 2026-11-11, see `supabase/migrations/README.md`.

**The agent itself (agent step 3, 2026-11-12).** Edge Function `party-agent`, one category
per call, started with the header `x-agent-secret` (secret `AGENT_SECRET`, `verify_jwt`
off, same pattern as `send-push`). Even `service_role` has no USAGE on `private`, so the
function does not go through PostgREST: it connects with the built-in secret
`SUPABASE_DB_URL` (role `postgres`) and writes only `private.agent_candidates` and
`private.agent_runs`, never `events`. Every event is checked in code against its source
page (robots.txt, name, date, place, 14-day window, price), geocoded with Photon (the app's
service; Nominatim answers Supabase's servers with 403). Since 2026-11-23 Photon also answers
the Edge Functions with 403, so after the first failure a call geocodes through
`private.photon_get(url)` (extension `http`, synchronous, only Photon URLs, no API role may
execute it). pg_net cannot do this: it is busy with the call that started the agent. If
geocoding fails both ways, the run row gets an error and the run push says
`Agent-Lauf fehlgeschlagen`. The events are then compared with the known source
links (all statuses, so a discarded draft never comes back), the open drafts and all
upcoming public parties. Stock photos live in `event-backgrounds/<system account>/<type>/`.

**Review and push (agent step 4, 2026-11-13).** Four RPCs for the admin screen `/admin`
(`Neue Events`), all SECURITY DEFINER, granted to `authenticated` only, and each one checks
`private.is_admin()` first (42501 `Nur Admins dürfen das.` for everyone else, so typing the
URL or calling the API gets nothing):

- `am_i_admin()`: the page `/admin` answers 404 unless it is true; the profile shows the row
  `Neue Events` only when it is true.
- `get_agent_drafts()`: first sets drafts whose event has started to `expired` (no schedule
  needed; pg_cron comes in step 7), then returns the open `new` drafts, soonest first, with
  the title of `duplicate_of` as `duplicate_title`.
- `approve_agent_candidate(id)`: only an open `new` draft whose event has not started.
  Inserts the event (host = system account, `is_public`, no `max_guests`, a 12-character
  invite code from the same alphabet as `generateInviteCode`) and its
  `agent_event_details` row, and marks the candidate `approved` with `event_id`. The map
  shows it through `get_explore_parties` like any public party.
- `discard_agent_candidate(id)`: open draft to `discarded`; the agent never proposes the
  source link again (it compares all statuses).

**`private.queue_admin_push(body)`** follows `private.queue_push` (section 9e): the tokens of
every admin, Vault `push_secret`, `net.http_post` to `send-push`, title `Neue Events`, data
`{ "path": "/admin" }`. Owner only; `party-agent` calls it after each category call when
there are new drafts (`[n] neue Events warten auf dich`) or the call failed
(`Agent-Lauf fehlgeschlagen: …`). Every error turns into a warning, so a run never fails on
the push. In the app, `features/push/PushTaps.tsx` follows a tapped push only to paths on
its allowlist (today `/admin`).

Verified 2026-11-13 in rolled-back transactions on the live database: Arthur gets the 5
drafts, approve creates a public event of the system account with fuzzy position and
details row, discard leaves 3, a second decision on the same draft gets P0002; a stranger
gets 42501 on all three admin RPCs, `am_i_admin` false, and sees an approved event in
`get_explore_parties`; anon holds no EXECUTE; `queue_admin_push` queues nothing for an
admin without tokens. Rollback: `supabase/rollbacks/20261113200537_add_agent_review.sql`.

**Agent events in the app (agent step 5, 2026-11-14).** Migration `20261114184640`:

- `get_agent_event_details` also returns `going_count`, the number of `going` RSVPs. The
  count functions (`get_rsvp_counts_by_status`) answer only party members, so a stranger
  would see 0. Same rules as before: public, still visible agent events, signed-in callers
  only. Still no names anywhere. The app shows `gelistet von areuout`, `Veranstalter: …`,
  the count and `Quelle ansehen` whenever this function returns a row.
- Report reason `organizer` on an agent event: the AFTER INSERT trigger
  `reports_push_organizer` (`private.push_organizer_report`) calls `private.queue_admin_push`
  with `Veranstalter-Meldung: <title>` (title only, no name). The email to Arthur
  (`reports_email_new`) still goes out as for every report. The app offers the reason only
  on agent events.
- Three admin RPCs (authenticated only, `private.is_admin()` first, 42501 otherwise):
  `get_agent_reports()` lists open organiser reports per agent event; `keep_agent_event(id)`
  sets them to `handled`; `remove_agent_event(id)` writes the source link to
  `private.agent_blocked_sources` (`organizer_request`) and then deletes the event.
  **The order matters:** `agent_candidates.event_id` cascades, so deleting the event also
  deletes the approved candidate the agent used to recognise the source. Without the block
  the next run would add the event again. Since migration `20261114191338` it also sets
  every open draft of the same source link to `discarded` (other dates of a recurring
  event, found in the iPhone test). **Known gap:** the block hangs on the link, not on the
  event, so the same event found on another site comes back as a draft (parked in the
  vault's build order).

Verified 2026-11-14 in one rolled-back transaction on the live database (see
`supabase/migrations/README.md`). Rollback: `supabase/rollbacks/20261114184640_add_agent_display.sql`.

**Re-check, changes and cancellation (agent step 6, 2026-11-14).** Migration `20261114192638`:

- `party-agent` re-checks, before each search, the approved, not cancelled, upcoming agent
  events of its category (`other` runs with `club`; `recheck.ts`, at most 60 s). It reads the
  source page itself (robots.txt as for new events), a short Claude call without tools pulls
  out date, times, place, price and "cancelled", and the code checks them against the page:
  a new date or price must be on it, a new place must be more than 100 m away, a
  cancellation needs a word like `abgesagt` on the page. Description and wording are never
  compared. It sets `last_checked_at` and writes proposals as `agent_candidates` with kind
  `change` (the row carries the proposed state, `changes` names only the changed fields:
  `starts_at`, `ends_at`, `location` with `lat`/`lng`, `price`) or `cancel`. A proposal that
  is already open or was discarded is not made again; an older open one of the same kind
  expires. Index `agent_candidates_one_open_proposal`: one open proposal per event and kind.
  `agent_runs` counts `rechecked` and `proposals`.
- `get_agent_proposals()` (admin only, 42501 otherwise): first expires open proposals whose
  event has started, then returns the open ones with the current and the proposed values.
- `approve_agent_proposal(id)` (admin only): applies only the fields in `changes` to `events`
  (and `starts_on` when the day moves), or sets `cancelled_at` (open changes of the event
  expire). Then every guest with `going` or `maybe` gets a push through `private.queue_push`
  (actor = system account): title = party title, body `Geändert: Datum, Uhrzeit, …` or
  `Die Party wurde abgesagt`, no name. Each call is caught, so the approval never fails on a
  push. Verwerfen uses `discard_agent_candidate`.
  Since 2026-11-23 (section 9h) only the cancel path sends its own push; an approved change
  pushes through the trigger `events_push_changes`.
- The app shows `Abgesagt` and no RSVP button or bar when `cancelled_at` is set;
  `rsvp_is_open` (step 2) refuses the write anyway.

Verified 2026-11-14 in one rolled-back transaction on the live database (see
`supabase/migrations/README.md`). Rollback: `supabase/rollbacks/20261114192638_add_agent_proposals.sql`.

**Schedule (agent step 7, 2026-11-15).** Migration `20261115205332`:

- `pg_cron` is on. Jobs (pg_cron runs in UTC; 13:00 UTC is 14:00 in Leipzig in winter,
  15:00 in summer): `party-agent-club`, `-concert`, `-festival`, `-open-air` every Monday
  and Thursday at 13:00, 13:10, 13:20, 13:30, then `party-agent-finish` at 13:50;
  `agent-expire-candidates` every hour at :05. `select jobname, schedule from cron.job;`
- `private.call_party_agent(category)` posts to `party-agent` through pg_net with the header
  `x-agent-secret`, read at call time from Vault `agent_secret` (entered by Arthur, same value
  as the function secret `AGENT_SECRET`). The secret is in no migration, job text or log.
  Without it the function writes an error row (`Nicht gestartet: Vault-Secret …`).
- `private.finish_agent_run()` looks at the rows of the last 55 minutes: a call without
  `finished_at` gets `Abgebrochen: kein Abschluss …`, a category without a row gets an error
  row `Nicht gestartet: keine Antwort von party-agent` (e.g. a wrong secret, 403). Then
  **one** admin push per full run through `private.queue_admin_push`: `… neue Events und …
  Änderungen warten auf dich` and/or `Agent-Lauf fehlgeschlagen: <categories> – <reason>`.
  No retry; the next scheduled run starts normally. `party-agent` itself no longer pushes
  (it did once per call since step 4), so a manual curl run pushes nothing; call
  `select private.finish_agent_run();` afterwards for the push.
- `private.expire_agent_candidates()`: the expiry rules of `get_agent_drafts` and
  `get_agent_proposals` on a schedule (both RPCs still expire on load as well).
- `private.agent_cost_by_month` (security_invoker): calls, failed calls, drafts, proposals,
  tokens, searches and `cost_usd` per month in Leipzig time. SQL editor only.

All three functions are owner only (no EXECUTE for public, anon, authenticated).

Verified 2026-11-15/16 on production: a rolled-back transaction for the error paths (no
secret, unfinished call, missing category, nothing found gives no push); then two real
runs with the jobs set to a one-off time: all four categories (11 drafts, 0.53 $) and one
push; with a broken `ANTHROPIC_API_KEY` four error rows (401) and one push
`Agent-Lauf fehlgeschlagen`. Rollback: `supabase/rollbacks/20261115205332_schedule_party_agent.sql`.

## 9g. Native app fields (native redesign step 0, 2026-11-20)

Applied as `20261120091233` and `20261120091320`. The native iOS app (vault:
`Native Redesign.md`) needs four new party fields and one login check. All of it is
backwards compatible: the web app and the App Store version 1.0 call the functions
without the new parameters and ignore the new columns.

- `events.category` (`house`, `club`, `open_air`, `festival`, `other`; since
  `20261202203841` also `birthday`, and since `20261202204320` `school`
  instead of the briefly allowed `bar`) and
  `events.category_other` (1–20 characters, set exactly when the category is `other`).
  Optional in the database, because the web app and older parties have none; the native
  app requires it. Own `GRANT SELECT`, not tied to the address.
- `events.is_all_day` (default false). Display only: the app sets `event_date` to the
  start and `ends_at` to the end of the day, so `private.party_visible_until` needs no
  change. Own `GRANT SELECT`.
- `events.price` now takes 0 (the app shows `Kostenlos`), still at most 9999.99, and at
  most 2 decimals (CHECK `price = round(price, 2)`).
- `events.website_title` (1–40 characters, only with `website_url`). No `GRANT SELECT`,
  like `website_url`: returned only by `get_party_detail`, under the same rule as the
  address.
- `get_explore_parties`, `get_my_parties`, `get_hosting_parties` return `category`,
  `category_other`, `is_all_day` as new last columns; `get_party_detail` also
  `website_title`.
- `create_party` and `update_party` take `p_category`, `p_category_other`, `p_is_all_day`,
  `p_website_title` (DEFAULT NULL). `update_party` keeps each of them when NULL; when the
  website link goes away, its title goes with it.
- `approve_agent_candidate` sets the category from the agent's `event_type`: `club`,
  `festival`, `open_air` map one to one, `concert` becomes `other` / `Konzert`, `other`
  becomes `other` / `Event`.
- `update_party` is SECURITY DEFINER since `20261121103724`: it reads `website_url` and
  `website_title` to keep them when the parameter is NULL, and `authenticated` has no SELECT
  on those columns (since `20261119152029`), so as invoker it failed for every user with
  `permission denied for table events`. It still only touches `id = p_id and host_id =
  auth.uid()` and raises 42501 otherwise.
- Clients that write `events` directly (delete, `invite_code`) must ask for
  `return=minimal`: returning the row needs SELECT on every column, which `authenticated`
  does not have. supabase-swift defaults to `.representation`.
- `public.email_account_status(p_email)` (SECURITY DEFINER, granted to `anon`): returns
  `new`, `password` or `no_password` for the native login. Tells anyone whether an address
  is registered (decided by Arthur). Every call counts against 10 per IP and minute in
  `private.email_check_calls` (same pattern as `private.invite_lookup_misses`), then
  `PT429`.

## 9h. Change push and 48-hour reminder (App 2.1, 2026-11-23)

Migration `20261123123041_push_party_changes_and_reminder.sql`, rollback in
`supabase/rollbacks/`. Every push goes through `private.queue_push` (section 9e), so the
same rules hold: no name, address or time in the text, never to the actor, never across a
block, never for a past party, and a failing push never fails the write.

- **`events_push_changes`** (AFTER UPDATE OF `event_date`, `ends_at`, `is_all_day`,
  `location`, `lat`, `lng`): every guest with `going` or `maybe` gets
  `Geändert: Datum, Uhrzeit, Ende, Ort` (only the words that changed, Berlin time for date and
  time). Actor = `auth.uid()`, or the host when there is none. Covers host edits, admin edits
  of agent parties and approved agent proposals. Motto, dress code, picture, price and the
  rest send nothing.
- **`events_push_cancelled`** (BEFORE DELETE): every guest with `going` or `maybe` gets
  `Die Party wurde abgesagt`. Covers the host deleting, `remove_agent_event` and the
  cascade from a deleted host account. The push carries the party id; the app shows
  "Diese Party gibt es nicht mehr" when the party is gone.
- **`private.send_party_reminders()`**, cron job `party-reminders` at minute 15 of every hour:
  parties starting in more than 47 and at most 48 hours that are not yet in
  **`private.party_reminders`** (new, one row per party, cascade with the event) get one
  push, `Bald ist es so weit. Bist du dabei?`, to guests with `maybe` and to everyone in
  `private.invite_opens` without a row in `rsvps`. Actor = the host.

## 9i. Admins follow a verified email (2026-11-23)

Migration `20261123125446_make_admins_follow_a_verified_email.sql`, rollback in
`supabase/rollbacks/`. `private.admins` still decides (`private.is_admin()`,
`private.queue_admin_push` and all admin functions are unchanged), but its rows now
come back by themselves: deleting an account removed its row (cascade from `profiles`),
and a new account with the same address was no admin.

- **`private.admin_emails`** (new; `email` lowercase, primary key; no grant for `anon` or
  `authenticated`): the addresses whose account is an admin. Today: Arthur's address.
- **`profiles_admin_from_email`** (AFTER INSERT on `profiles`, function
  `private.admin_from_email()`): inserts the new profile into `private.admins` when the
  user's address is in `admin_emails` and `email_confirmed_at` is set. An unconfirmed
  sign-up with a foreign address never becomes an admin. Errors become a warning, so a
  profile never fails because of it.
- One backfill ran with the migration for existing profiles.
- To add or remove an admin: insert into or delete from `private.admin_emails`, and for an
  existing account also `private.admins`.
- Apple "hide my email" addresses do not match; the admin must sign in with the listed
  address (email or Google).

## 9j. Party chat (chat step 1, 2026-12-05)

Migration `20261205153438_add_the_party_chat.sql`, rollback in `supabase/rollbacks/`.
Plan in the vault: `Chat Plan`. Push, report and word filter come in later migrations.

- **Who:** the host and everyone with a row in `rsvps` for the party (any status). Never on
  agent events. Checked by **`private.may_use_chat(event_id)`** (security definer, no grant
  for the API roles).
- **`chat_messages`** (`id`, `event_id`, `sender_id`, `body` 1–500 characters and trimmed,
  `reaction_counts` jsonb `{emoji: count}`, `created_at`; cascade with the event and the
  profile). RLS: `authenticated` may only SELECT, through `chat_messages_members_read`
  (`public.is_party_member` and not sent by someone the reader blocked). In the
  `supabase_realtime` publication, the first table there, for live messages and reactions.
- **`chat_reactions`** (`message_id`, `user_id`, `emoji` one of ❤️ 👍 👎 😂 ‼️ ❓; one per
  person and message) and **`chat_state`** (`event_id`, `user_id`, `last_read_at`, `muted`):
  RLS on, no policy, no grant. Only the functions read them; the app sees counts, never who
  reacted.
- **Functions** (security definer, `authenticated` and `service_role`):
  - `get_chat_messages(event_id, before, limit)`: newest first, 50 by default, at most 100.
    Last name as in the guest list (initial only on public parties, except for the host).
    Includes `my_reaction`.
  - `get_chat_summary(event_id)`: `can_chat`, last message with first name, `unread_count`
    (others' messages after `last_read_at`), `muted`. For the chat card.
  - `send_chat_message(event_id, body) → uuid`: also marks the chat as read for the sender.
  - `delete_chat_message(message_id)`: own messages only.
  - `set_chat_reaction(message_id, emoji)`: NULL removes; recounts `reaction_counts`.
  - `mark_chat_read(event_id)`, `set_chat_muted(event_id, muted)`.

## 9k. Chat push (chat step 3, 2026-12-06)

Migration `20261206155715_push_new_chat_messages.sql`, rollback in `supabase/rollbacks/`.

- **`private.queue_push`** has a fifth, optional `p_open text`: when set, the push carries
  `data.open` next to `data.event_id`. The native app opens the chat for `open = 'chat'`.
  Every existing call with four values is unchanged.
- **`chat_state.pushed_at`** (new): when this person last got a chat push for this party.
- **`chat_messages_push`** (AFTER INSERT on `chat_messages`, function
  `private.push_chat_message()`): the host and every guest with `going`, `maybe` or
  `waitlisted` get `Neue Nachricht im Chat` (title = party title, no name, no text), except
  the sender, a muted chat, and anyone blocked either way. At most one push until the chat
  is read again: only when `pushed_at` is null or not after `last_read_at`. Errors become
  a warning; the message is always saved.

## 9l. Chat report and word filter (chat step 4, 2026-12-06)

Migration `20261206160154_report_chat_messages_and_filter_words.sql`, rollback in
`supabase/rollbacks/`.

- **`reports`** gets `kind = 'message'`, `message_id` (FK to `chat_messages`, `on delete set
  null`) and `message_text` (copy of the message, max 500, set only for `message`).
  `reports_once_per_target` now includes `message_id`: one report per message and person.
  Same reasons, daily limit and email to Arthur as the other kinds.
- **`report_chat_message(message_id, reason)`** (authenticated): the server takes sender,
  party and text from the message. Only people who may use the chat; not one's own message;
  reasons `spam`, `harassment`, `inappropriate`, `other`. A second report is ignored.
- **`private.chat_blocked_words`** (25 words and phrases, no API access) and
  **`private.has_blocked_word(text)`**: whole words, case ignored (`\m … \M`).
- **`send_chat_message`** rejects a message with a blocked word (`22023`, German message the
  app shows as is).
- Blocking needs nothing new: `block_user` already hides the blocked person's messages.

## 9m. Friends, saved parties and profiles (profile redesign, 2026-12-07)

Migration `20261207215701_add_friends_and_saved_parties.sql`, rollback in `supabase/rollbacks/`.

- **`saved_parties`** (`user_id` default `auth.uid()`, `event_id`, `created_at`; PK both): the
  star next to `Teilnehmen`/`Anfragen`. RLS: select, insert and delete own rows only. Read through
  **`get_saved_parties()`**, same shape and filter as `get_explore_parties` (with position,
  still inside `party_visible_until`, host not blocked either way).
- **`friendships`** (`requester_id`, `addressee_id`, `status` `pending`/`accepted`,
  `created_at`, `accepted_at`): one row per pair (`friendships_one_per_pair` on least/greatest).
  Clients only read their own rows; every write goes through the functions:
  - `send_friend_request(user)` (`Folgen`): returns `outgoing`, or `friends` when the other
    person had already asked. Not oneself, not the agent account, not across a block (looks
    like a deleted account). At most 50 open outgoing requests (`54000`).
  - `accept_friend_request(user)`, `remove_friendship(user)` (withdraw, decline, unfriend).
  - `get_friend_requests()`: open requests to me, for News.
- **`get_my_join_requests()`**: join requests to all my parties still inside
  `party_visible_until`, for News (accept/decline use the existing functions).
- **`get_profile(user)`**: name, picture, `friends_count`, `attended_count` (all `going`
  RSVPs, past included), `hosted_count` (all hosted events), and `friendship` from the
  caller's side (`self`, `friends`, `outgoing`, `incoming`, `none`). Visible to every
  signed-in user; no row across a block.
- **`get_profile_parties(user, list)`**, PartySummary shape:
  - `upcoming_hosted`: hosted, with position, inside `party_visible_until`. For everyone.
  - `hosted`, `attended` (all, past included; `attended` = `going` only): only the person
    and their friends. **Deliberately also shows a friend's public parties**, although a public
    party's guest list is otherwise host-only (Arthur, 2026-12-07). Past parties without a
    position get 0/0 (the lists show no map).
- **`get_friends(user)`**: only the person and their friends; blocked people left out.
- **`search_people(query)`**: name contains the query (`%`/`_` escaped), at least 2
  characters, not oneself, not the agent account, not across a block, at most 20 rows.
- **`block_user`** additionally deletes the friendship or open request between the two.
- Account deletion: both tables cascade from `profiles`.
- No push for friend requests yet (`queue_push` needs a party).

**Push for friend requests (2026-12-07, `20261207222242_push_friend_requests`).** Trigger
`friendships_push` (AFTER INSERT or UPDATE OF status, `private.push_friendship`) calls
`private.queue_user_push(recipient, actor, body, data)`, which works like `queue_push` (tokens,
block check, Vault `push_secret`, `send-push`) but has no party: title is always `areuout`.
A new pending request pushes `Neue Freundschaftsanfrage` to the addressee with data
`{ "open": "news" }`, at most once per requester and addressee per 24 hours
(`private.friend_request_pushes`, no client access). Accepting pushes `Deine
Freundschaftsanfrage wurde angenommen` to the requester with data
`{ "open": "profile", "user_id": <addressee> }`. Declining, withdrawing and removing push
nothing. Errors become warnings; the friendship stays. Verified in a rolled-back transaction:
request 1 push, re-request 0, accept 1, blocked 0. Rollback:
`supabase/rollbacks/20261207222242_push_friend_requests.sql`.

## 9n. Direct messages (2026-12-07)

Migration `20261207223910_add_direct_messages.sql`, rollback in `supabase/rollbacks/`.
Plan in the vault: `Direct Messages Plan`.

- **Who:** two friends (`private.are_friends`). After unfriending, the history stays readable
  and nobody can send. When either blocked the other, the thread is gone for both
  (`private.dm_partner` returns null).
- **`dm_threads`** (`id`, `user_a` < `user_b`, unique pair, `last_message_at`),
  **`dm_messages`** (like `chat_messages` with `thread_id`; in `supabase_realtime`),
  **`dm_reactions`**, **`dm_state`** (`last_read_at`, `muted`, `pushed_at`). RLS: the two
  people may SELECT threads and messages (minus senders they blocked); reactions and state
  have no policy. Everything cascades from `profiles`, so deleting an account deletes its
  whole threads, the other person's messages included.
- **Functions** (security definer, `authenticated` and `service_role`): `open_dm(user)` →
  thread id (friends only, creates the thread), `get_dm_thread(thread)` (partner, `can_send`,
  `muted`), `get_dm_messages`, `send_dm_message` (friends only, word filter),
  `delete_dm_message`, `set_dm_reaction`, `mark_dm_read`, `set_dm_muted`,
  `report_dm_message`, and **`get_inbox()`**: DMs and party chats with at least one message
  in one list, newest first (at most 200), with preview, unread count, muted and `can_send`.
- **Push:** trigger `dm_messages_push` (`private.push_dm_message`) sends `Neue Nachricht`
  through `queue_user_push` (title `areuout`, data `{ "open": "dm", "thread_id": … }`). At
  most one until the thread is read again, none when muted, none across a block.
- **Reports:** `reports.kind` adds `dm`, with `dm_message_id` (FK, `on delete set null`) and
  `message_text`; `event_id` is null for `dm`. `report-email` labels it `Direktnachricht` (version 21).
- Verified 2026-12-07 in a rolled-back transaction with three people: same thread twice,
  stranger denied, trimming, word filter, one push then none, unread 2 → 0 after read,
  reaction count, report with text, stranger reads 0 (RPC and RLS), unfriended: no send,
  history readable, `can_send` false; blocked: 0 messages and gone from the inbox.

## 9o. Friends going (profile redesign step 8, 2026-12-08)

Migration `20261207230820_add_friends_going.sql`, rollback in `supabase/rollbacks/`. No
table, one function.

- **`get_friends_going(event_ids uuid[])`** (security definer, `authenticated` and
  `service_role`, at most 100 ids): per party the accepted friends with status `going`
  (`event_id`, `user_id`, names, avatar). The host is never listed. Public parties for
  everyone; private parties only when the caller is a member (`is_party_member`: host or an
  answer). Blocked people in either direction are left out, and so is a party whose host is
  blocked.
- The app shows up to three avatars at the top right of every party card and a `Freunde`
  card in the party detail (`Lena, Max und 2 weitere gehen hin` → list → profile).
- Verified 2026-12-08 in a rolled-back transaction: friend shown, stranger and host not,
  private party 0 for an outsider and shown after answering, `maybe` hidden, blocked
  hidden, 101 ids rejected, no `anon` execute.

## 9p. Delete a chat from the inbox (2026-12-08)

Migration `20261208183520_hide_chats_from_inbox.sql`, rollback in `supabase/rollbacks/`.
"Chat löschen" in the chat's three-dot menu. No message is deleted.

- **`chat_state.hidden_at`**, **`dm_state.hidden_at`** (new): since when the person hid the
  chat.
- **`hide_chat(event_id)`**, **`hide_dm(thread_id)`** (`authenticated`, `service_role`):
  set `hidden_at` and `last_read_at` to now. Only for people who may use the chat.
- **`get_inbox()`**: a hidden party chat stays out; a hidden DM stays out until a message
  newer than `hidden_at` arrives.
- **`mark_chat_read`**, **`mark_dm_read`** clear `hidden_at`, so opening the chat again
  (party detail, friend's profile) brings it back.
- **`private.push_chat_message()`** skips people who hid the party chat. DM pushes are
  unchanged.

## 10. Checking this file against the database

Do not trust the above. The database answers all of it, and the Supabase MCP is the
fastest way to ask. `supabase/migrations/` is **not** a substitute: it runs roughly 22
migrations behind the live database (plus the 7 added in Step 2), for the reasons in
`supabase/migrations/README.md`.

```sql
-- Policies: who may do what, per table
select tablename, policyname, cmd, roles::text, qual, with_check
from pg_policies where schemaname = 'public' order by tablename, cmd;

-- Grants: the layer underneath the policies (section 2)
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public' and grantee in ('anon', 'authenticated');

-- Functions: which are SECURITY DEFINER, and who may execute them (section 4)
select p.proname, p.prosecdef, p.proconfig,
       pg_get_function_identity_arguments(p.oid)
from pg_proc p where p.pronamespace = 'public'::regnamespace order by p.proname;

-- Triggers: where a policy was not enough (section 3)
select c.relname, t.tgname, pg_get_triggerdef(t.oid)
from pg_trigger t join pg_class c on c.oid = t.tgrelid
where c.relnamespace = 'public'::regnamespace and not t.tgisinternal;

-- Constraints and indexes: what the UI cannot be trusted to enforce
select conname, contype, confdeltype, pg_get_constraintdef(oid)
from pg_constraint where connamespace = 'public'::regnamespace;
select indexname, tablename, indexdef from pg_indexes
where schemaname in ('public', 'private');

-- Storage: bucket visibility (section 5)
select id, public, file_size_limit, allowed_mime_types from storage.buckets;
```

## 11. Open questions

Found on 2026-09-01 and deliberately not touched. Changing the database is its own task
with its own migrations.

1. **A poll option cannot always be deleted.** `pool_responses.option_id` is ON DELETE
   SET NULL, and `pool_responses_pool_user_text_key` is UNIQUE on `(pool_id, user_id)
   WHERE option_id IS NULL`. On a poll with `allow_multiple = true`, one person's two
   answers both become `option_id NULL` when their options are deleted — and collide, so
   the delete fails with a unique violation. Never seen in production: `pools`,
   `pool_options` and `pool_responses` are all empty.
2. **A redundant unique index.** `pool_responses_pool_id_user_id_option_id_key` sits
   next to the two partial indexes that already cover it.
3. **`profiles` policies break the naming convention.** They are called
   `Users can read their own profile` and so on, where every other table uses
   `table_cmd_who`. (That `profiles` has no DELETE policy is deliberate — deletion goes
   through `delete_self()` and the cascade.)
4. ~~**`get_party_by_invite_code` is granted to PUBLIC as well as `anon`.**~~ Closed in
   step 12: granted to `anon` and `authenticated` only.
5. **`delete_self` runs with `search_path = ''`, every other function with
   `search_path = public`.** The empty one is the hardened form.

**Guest count on private parties (2026-12-03).** Migration `20261203155812`:
`get_rsvp_counts_by_status` answers party members and, in addition, everyone for whom
`private.may_see_guest_list` holds (every signed-in user on a private party), unless they blocked
the host. Before, a stranger saw `0 zugesagt` although the guest list was open to them. Public
parties are unchanged. This replaces "answer only party members" further up. Rollback:
`supabase/rollbacks/20261203155812_count_rsvps_for_whoever_sees_the_guest_list.sql`.

**Minimum age (2026-12-05).** Migration `20261205145539`: `events.min_age` (smallint, 16, 18
or 21, else NULL), information only, nothing is checked. `create_party` and `update_party` take
a last parameter `p_min_age` (DEFAULT NULL); in `update_party` NULL keeps the value and 0 clears
it. `get_party_detail` returns `min_age` as its last column. Rollback:
`supabase/rollbacks/20261205145539_add_a_minimum_age_to_a_party.sql`.
