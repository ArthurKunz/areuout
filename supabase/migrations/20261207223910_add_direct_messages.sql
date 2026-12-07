-- Direktnachrichten (Direct Messages Plan, Arthur 2026-12-07).
--
-- 1:1 zwischen zwei Freunden. Gleiche Regeln wie im Party-Chat: 1 bis 500 Zeichen,
-- Reaktionen, eigene Nachrichten löschen, Melden, Wortfilter, Push, stummschalten.
--
--   dm_threads    ein Gespräch pro Paar (user_a < user_b).
--   dm_messages   eine Nachricht; Realtime für die beiden Personen.
--   dm_reactions  wer wie reagiert hat, nur der Server liest sie.
--   dm_state      pro Person und Gespräch: gelesen bis, stumm, letzte Mitteilung.
--
-- Schreiben nur unter Freunden. Nach dem Entfernen als Freund bleibt der Verlauf lesbar,
-- niemand kann mehr schreiben. Blockiert (egal wer wen): das Gespräch ist für beide weg.
-- Konto gelöscht: Gespräche und Nachrichten gehen mit.
--
-- get_inbox() liefert Direktnachrichten und Party-Chats in einer Liste (Chats-Tab).
--
-- Rollback: supabase/rollbacks/20261207223910_add_direct_messages.sql

-- Tabellen --------------------------------------------------------------------------------

create table public.dm_threads (
  id uuid primary key default gen_random_uuid(),
  user_a uuid not null references public.profiles (id) on delete cascade,
  user_b uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  last_message_at timestamptz,
  constraint dm_threads_ordered check (user_a < user_b),
  constraint dm_threads_pair unique (user_a, user_b)
);
create index dm_threads_user_b on public.dm_threads (user_b);

create table public.dm_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.dm_threads (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  body text not null,
  reaction_counts jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint dm_messages_body_length check (char_length(body) between 1 and 500),
  constraint dm_messages_body_trimmed check (body = btrim(body))
);
create index dm_messages_thread_created on public.dm_messages (thread_id, created_at desc);
create index dm_messages_sender on public.dm_messages (sender_id);

