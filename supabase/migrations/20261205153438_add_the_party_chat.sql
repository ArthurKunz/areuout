-- Chat einer Party, Schritt 1: Datenbank (Chat Plan, Arthur 2026-12-03 und 2026-12-05).
--
-- Wer darf: der Host und jeder mit einer Antwort auf die Party (jeder Status, auch
-- abgesagt und Warteliste). Nicht bei Events des Party-Agents. Fremde und Anfragende nicht.
--
--   chat_messages   eine Nachricht: 1 bis 500 Zeichen Text, ohne Leerraum vorn und hinten.
--                   reaction_counts zählt die Reaktionen je Emoji, ohne Namen.
--   chat_reactions  wer wie reagiert hat, eine Reaktion pro Person und Nachricht. Nur der
--                   Server liest sie; die App sieht Zahlen und die eigene Reaktion.
--   chat_state      pro Person und Party: bis wann gelesen, stummgeschaltet ja/nein.
--
-- Lesen: Mitglieder lesen chat_messages direkt (für die Live-Updates über Realtime),
-- ohne Nachrichten von Leuten, die sie selbst blockiert haben. Schreiben nur über die
-- Funktionen unten. Party gelöscht oder Konto gelöscht: Nachrichten gehen mit.
--
-- Später, eigene Migrationen: Push (Schritt 3), Melden und Wortfilter (Schritt 4).
-- Rollback: supabase/rollbacks/20261205153438_add_the_party_chat.sql

-- Zugang ----------------------------------------------------------------------------------

create function private.may_use_chat(p_event_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.events e
    where e.id = p_event_id
      and not private.is_agent_event(e.id)
      and (
        e.host_id = (select auth.uid())
        or exists (
          select 1 from public.rsvps r
          where r.event_id = e.id and r.user_id = (select auth.uid()))
      )
  );
$$;

-- Tabellen --------------------------------------------------------------------------------

create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  body text not null,
  reaction_counts jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint chat_messages_body_length check (char_length(body) between 1 and 500),
  constraint chat_messages_body_trimmed check (body = btrim(body))
);
create index chat_messages_event_created on public.chat_messages (event_id, created_at desc);
create index chat_messages_sender on public.chat_messages (sender_id);

