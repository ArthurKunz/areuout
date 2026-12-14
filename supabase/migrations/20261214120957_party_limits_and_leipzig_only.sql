-- Security fixes after Ares' check (2026-12-13).
--
-- 1. Parties only in the Leipzig area. The address search prefers Leipzig, but the server
--    never checked it (a public party in Moscow and a private one in Berlin got in).
-- 2. A limit for creating parties: at most 5 new ones per day and 10 active ones per person.
-- 3. No more direct inserts into `events`: only `create_party` (validates title, image,
--    lengths). Direct updates only for `invite_code` (the app resets the invite link with a
--    plain update); everything else goes through `update_party`.
--
-- The party agent and admins are exempt from the limits; the agent writes with the
-- service role (no auth.uid()), which also bypasses the grants below.

-- 1 + 2: one trigger for every way into the table.
create or replace function private.guard_party_write()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  -- Service role (party agent) and admins: no limits.
  if v_uid is null or private.is_admin() then
    return new;
  end if;

  -- Leipzig and surroundings (about 40 km around the city, Halle included).
  if new.lat is not null and new.lng is not null
     and (new.lat not between 51.0 and 51.7 or new.lng not between 11.8 and 12.9) then
    raise exception 'Partys gehen nur in Leipzig und Umgebung.' using errcode = 'check_violation';
  end if;

  if tg_op = 'INSERT' then
    -- One lock per host, so parallel inserts cannot slip past the limits.
    perform pg_advisory_xact_lock(hashtext('create_party:' || new.host_id::text));

    if (
      select count(*) from public.events e
      where e.host_id = new.host_id and e.created_at > now() - interval '1 day'
    ) >= 5 then
      raise exception 'Du kannst höchstens 5 Partys pro Tag erstellen.' using errcode = 'check_violation';
    end if;

    if (
      select count(*) from public.events e
      where e.host_id = new.host_id
        and private.party_visible_until(e.event_date, e.ends_at) > now()
    ) >= 10 then
      raise exception 'Du hast schon 10 kommende Partys. Warte, bis eine vorbei ist.' using errcode = 'check_violation';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists events_guard_write on public.events;
create trigger events_guard_write
  before insert or update of lat, lng on public.events
  for each row execute function private.guard_party_write();

-- 3: create_party now writes as the owner, so direct inserts can be closed.
--    It already takes the host from auth.uid() and refuses anonymous calls.
alter function public.create_party(
  uuid, text, boolean, timestamptz, timestamptz, text, double precision, double precision,
  text, text, text, text, text, integer, jsonb, jsonb, numeric, text, text, text, text,
  boolean, text, integer
) security definer;

revoke insert, update, truncate, trigger, references on public.events from anon, authenticated;
grant update (invite_code) on public.events to authenticated;
-- DELETE stays (events_delete_host: only the host); SELECT is unchanged.