create table public.dm_reactions (
  message_id uuid not null references public.dm_messages (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  emoji text not null,
  created_at timestamptz not null default now(),
  primary key (message_id, user_id),
  constraint dm_reactions_emoji check (emoji in ('❤️', '👍', '👎', '😂', '‼️', '❓'))
);
create index dm_reactions_user on public.dm_reactions (user_id);

create table public.dm_state (
  thread_id uuid not null references public.dm_threads (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  last_read_at timestamptz,
  muted boolean not null default false,
  pushed_at timestamptz,
  primary key (thread_id, user_id)
);
create index dm_state_user on public.dm_state (user_id);

alter table public.dm_threads enable row level security;
alter table public.dm_messages enable row level security;
alter table public.dm_reactions enable row level security;
alter table public.dm_state enable row level security;

-- Lesbar nur für die beiden Personen (Realtime prüft das über diese Policies). Keine
-- Schreibrechte: alles läuft über die Funktionen.
create policy dm_threads_members_read on public.dm_threads
  for select to authenticated
  using ((select auth.uid()) in (user_a, user_b));

create policy dm_messages_members_read on public.dm_messages
  for select to authenticated
  using (
    exists (
      select 1 from public.dm_threads t
      where t.id = thread_id and (select auth.uid()) in (t.user_a, t.user_b))
    and not exists (
      select 1 from public.blocks b
      where b.blocker_id = (select auth.uid()) and b.blocked_id = sender_id)
  );

revoke all on public.dm_threads, public.dm_messages, public.dm_reactions, public.dm_state from anon, authenticated;
grant select on public.dm_threads, public.dm_messages to authenticated;

alter publication supabase_realtime add table public.dm_messages;

-- Helfer ----------------------------------------------------------------------------------

-- Die andere Person, wenn ich in dem Gespräch bin und keiner den anderen blockiert hat.
create function private.dm_partner(p_thread_id uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select case when t.user_a = (select auth.uid()) then t.user_b else t.user_a end
  from public.dm_threads t
  where t.id = p_thread_id
    and (select auth.uid()) in (t.user_a, t.user_b)
    and not private.is_blocked_between(t.user_a, t.user_b);
$$;

revoke all on function private.dm_partner(uuid) from public, anon, authenticated;

-- Funktionen ------------------------------------------------------------------------------

-- Das Gespräch mit einem Freund, wenn nötig neu angelegt.
create function public.open_dm(p_user_id uuid) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_a uuid := least(v_uid, p_user_id);
  v_b uuid := greatest(v_uid, p_user_id);
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;
  if p_user_id is null or p_user_id = v_uid
     or private.is_blocked_between(v_uid, p_user_id)
     or not private.are_friends(v_uid, p_user_id) then
    raise exception 'Du kannst nur Freunden schreiben.' using errcode = '42501';
  end if;

  insert into public.dm_threads (user_a, user_b) values (v_a, v_b)
  on conflict on constraint dm_threads_pair do nothing;
  select t.id into v_id from public.dm_threads t where t.user_a = v_a and t.user_b = v_b;
  return v_id;
end;
$$;

-- Kopf des Gesprächs: wer, ob ich schreiben kann, stumm.
create function public.get_dm_thread(p_thread_id uuid)
returns table (
  user_id uuid, firstname text, lastname text, avatar_url text, avatar_color text,
  can_send boolean, muted boolean
)
language sql stable security definer set search_path = '' as $$
  select p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color,
         private.are_friends((select auth.uid()), p.id),
         coalesce((select s.muted from public.dm_state s
                   where s.thread_id = p_thread_id and s.user_id = (select auth.uid())), false)
  from public.profiles p
  where p.id = private.dm_partner(p_thread_id);
$$;

create function public.get_dm_messages(p_thread_id uuid, p_before timestamptz default null, p_limit integer default 50)
returns table (
  id uuid, sender_id uuid, firstname text, lastname text, avatar_url text, avatar_color text,
  body text, reaction_counts jsonb, my_reaction text, created_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select m.id, m.sender_id, p.firstname, p.lastname, p.avatar_url, p.avatar_color,
         m.body, m.reaction_counts,
         (select r.emoji from public.dm_reactions r
           where r.message_id = m.id and r.user_id = (select auth.uid())),
         m.created_at
  from public.dm_messages m
  join public.profiles p on p.id = m.sender_id
  where m.thread_id = p_thread_id
    and private.dm_partner(p_thread_id) is not null
    and (p_before is null or m.created_at < p_before)
  order by m.created_at desc
  limit least(greatest(coalesce(p_limit, 50), 1), 100);
$$;

create function public.send_dm_message(p_thread_id uuid, p_body text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_partner uuid := private.dm_partner(p_thread_id);
  v_body text := btrim(coalesce(p_body, ''));
  v_id uuid;
begin
  if v_partner is null or not private.are_friends(v_uid, v_partner) then
    raise exception 'Du kannst nur Freunden schreiben.' using errcode = '42501';
  end if;
  if char_length(v_body) = 0 or char_length(v_body) > 500 then
    raise exception 'Eine Nachricht hat 1 bis 500 Zeichen.' using errcode = '22023';
  end if;
  if private.has_blocked_word(v_body) then
    raise exception 'Diese Nachricht enthält ein Wort, das im Chat nicht erlaubt ist.' using errcode = '22023';
  end if;

  insert into public.dm_messages (thread_id, sender_id, body)
  values (p_thread_id, v_uid, v_body)
  returning id into v_id;

  update public.dm_threads set last_message_at = now() where id = p_thread_id;

  insert into public.dm_state (thread_id, user_id, last_read_at)
  values (p_thread_id, v_uid, now())
  on conflict (thread_id, user_id) do update set last_read_at = excluded.last_read_at;

  return v_id;
end;
$$;

create function public.delete_dm_message(p_message_id uuid) returns void
language sql volatile security definer set search_path = '' as $$
  delete from public.dm_messages m
  where m.id = p_message_id and m.sender_id = (select auth.uid());
$$;

create function public.set_dm_reaction(p_message_id uuid, p_emoji text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_thread uuid;
begin
  select m.thread_id into v_thread from public.dm_messages m where m.id = p_message_id;
  if not found or private.dm_partner(v_thread) is null then
    raise exception 'Das können wir nicht mehr finden.' using errcode = 'P0002';
  end if;

  if p_emoji is null then
    delete from public.dm_reactions r where r.message_id = p_message_id and r.user_id = v_uid;
  else
    insert into public.dm_reactions (message_id, user_id, emoji)
    values (p_message_id, v_uid, p_emoji)
    on conflict (message_id, user_id) do update set emoji = excluded.emoji, created_at = now();
  end if;

  update public.dm_messages m
  set reaction_counts = coalesce((
    select jsonb_object_agg(c.emoji, c.n)
    from (select r.emoji, count(*) n from public.dm_reactions r
          where r.message_id = p_message_id group by r.emoji) c
  ), '{}'::jsonb)
  where m.id = p_message_id;
end;
$$;

create function public.mark_dm_read(p_thread_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if private.dm_partner(p_thread_id) is null then
    return;
  end if;
  insert into public.dm_state (thread_id, user_id, last_read_at)
  values (p_thread_id, (select auth.uid()), now())
  on conflict (thread_id, user_id) do update set last_read_at = excluded.last_read_at;
end;
$$;

create function public.set_dm_muted(p_thread_id uuid, p_muted boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if private.dm_partner(p_thread_id) is null then
    raise exception 'Das können wir nicht mehr finden.' using errcode = 'P0002';
  end if;
  insert into public.dm_state (thread_id, user_id, muted)
  values (p_thread_id, (select auth.uid()), coalesce(p_muted, false))
  on conflict (thread_id, user_id) do update set muted = excluded.muted;
end;
$$;

-- Chats-Tab: Direktnachrichten und Party-Chats mit mindestens einer Nachricht, neueste
-- zuerst. Party-Chats wie get_chat_summary: Host und jeder mit einer Antwort.
create function public.get_inbox()
returns table (
  kind text, id uuid, title text, user_id uuid, avatar_url text, avatar_color text,
  image_url text, last_firstname text, last_is_mine boolean, last_body text, last_at timestamptz,
  unread_count integer, muted boolean, can_send boolean
)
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

-- Push ------------------------------------------------------------------------------------

-- Wie im Party-Chat: höchstens eine Mitteilung, bis das Gespräch wieder geöffnet wurde,
-- keine bei stumm, keine über eine Blockierung hinweg (queue_user_push prüft das auch).
create function private.push_dm_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_recipient uuid;
  v_state public.dm_state;
begin
  begin
    select case when t.user_a = new.sender_id then t.user_b else t.user_a end into v_recipient
    from public.dm_threads t where t.id = new.thread_id;

    select * into v_state from public.dm_state s
    where s.thread_id = new.thread_id and s.user_id = v_recipient;

    if coalesce(v_state.muted, false) then
      return null;
    end if;
    if v_state.pushed_at is not null
       and (v_state.last_read_at is null or v_state.pushed_at > v_state.last_read_at) then
      return null;
    end if;

    perform private.queue_user_push(v_recipient, new.sender_id, 'Neue Nachricht',
      jsonb_build_object('open', 'dm', 'thread_id', new.thread_id));

    insert into public.dm_state (thread_id, user_id, pushed_at)
    values (new.thread_id, v_recipient, now())
    on conflict (thread_id, user_id) do update set pushed_at = excluded.pushed_at;
  exception when others then
    raise warning 'dm push not queued for %: %', new.thread_id, sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function private.push_dm_message() from public, anon, authenticated, service_role;

create trigger dm_messages_push
  after insert on public.dm_messages
  for each row execute function private.push_dm_message();

-- Melden ----------------------------------------------------------------------------------

alter table public.reports
  add column dm_message_id uuid references public.dm_messages (id) on delete set null;
create index reports_dm_message_id on public.reports (dm_message_id);

alter table public.reports drop constraint reports_kind_check;
alter table public.reports add constraint reports_kind_check
  check (kind = any (array['party', 'answer', 'user', 'message', 'dm']));
alter table public.reports drop constraint reports_event_only_for_content;
alter table public.reports add constraint reports_event_only_for_content
  check ((kind in ('user', 'dm')) = (event_id is null));
alter table public.reports drop constraint reports_message_text_only_for_messages;
alter table public.reports add constraint reports_message_text_only_for_messages
  check ((kind in ('message', 'dm')) = (message_text is not null));
alter table public.reports drop constraint reports_once_per_target;
alter table public.reports add constraint reports_once_per_target
  unique nulls not distinct (reporter_id, kind, reported_user_id, event_id, answer_text, message_id, dm_message_id);

create function public.report_dm_message(p_message_id uuid, p_reason text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_thread uuid;
  v_sender uuid;
  v_body text;
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;
  if p_reason is null or p_reason not in ('spam', 'harassment', 'inappropriate', 'other') then
    raise exception 'Diesen Grund gibt es nicht.' using errcode = '22023';
  end if;

  select m.thread_id, m.sender_id, m.body into v_thread, v_sender, v_body
  from public.dm_messages m where m.id = p_message_id;
  if not found or private.dm_partner(v_thread) is null then
    raise exception 'Das können wir nicht mehr finden.' using errcode = 'P0002';
  end if;
  if v_sender = v_uid then
    raise exception 'Du kannst dich nicht selbst melden.' using errcode = '22023';
  end if;

  insert into public.reports (reporter_id, reported_user_id, kind, reason, dm_message_id, message_text)
  values (v_uid, v_sender, 'dm', p_reason, p_message_id, v_body)
  on conflict on constraint reports_once_per_target do nothing;
end;
$$;

-- Rechte ----------------------------------------------------------------------------------

revoke all on function public.open_dm(uuid) from public, anon;
revoke all on function public.get_dm_thread(uuid) from public, anon;
revoke all on function public.get_dm_messages(uuid, timestamptz, integer) from public, anon;
revoke all on function public.send_dm_message(uuid, text) from public, anon;
revoke all on function public.delete_dm_message(uuid) from public, anon;
revoke all on function public.set_dm_reaction(uuid, text) from public, anon;
revoke all on function public.mark_dm_read(uuid) from public, anon;
revoke all on function public.set_dm_muted(uuid, boolean) from public, anon;
revoke all on function public.get_inbox() from public, anon;
revoke all on function public.report_dm_message(uuid, text) from public, anon;

grant execute on function public.open_dm(uuid) to authenticated, service_role;
grant execute on function public.get_dm_thread(uuid) to authenticated, service_role;
grant execute on function public.get_dm_messages(uuid, timestamptz, integer) to authenticated, service_role;
grant execute on function public.send_dm_message(uuid, text) to authenticated, service_role;
grant execute on function public.delete_dm_message(uuid) to authenticated, service_role;
grant execute on function public.set_dm_reaction(uuid, text) to authenticated, service_role;
grant execute on function public.mark_dm_read(uuid) to authenticated, service_role;
grant execute on function public.set_dm_muted(uuid, boolean) to authenticated, service_role;
grant execute on function public.get_inbox() to authenticated, service_role;
grant execute on function public.report_dm_message(uuid, text) to authenticated, service_role;
