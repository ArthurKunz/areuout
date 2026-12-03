-- Warteliste statt hartem Stopp (Spec 2026-09-18, Entscheidungen Arthur 2026-11-28, Vault
-- `Warteliste Plan`): bei voller Party anstellen, automatisch nachrücken bis zum Beginn,
-- mit Push. Beitrittsanfragen bleiben wie sie sind.
--
-- Rollback: supabase/rollbacks/20261128202656_add_the_waitlist.sql

-- 1. Der vierte Status und der Zeitpunkt, nach dem die Schlange geordnet ist
--    (responded_at wird beim Ändern einer Antwort nicht neu gesetzt).
alter table public.rsvps add column waitlisted_at timestamptz;
alter table public.rsvps drop constraint rsvps_status_check;
alter table public.rsvps add constraint rsvps_status_check
  check (status in ('going', 'maybe', 'not_going', 'waitlisted'));

-- 2. Auf die Warteliste nur bei voller Party und nur vor Beginn. waitlisted_at setzt
--    allein dieser Trigger; dieselbe Antwort noch einmal behält den Platz.
create function private.guard_waitlist()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_max integer;
  v_starts timestamptz;
begin
  if new.status <> 'waitlisted' then
    new.waitlisted_at := null;
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'waitlisted' then
    new.waitlisted_at := old.waitlisted_at;
    return new;
  end if;

  -- Dieselbe Sperre wie rsvps_enforce_capacity.
  perform pg_advisory_xact_lock(hashtext(new.event_id::text));
  select e.max_guests, e.event_date into v_max, v_starts
  from public.events e where e.id = new.event_id;

  if v_starts <= now() then
    raise exception 'Die Warteliste ist geschlossen, die Party hat schon angefangen.' using errcode = 'P0001';
  end if;
  if v_max is null or (
    select count(*) from public.rsvps r
    where r.event_id = new.event_id and r.status = 'going' and r.user_id <> new.user_id
  ) < v_max then
    raise exception 'Es ist noch ein Platz frei.' using errcode = 'P0001';
  end if;

  new.waitlisted_at := clock_timestamp();
  return new;
end;
$function$;
revoke all on function private.guard_waitlist() from public, anon, authenticated;
create trigger rsvps_guard_waitlist before insert or update on public.rsvps
  for each row execute function private.guard_waitlist();

