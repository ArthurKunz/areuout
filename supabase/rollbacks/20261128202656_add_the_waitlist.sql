-- Rollback zu supabase/migrations/20261128202656_add_the_waitlist.sql. Wartende werden zu `vielleicht`
-- (die App kennt dann nur wieder drei Antworten).

drop trigger rsvps_promote_after_update on public.rsvps;
drop trigger rsvps_promote_after_delete on public.rsvps;
drop trigger rsvps_guard_waitlist on public.rsvps;
drop trigger events_promote_waitlist on public.events;
drop function private.promote_after_rsvp();
drop function private.promote_after_event_change();
drop function private.guard_waitlist();
drop function private.promote_waitlist(uuid);
drop function public.get_my_waitlist_position(uuid);
update public.rsvps set status = 'maybe' where status = 'waitlisted';
alter table public.rsvps drop constraint rsvps_status_check;
alter table public.rsvps add constraint rsvps_status_check
  check (status in ('going', 'maybe', 'not_going'));

drop function public.get_rsvp_counts_by_status(uuid);
create function public.get_rsvp_counts_by_status(p_event_id uuid)
 returns table(going_count integer, maybe_count integer, not_going_count integer)
 language sql
 security definer
 set search_path to 'public'
as $function$
  select
    count(*) filter (where r.status = 'going')::integer,
    count(*) filter (where r.status = 'maybe')::integer,
    count(*) filter (where r.status = 'not_going')::integer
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
    SELECT p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color, r.status
    FROM public.rsvps r
    JOIN public.profiles p ON p.id = r.user_id
    WHERE r.event_id = p_event_id
    UNION ALL
    SELECT p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color, 'host'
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
  ORDER BY CASE status WHEN 'host' THEN 0 WHEN 'going' THEN 1 WHEN 'maybe' THEN 2 ELSE 3 END, firstname;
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
      where r.event_id = new.id and r.status in ('going', 'maybe')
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
      where r.event_id = old.id and r.status in ('going', 'maybe')
    loop
      perform private.queue_push(v_guest, v_actor, old.id, 'Die Party wurde abgesagt');
    end loop;
  exception when others then
    raise warning 'cancel push not queued for %: %', old.id, sqlerrm;
  end;
  return old;
end;
$function$;

alter table public.rsvps drop column waitlisted_at;