create table public.chat_reactions (
  message_id uuid not null references public.chat_messages (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  emoji text not null,
  created_at timestamptz not null default now(),
  primary key (message_id, user_id),
  -- Die sechs Reaktionen von Apples Nachrichten-App.
  constraint chat_reactions_emoji check (emoji in ('❤️', '👍', '👎', '😂', '‼️', '❓'))
);
create index chat_reactions_user on public.chat_reactions (user_id);

create table public.chat_state (
  event_id uuid not null references public.events (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  last_read_at timestamptz,
  muted boolean not null default false,
  primary key (event_id, user_id)
);
create index chat_state_user on public.chat_state (user_id);

alter table public.chat_messages enable row level security;
alter table public.chat_reactions enable row level security;
alter table public.chat_state enable row level security;

-- Nur chat_messages ist lesbar, und nur für Mitglieder. Keine Schreibrechte: alles läuft
-- über die Funktionen. chat_reactions und chat_state haben keine Policy, also kein Zugriff.
-- authenticated darf nichts im Schema private aufrufen, darum hier is_party_member und
-- die eigenen Blockierungen direkt (blocks_select_own). Agent-Events haben keine
-- Nachrichten, weil send_chat_message sie abweist.
create policy chat_messages_members_read on public.chat_messages
  for select to authenticated
  using (
    public.is_party_member(event_id)
    and not exists (
      select 1 from public.blocks b
      where b.blocker_id = (select auth.uid()) and b.blocked_id = sender_id)
  );

revoke all on public.chat_messages, public.chat_reactions, public.chat_state from anon, authenticated;
grant select on public.chat_messages to authenticated;

-- Live-Updates: neue, geänderte (Reaktionen) und gelöschte Nachrichten.
alter publication supabase_realtime add table public.chat_messages;

-- Funktionen ------------------------------------------------------------------------------

-- Nachrichten, neueste zuerst, seitenweise über p_before. Nachname wie in der Gästeliste:
-- bei öffentlichen Partys nur der erste Buchstabe, außer für den Host.
create function public.get_chat_messages(p_event_id uuid, p_before timestamptz default null, p_limit integer default 50)
returns table (
  id uuid, sender_id uuid, firstname text, lastname text, avatar_url text, avatar_color text,
  body text, reaction_counts jsonb, my_reaction text, created_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select m.id, m.sender_id, p.firstname,
         private.visible_lastname(p.lastname, private.may_see_guest_list(p_event_id)),
         p.avatar_url, p.avatar_color, m.body, m.reaction_counts,
         (select r.emoji from public.chat_reactions r
           where r.message_id = m.id and r.user_id = (select auth.uid())),
         m.created_at
  from public.chat_messages m
  join public.profiles p on p.id = m.sender_id
  where m.event_id = p_event_id
    and private.may_use_chat(p_event_id)
    and not private.has_blocked((select auth.uid()), m.sender_id)
    and (p_before is null or m.created_at < p_before)
  order by m.created_at desc
  limit least(greatest(coalesce(p_limit, 50), 1), 100);
$$;

-- Für die Chat-Karte im Party-Detail: darf ich, letzte Nachricht, ungelesen, stumm.
create function public.get_chat_summary(p_event_id uuid)
returns table (
  can_chat boolean, last_firstname text, last_body text, last_at timestamptz,
  unread_count integer, muted boolean
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_read timestamptz;
  v_muted boolean;
begin
  if not private.may_use_chat(p_event_id) then
    return query select false, null::text, null::text, null::timestamptz, 0, false;
    return;
  end if;

  select s.last_read_at, s.muted into v_read, v_muted
  from public.chat_state s where s.event_id = p_event_id and s.user_id = v_uid;

  return query
  select true, lm.firstname, lm.body, lm.created_at,
         (select count(*)::integer from public.chat_messages m
           where m.event_id = p_event_id
             and m.sender_id <> v_uid
             and not private.has_blocked(v_uid, m.sender_id)
             and (v_read is null or m.created_at > v_read)),
         coalesce(v_muted, false)
  from (select 1) one
  left join lateral (
    select p.firstname, m.body, m.created_at
    from public.chat_messages m
    join public.profiles p on p.id = m.sender_id
    where m.event_id = p_event_id and not private.has_blocked(v_uid, m.sender_id)
    order by m.created_at desc limit 1
  ) lm on true;
end;
$$;

create function public.send_chat_message(p_event_id uuid, p_body text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_body text := btrim(coalesce(p_body, ''));
  v_id uuid;
begin
  if not private.may_use_chat(p_event_id) then
    raise exception 'Du kannst in diesem Chat nicht schreiben.' using errcode = '42501';
  end if;
  if char_length(v_body) = 0 or char_length(v_body) > 500 then
    raise exception 'Eine Nachricht hat 1 bis 500 Zeichen.' using errcode = '22023';
  end if;

  insert into public.chat_messages (event_id, sender_id, body)
  values (p_event_id, (select auth.uid()), v_body)
  returning id into v_id;

  -- Was man selbst schreibt, ist gelesen.
  insert into public.chat_state (event_id, user_id, last_read_at)
  values (p_event_id, (select auth.uid()), now())
  on conflict (event_id, user_id) do update set last_read_at = excluded.last_read_at;

  return v_id;
end;
$$;

-- Nur die eigene Nachricht. Gibt es sie nicht (mehr), passiert nichts.
create function public.delete_chat_message(p_message_id uuid) returns void
language sql volatile security definer set search_path = '' as $$
  delete from public.chat_messages m
  where m.id = p_message_id and m.sender_id = (select auth.uid());
$$;

-- Eine Reaktion setzen, ändern oder mit NULL entfernen. Danach die Zahlen neu zählen.
create function public.set_chat_reaction(p_message_id uuid, p_emoji text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_event uuid;
  v_sender uuid;
begin
  select m.event_id, m.sender_id into v_event, v_sender
  from public.chat_messages m where m.id = p_message_id;
  if not found or not private.may_use_chat(v_event) or private.has_blocked(v_uid, v_sender) then
    raise exception 'Das können wir nicht mehr finden.' using errcode = 'P0002';
  end if;

  if p_emoji is null then
    delete from public.chat_reactions r where r.message_id = p_message_id and r.user_id = v_uid;
  else
    insert into public.chat_reactions (message_id, user_id, emoji)
    values (p_message_id, v_uid, p_emoji)
    on conflict (message_id, user_id) do update set emoji = excluded.emoji, created_at = now();
  end if;

  update public.chat_messages m
  set reaction_counts = coalesce((
    select jsonb_object_agg(c.emoji, c.n)
    from (select r.emoji, count(*) n from public.chat_reactions r
          where r.message_id = p_message_id group by r.emoji) c
  ), '{}'::jsonb)
  where m.id = p_message_id;
end;
$$;

create function public.mark_chat_read(p_event_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not private.may_use_chat(p_event_id) then
    return;
  end if;
  insert into public.chat_state (event_id, user_id, last_read_at)
  values (p_event_id, (select auth.uid()), now())
  on conflict (event_id, user_id) do update set last_read_at = excluded.last_read_at;
end;
$$;

create function public.set_chat_muted(p_event_id uuid, p_muted boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not private.may_use_chat(p_event_id) then
    raise exception 'Du kannst in diesem Chat nicht schreiben.' using errcode = '42501';
  end if;
  insert into public.chat_state (event_id, user_id, muted)
  values (p_event_id, (select auth.uid()), coalesce(p_muted, false))
  on conflict (event_id, user_id) do update set muted = excluded.muted;
end;
$$;

-- Rechte wie bei den anderen Party-Funktionen: authenticated und service_role.
-- Nur für die Funktionen hier (die als Besitzer laufen), nicht für die App.
revoke all on function private.may_use_chat(uuid) from public, anon, authenticated;

revoke all on function public.get_chat_messages(uuid, timestamptz, integer) from public, anon;
revoke all on function public.get_chat_summary(uuid) from public, anon;
revoke all on function public.send_chat_message(uuid, text) from public, anon;
revoke all on function public.delete_chat_message(uuid) from public, anon;
revoke all on function public.set_chat_reaction(uuid, text) from public, anon;
revoke all on function public.mark_chat_read(uuid) from public, anon;
revoke all on function public.set_chat_muted(uuid, boolean) from public, anon;
grant execute on function public.get_chat_messages(uuid, timestamptz, integer) to authenticated, service_role;
grant execute on function public.get_chat_summary(uuid) to authenticated, service_role;
grant execute on function public.send_chat_message(uuid, text) to authenticated, service_role;
grant execute on function public.delete_chat_message(uuid) to authenticated, service_role;
grant execute on function public.set_chat_reaction(uuid, text) to authenticated, service_role;
grant execute on function public.mark_chat_read(uuid) to authenticated, service_role;
grant execute on function public.set_chat_muted(uuid, boolean) to authenticated, service_role;