-- 3. Nachrücken: die am längsten Wartenden, bis die Party voll ist, nur vor Beginn.
create function private.promote_waitlist(p_event_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_host uuid;
  v_max integer;
  v_starts timestamptz;
  v_next uuid;
begin
  perform pg_advisory_xact_lock(hashtext(p_event_id::text));
  select e.host_id, e.max_guests, e.event_date into v_host, v_max, v_starts
  from public.events e where e.id = p_event_id;
  -- Nicht gefunden: die Party wird gerade gelöscht.
  if not found or v_starts <= now() or not public.rsvp_is_open(p_event_id) then
    return;
  end if;

  loop
    exit when v_max is not null and (
      select count(*) from public.rsvps r where r.event_id = p_event_id and r.status = 'going'
    ) >= v_max;

    select r.user_id into v_next
    from public.rsvps r
    where r.event_id = p_event_id and r.status = 'waitlisted'
    order by r.waitlisted_at, r.user_id
    limit 1
    for update;
    exit when not found;

    update public.rsvps set status = 'going' where event_id = p_event_id and user_id = v_next;

    begin
      perform private.queue_push(v_next, v_host, p_event_id, 'Du bist dabei – ein Platz ist frei geworden');
    exception when others then
      raise warning 'waitlist push not queued for %: %', p_event_id, sqlerrm;
    end;
  end loop;
end;
$function$;
revoke all on function private.promote_waitlist(uuid) from public, anon, authenticated;

create function private.promote_after_rsvp()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform private.promote_waitlist(old.event_id);
  return null;
end;
$function$;
revoke all on function private.promote_after_rsvp() from public, anon, authenticated;
create trigger rsvps_promote_after_update after update of status on public.rsvps
  for each row when (old.status = 'going' and new.status <> 'going')
  execute function private.promote_after_rsvp();
create trigger rsvps_promote_after_delete after delete on public.rsvps
  for each row when (old.status = 'going')
  execute function private.promote_after_rsvp();

create function private.promote_after_event_change()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform private.promote_waitlist(new.id);
  return null;
end;
$function$;
revoke all on function private.promote_after_event_change() from public, anon, authenticated;
create trigger events_promote_waitlist after update of max_guests, event_date on public.events
  for each row when (old.max_guests is distinct from new.max_guests or old.event_date is distinct from new.event_date)
  execute function private.promote_after_event_change();

-- 4. Die eigene Position (ein Gast darf nur die eigene Zeile lesen).
create function public.get_my_waitlist_position(p_event_id uuid)
 returns integer
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select (
    select count(*)::integer from public.rsvps r
    where r.event_id = mine.event_id and r.status = 'waitlisted'
      and (r.waitlisted_at, r.user_id) <= (mine.waitlisted_at, mine.user_id)
  )
  from public.rsvps mine
  where mine.event_id = p_event_id and mine.user_id = (select auth.uid()) and mine.status = 'waitlisted';
$function$;
revoke all on function public.get_my_waitlist_position(uuid) from public, anon;
grant execute on function public.get_my_waitlist_position(uuid) to authenticated, service_role;

-- 5. Zähler, Gästeliste und die Pushes bei Änderung/Absage kennen die Wartenden.
drop function public.get_rsvp_counts_by_status(uuid);
create function public.get_rsvp_counts_by_status(p_event_id uuid)
 returns table(going_count integer, maybe_count integer, not_going_count integer, waitlist_count integer)
 language sql
 security definer
 set search_path to 'public'
as $function$
  select
    count(*) filter (where r.status = 'going')::integer,
    count(*) filter (where r.status = 'maybe')::integer,
    count(*) filter (where r.status = 'not_going')::integer,
    count(*) filter (where r.status = 'waitlisted')::integer
  from rsvps r
  where r.event_id = p_event_id
    and is_party_member(p_event_id);
$function$;
revoke all on function public.get_rsvp_counts_by_status(uuid) from public, anon;
grant execute on function public.get_rsvp_counts_by_status(uuid) to authenticated, service_role;

create or replace function public.get_party_guest_list(p_event_id uuid)
 returns table(user_id uuid, firstname text, lastname text, avatar_url text, avatar_color text, status text)
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  WITH rows AS (
    SELECT p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color, r.status, r.waitlisted_at
    FROM public.rsvps r
    JOIN public.profiles p ON p.id = r.user_id
    WHERE r.event_id = p_event_id
    UNION ALL
    SELECT p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color, 'host', null::timestamptz
    FROM public.events e
    JOIN public.profiles p ON p.id = e.host_id
    WHERE e.id = p_event_id
      AND NOT EXISTS (SELECT 1 FROM public.rsvps r WHERE r.event_id = p_event_id AND r.user_id = e.host_id)
  )
  SELECT rows.id, rows.firstname, rows.lastname, rows.avatar_url, rows.avatar_color, rows.status
  FROM rows
  WHERE NOT private.has_blocked((SELECT auth.uid()), rows.id)
    AND NOT EXISTS (SELECT 1 FROM public.events e WHERE e.id = p_event_id AND private.has_blocked((SELECT auth.uid()), e.host_id))
    AND NOT private.is_agent_event(p_event_id)
    and private.may_see_guest_list(p_event_id)
  ORDER BY CASE status WHEN 'host' THEN 0 WHEN 'going' THEN 1 WHEN 'maybe' THEN 2 WHEN 'not_going' THEN 3 ELSE 4 END, rows.waitlisted_at, firstname;
$function$;

create or replace function private.push_party_changes()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_parts text[];
  v_guest uuid;
  v_actor uuid := coalesce((select auth.uid()), new.host_id);
begin
  begin
    v_parts := array_remove(array[
      case when (old.event_date at time zone 'Europe/Berlin')::date
             <> (new.event_date at time zone 'Europe/Berlin')::date then 'Datum' end,
      case when (old.event_date at time zone 'Europe/Berlin')::time
             <> (new.event_date at time zone 'Europe/Berlin')::time
             or old.is_all_day is distinct from new.is_all_day then 'Uhrzeit' end,
      case when old.ends_at is distinct from new.ends_at then 'Ende' end,
      case when old.location is distinct from new.location
             or old.lat is distinct from new.lat
             or old.lng is distinct from new.lng then 'Ort' end
    ], null);

    if cardinality(v_parts) = 0 then
      return null;
    end if;

    for v_guest in
      select r.user_id from public.rsvps r
      where r.event_id = new.id and r.status in ('going', 'maybe', 'waitlisted')
    loop
      perform private.queue_push(v_guest, v_actor, new.id, 'Geändert: ' || array_to_string(v_parts, ', '));
    end loop;
  exception when others then
    raise warning 'change push not queued for %: %', new.id, sqlerrm;
  end;
  return null;
end;
$function$;

create or replace function private.push_party_cancelled()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_guest uuid;
  v_actor uuid := coalesce((select auth.uid()), old.host_id);
begin
  begin
    for v_guest in
      select r.user_id from public.rsvps r
      where r.event_id = old.id and r.status in ('going', 'maybe', 'waitlisted')
    loop
      perform private.queue_push(v_guest, v_actor, old.id, 'Die Party wurde abgesagt');
    end loop;
  exception when others then
    raise warning 'cancel push not queued for %: %', old.id, sqlerrm;
  end;
  return old;
end;
$function$;
