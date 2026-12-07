-- Friends going (profile redesign, build step 8; Arthur 2026-12-08).
-- Which of my friends said `going` to a party, for party cards and the party detail.
--
-- Rules:
-- - Only accepted friends, only the status `going` (like the Attended counter).
-- - Public parties: for everyone (decided 2026-12-07: friends see each other's attendance
--   at public parties; already in the privacy policy).
-- - Private parties: only for people who already belong to the party (host or an answer),
--   so a private guest list never leaks to someone outside it.
-- - The host is not listed (they host, they do not "go").
-- - Blocked people in either direction are left out.
-- - At most 100 parties per call.

create or replace function public.get_friends_going(p_event_ids uuid[])
returns table (
  event_id uuid,
  user_id uuid,
  firstname text,
  lastname text,
  avatar_url text,
  avatar_color text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;
  if coalesce(array_length(p_event_ids, 1), 0) > 100 then
    raise exception 'Zu viele Partys.' using errcode = '22023';
  end if;

  return query
  with friends as (
    select case when f.requester_id = v_uid then f.addressee_id else f.requester_id end as id
    from public.friendships f
    where f.status = 'accepted'
      and (f.requester_id = v_uid or f.addressee_id = v_uid)
  )
  select r.event_id, p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color
  from public.rsvps r
  join friends fr on fr.id = r.user_id
  join public.events e on e.id = r.event_id
  join public.profiles p on p.id = r.user_id
  where r.event_id = any(p_event_ids)
    and r.status = 'going'
    and r.user_id <> e.host_id
    and (e.is_public or public.is_party_member(e.id))
    and not private.is_blocked_between(v_uid, r.user_id)
    and not private.is_blocked_between(v_uid, e.host_id)
  order by r.event_id, p.firstname, p.lastname;
end;
$$;

revoke all on function public.get_friends_going(uuid[]) from public, anon;
grant execute on function public.get_friends_going(uuid[]) to authenticated, service_role;
