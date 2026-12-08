-- „Chat löschen" im Drei-Punkte-Menü eines Chats (Arthur, 2026-12-08). Löscht keine
-- Nachricht: der Chat verschwindet nur aus meinem Posteingang.
--
-- Party-Chat: bleibt weg und schickt keine Mitteilungen mehr, bis ich ihn über die Party
-- wieder öffne (mark_chat_read holt ihn zurück).
-- Direktnachricht: bleibt weg, bis eine neue Nachricht kommt oder ich sie wieder öffne.
--
-- Rollback: supabase/rollbacks/20261208183520_hide_chats_from_inbox.sql

alter table public.chat_state add column hidden_at timestamptz;
alter table public.dm_state add column hidden_at timestamptz;

create function public.hide_chat(p_event_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not private.may_use_chat(p_event_id) then
    raise exception 'Das können wir nicht mehr finden.' using errcode = 'P0002';
  end if;
  insert into public.chat_state (event_id, user_id, last_read_at, hidden_at)
  values (p_event_id, (select auth.uid()), now(), now())
  on conflict (event_id, user_id) do update
    set last_read_at = excluded.last_read_at, hidden_at = excluded.hidden_at;
end;
$$;

create function public.hide_dm(p_thread_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if private.dm_partner(p_thread_id) is null then
    raise exception 'Das können wir nicht mehr finden.' using errcode = 'P0002';
  end if;
  insert into public.dm_state (thread_id, user_id, last_read_at, hidden_at)
  values (p_thread_id, (select auth.uid()), now(), now())
  on conflict (thread_id, user_id) do update
    set last_read_at = excluded.last_read_at, hidden_at = excluded.hidden_at;
end;
$$;

revoke all on function public.hide_chat(uuid) from public, anon;
revoke all on function public.hide_dm(uuid) from public, anon;
grant execute on function public.hide_chat(uuid) to authenticated, service_role;
grant execute on function public.hide_dm(uuid) to authenticated, service_role;

-- Wer einen Chat öffnet, hat ihn wieder.
create or replace function public.mark_chat_read(p_event_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.may_use_chat(p_event_id) then
    return;
  end if;
  insert into public.chat_state (event_id, user_id, last_read_at)
  values (p_event_id, (select auth.uid()), now())
  on conflict (event_id, user_id) do update set last_read_at = excluded.last_read_at, hidden_at = null;
end;
$$;

create or replace function public.mark_dm_read(p_thread_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if private.dm_partner(p_thread_id) is null then
    return;
  end if;
  insert into public.dm_state (thread_id, user_id, last_read_at)
  values (p_thread_id, (select auth.uid()), now())
  on conflict (thread_id, user_id) do update set last_read_at = excluded.last_read_at, hidden_at = null;
end;
$$;

-- Posteingang ohne gelöschte Chats.
create or replace function public.get_inbox()
returns table(kind text, id uuid, title text, user_id uuid, avatar_url text, avatar_color text, image_url text, last_firstname text, last_is_mine boolean, last_body text, last_at timestamptz, unread_count integer, muted boolean, can_send boolean)
language sql stable security definer set search_path = '' as $$
  with me as (select (select auth.uid()) as uid),
  dms as (
    select 'dm'::text as kind, t.id,
           concat_ws(' ', p.firstname, p.lastname) as title,
           p.id as user_id, p.avatar_url, p.avatar_color, null::text as image_url,
           lm.sender_id, lm.body, lm.created_at,
           (select count(*)::integer from public.dm_messages m
             where m.thread_id = t.id and m.sender_id <> me.uid
               and (s.last_read_at is null or m.created_at > s.last_read_at)) as unread_count,
           coalesce(s.muted, false) as muted,
           private.are_friends(me.uid, p.id) as can_send
    from me
    join public.dm_threads t on me.uid in (t.user_a, t.user_b)
    join public.profiles p on p.id = case when t.user_a = me.uid then t.user_b else t.user_a end
    left join public.dm_state s on s.thread_id = t.id and s.user_id = me.uid
    join lateral (
      select m.sender_id, m.body, m.created_at from public.dm_messages m
      where m.thread_id = t.id order by m.created_at desc limit 1
    ) lm on true
    where not private.is_blocked_between(me.uid, p.id)
      and (s.hidden_at is null or lm.created_at > s.hidden_at)
  ),
  parties as (
    select 'party'::text as kind, e.id, e.title,
           null::uuid as user_id, null::text as avatar_url, null::text as avatar_color,
           e.background_url as image_url,
           lm.sender_id, lm.body, lm.created_at,
           (select count(*)::integer from public.chat_messages m
             where m.event_id = e.id and m.sender_id <> me.uid
               and not private.has_blocked(me.uid, m.sender_id)
               and (s.last_read_at is null or m.created_at > s.last_read_at)) as unread_count,
           coalesce(s.muted, false) as muted,
           true as can_send
    from me
    join public.events e on not private.is_agent_event(e.id)
      and (e.host_id = me.uid
           or exists (select 1 from public.rsvps r where r.event_id = e.id and r.user_id = me.uid))
    left join public.chat_state s on s.event_id = e.id and s.user_id = me.uid
    join lateral (
      select m.sender_id, m.body, m.created_at from public.chat_messages m
      where m.event_id = e.id and not private.has_blocked(me.uid, m.sender_id)
      order by m.created_at desc limit 1
    ) lm on true
    where s.hidden_at is null
  ),
  merged as (select * from dms union all select * from parties)
  select x.kind, x.id, x.title, x.user_id, x.avatar_url, x.avatar_color, x.image_url,
         p.firstname, x.sender_id = (select uid from me), x.body, x.created_at,
         x.unread_count, x.muted, x.can_send
  from merged x
  join public.profiles p on p.id = x.sender_id
  order by x.created_at desc
  limit 200;
$$;

-- Ein gelöschter Party-Chat schickt keine Mitteilungen mehr.
create or replace function private.push_chat_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_recipient uuid;
begin
  begin
    for v_recipient in
      select u.user_id
      from (
        select e.host_id as user_id from public.events e where e.id = new.event_id
        union
        select r.user_id from public.rsvps r
        where r.event_id = new.event_id and r.status in ('going', 'maybe', 'waitlisted')
      ) u
      left join public.chat_state s on s.event_id = new.event_id and s.user_id = u.user_id
      where u.user_id <> new.sender_id
        and not coalesce(s.muted, false)
        and s.hidden_at is null
        and not private.is_blocked_between(u.user_id, new.sender_id)
        and (s.pushed_at is null or (s.last_read_at is not null and s.pushed_at <= s.last_read_at))
    loop
      perform private.queue_push(v_recipient, new.sender_id, new.event_id, 'Neue Nachricht im Chat', 'chat');
      insert into public.chat_state (event_id, user_id, pushed_at)
      values (new.event_id, v_recipient, now())
      on conflict (event_id, user_id) do update set pushed_at = excluded.pushed_at;
    end loop;
  exception when others then
    raise warning 'chat push not queued for %: %', new.event_id, sqlerrm;
  end;
  return null;
end;
$$;
