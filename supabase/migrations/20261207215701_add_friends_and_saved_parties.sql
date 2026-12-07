-- Profil-Redesign (Arthur 2026-12-07): Freunde, gemerkte Partys, fremde Profile, Personensuche.
--
-- Freunde: eine Anfrage (`Folgen`), die die andere Person annimmt oder ablehnt. Eine Zeile pro
-- Paar in public.friendships, status pending oder accepted. Schreiben nur über die Funktionen.
-- remove_friendship deckt Zurückziehen, Ablehnen und Entfernen ab.
--
-- Sichtbarkeit (Arthur 2026-12-07):
-- - Name, Bild und die drei Zähler (Friends, Attended, Hosted) sieht jeder Eingeloggte.
-- - Die kommenden Partys, die jemand hostet, sieht jeder (sie stehen ohnehin auf Explore).
-- - Die Listen hinter den Zählern (Freunde, alle besuchten, alle gehosteten Partys) sehen
--   nur die Person selbst und ihre Freunde. Freunde sehen damit auch, dass man zu einer
--   öffentlichen Party geht, obwohl deren Gästeliste sonst nur der Host sieht. Bewusst so.
-- - Wer blockiert hat oder blockiert wurde, sieht kein Profil, keine Liste, keinen Suchtreffer.
--   block_user löscht dazu die Freundschaft und offene Anfragen.
--
-- Gemerkt: public.saved_parties, eigene Zeilen über RLS, gelesen über get_saved_parties mit
-- demselben Filter wie get_explore_parties.
--
-- Rollback: supabase/rollbacks/20261207215701_add_friends_and_saved_parties.sql

-- Gemerkte Partys -------------------------------------------------------------------------

create table public.saved_parties (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  event_id uuid not null references public.events (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, event_id)
);
create index saved_parties_event_id on public.saved_parties (event_id);

alter table public.saved_parties enable row level security;
revoke all on public.saved_parties from anon, authenticated;
grant select, insert, delete on public.saved_parties to authenticated;

create policy saved_parties_select_own on public.saved_parties
  for select to authenticated using (user_id = (select auth.uid()));
create policy saved_parties_insert_own on public.saved_parties
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy saved_parties_delete_own on public.saved_parties
  for delete to authenticated using (user_id = (select auth.uid()));

-- Freunde ---------------------------------------------------------------------------------

create table public.friendships (
  requester_id uuid not null references public.profiles (id) on delete cascade,
  addressee_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  primary key (requester_id, addressee_id),
  constraint friendships_not_self check (requester_id <> addressee_id),
  constraint friendships_accepted_at check ((status = 'accepted') = (accepted_at is not null))
);
-- Eine Zeile pro Paar, egal wer gefragt hat.
create unique index friendships_one_per_pair
  on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));
create index friendships_addressee on public.friendships (addressee_id);

alter table public.friendships enable row level security;
revoke all on public.friendships from anon, authenticated;
grant select on public.friendships to authenticated;
create policy friendships_select_own on public.friendships
  for select to authenticated
  using (requester_id = (select auth.uid()) or addressee_id = (select auth.uid()));

create function private.are_friends(p_a uuid, p_b uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester_id = p_a and f.addressee_id = p_b)
        or (f.requester_id = p_b and f.addressee_id = p_a))
  );
$$;

-- Aus Sicht von p_viewer: self, friends, outgoing (angefragt), incoming (fragt mich), none.
create function private.friendship_state(p_viewer uuid, p_other uuid) returns text
language sql stable set search_path = '' as $$
  select case
    when p_viewer = p_other then 'self'
    else coalesce((
      select case
        when f.status = 'accepted' then 'friends'
        when f.requester_id = p_viewer then 'outgoing'
        else 'incoming'
      end
      from public.friendships f
      where (f.requester_id = p_viewer and f.addressee_id = p_other)
         or (f.requester_id = p_other and f.addressee_id = p_viewer)
    ), 'none')
  end;
$$;

-- Fragt die andere Person schon mich, macht `Folgen` uns direkt zu Freunden.
-- Gibt den neuen Zustand zurück (outgoing oder friends).
create function public.send_friend_request(p_user_id uuid) returns text
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_row public.friendships;
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;
  if p_user_id = v_uid then
    raise exception 'Du kannst dich nicht selbst hinzufügen.' using errcode = '22023';
  end if;
  if p_user_id = private.agent_system_account() then
    raise exception 'areuout kannst du nicht hinzufügen.' using errcode = '22023';
  end if;
  -- Blockiert sieht genauso aus wie gelöscht.
  if not exists (select 1 from public.profiles p where p.id = p_user_id)
     or private.is_blocked_between(v_uid, p_user_id) then
    raise exception 'Diese Person gibt es nicht mehr.' using errcode = 'P0002';
  end if;

  perform pg_advisory_xact_lock(hashtext('friendships:' || least(v_uid, p_user_id)::text || greatest(v_uid, p_user_id)::text));

  select * into v_row from public.friendships f
  where (f.requester_id = v_uid and f.addressee_id = p_user_id)
     or (f.requester_id = p_user_id and f.addressee_id = v_uid);

  if found then
    if v_row.status = 'pending' and v_row.addressee_id = v_uid then
      update public.friendships
      set status = 'accepted', accepted_at = now()
      where requester_id = p_user_id and addressee_id = v_uid;
      return 'friends';
    end if;
    return case when v_row.status = 'accepted' then 'friends' else 'outgoing' end;
  end if;

  -- Gegen Massenanfragen: höchstens 50 offene ausgehende Anfragen.
  if (select count(*) from public.friendships f where f.requester_id = v_uid and f.status = 'pending') >= 50 then
    raise exception 'Du hast zu viele offene Anfragen. Warte, bis jemand antwortet.' using errcode = '54000';
  end if;

  insert into public.friendships (requester_id, addressee_id) values (v_uid, p_user_id);
  return 'outgoing';
end;
$$;

create function public.accept_friend_request(p_user_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  update public.friendships
  set status = 'accepted', accepted_at = now()
  where requester_id = p_user_id
    and addressee_id = (select auth.uid())
    and status = 'pending';
  if not found then
    raise exception 'Diese Anfrage gibt es nicht mehr.' using errcode = 'P0002';
  end if;
end;
$$;

-- Zurückziehen (eigene Anfrage), Ablehnen (fremde Anfrage) und Entfernen (Freund).
create function public.remove_friendship(p_user_id uuid) returns void
language sql volatile security definer set search_path = '' as $$
  delete from public.friendships f
  where (f.requester_id = (select auth.uid()) and f.addressee_id = p_user_id)
     or (f.requester_id = p_user_id and f.addressee_id = (select auth.uid()));
$$;

-- News: offene Anfragen an mich, neueste zuerst.
create function public.get_friend_requests()
returns table (user_id uuid, firstname text, lastname text, avatar_url text, avatar_color text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color, f.created_at
  from public.friendships f
  join public.profiles p on p.id = f.requester_id
  where f.addressee_id = (select auth.uid())
    and f.status = 'pending'
    and not private.is_blocked_between((select auth.uid()), f.requester_id)
  order by f.created_at desc;
$$;

-- News: Beitrittsanfragen an alle eigenen Partys, die noch laufen, neueste zuerst.
create function public.get_my_join_requests()
returns table (event_id uuid, event_title text, user_id uuid, firstname text, lastname text, avatar_url text, avatar_color text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select e.id, e.title, p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color, jr.created_at
  from public.join_requests jr
  join public.events e on e.id = jr.event_id
  join public.profiles p on p.id = jr.user_id
  where e.host_id = (select auth.uid())
    and private.party_visible_until(e.event_date, e.ends_at) > now()
  order by jr.created_at desc;
$$;

-- Profile ---------------------------------------------------------------------------------

-- Kopf eines Profils. Keine Zeile: gibt es nicht oder blockiert (in einer der Richtungen).
create function public.get_profile(p_user_id uuid)
returns table (
  id uuid, firstname text, lastname text, avatar_url text, avatar_color text,
  friends_count integer, attended_count integer, hosted_count integer, friendship text
)
language sql stable security definer set search_path = '' as $$
  select
    p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color,
    (select count(*)::int from public.friendships f
      where f.status = 'accepted' and (f.requester_id = p.id or f.addressee_id = p.id)),
    (select count(*)::int from public.rsvps r where r.user_id = p.id and r.status = 'going'),
    (select count(*)::int from public.events e where e.host_id = p.id),
    private.friendship_state((select auth.uid()), p.id)
  from public.profiles p
  where p.id = p_user_id
    and (select auth.uid()) is not null
    and not private.is_blocked_between((select auth.uid()), p.id);
$$;

-- Partys eines Profils, in der Form von get_my_parties:
-- - upcoming_hosted: kommende Partys, die die Person hostet. Für jeden.
-- - hosted, attended: alle gehosteten bzw. zugesagten (going), auch vergangene.
--   Nur für die Person selbst und ihre Freunde.
-- Vergangene Partys ohne Position bekommen 0/0: die Profillisten zeigen keine Karte.
create function public.get_profile_parties(p_user_id uuid, p_list text)
returns table (
  id uuid, title text, background_url text, event_date timestamptz, ends_at timestamptz,
  is_public boolean, host_id uuid, host_firstname text, host_lastname text,
  host_avatar_url text, host_avatar_color text, lat double precision, lng double precision,
  is_exact boolean, my_status text, category text, category_other text, is_all_day boolean,
  organizer_name text
)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;
  if p_list not in ('upcoming_hosted', 'hosted', 'attended') then
    raise exception 'Unbekannte Liste.' using errcode = '22023';
  end if;
  if private.is_blocked_between(v_uid, p_user_id) then
    return;
  end if;
  if p_list <> 'upcoming_hosted' and p_user_id <> v_uid and not private.are_friends(v_uid, p_user_id) then
    return;
  end if;

  return query
  select
    e.id, e.title, e.background_url, e.event_date, e.ends_at, e.is_public,
    e.host_id, p.firstname, p.lastname,
    p.avatar_url, p.avatar_color,
    coalesce(case when private.has_exact_access(e.id, e.is_public) then e.lat else e.fuzzy_lat end, 0),
    coalesce(case when private.has_exact_access(e.id, e.is_public) then e.lng else e.fuzzy_lng end, 0),
    private.has_exact_access(e.id, e.is_public),
    coalesce(r.status, case when jr.user_id is not null then 'requested' end),
    e.category, e.category_other, e.is_all_day,
    coalesce(e.organizer_name, d.organizer_name)
  from public.events e
  join public.profiles p on p.id = e.host_id
  left join public.rsvps r on r.event_id = e.id and r.user_id = v_uid
  left join public.join_requests jr on jr.event_id = e.id and jr.user_id = v_uid
  left join public.agent_event_details d on d.event_id = e.id and e.is_public
  where (case
          when p_list = 'attended' then exists (
            select 1 from public.rsvps g
            where g.event_id = e.id and g.user_id = p_user_id and g.status = 'going')
          else e.host_id = p_user_id
        end)
    and (p_list <> 'upcoming_hosted'
      or (e.lat is not null and private.party_visible_until(e.event_date, e.ends_at) > now()))
    and not private.is_blocked_between(v_uid, e.host_id)
  order by
    case when p_list = 'upcoming_hosted' then e.event_date end asc,
    e.event_date desc;
end;
$$;

-- Freunde einer Person: für sie selbst und ihre Freunde.
create function public.get_friends(p_user_id uuid)
returns table (user_id uuid, firstname text, lastname text, avatar_url text, avatar_color text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color
  from public.friendships f
  join public.profiles p on p.id = case when f.requester_id = p_user_id then f.addressee_id else f.requester_id end
  where f.status = 'accepted'
    and (f.requester_id = p_user_id or f.addressee_id = p_user_id)
    and ((select auth.uid()) = p_user_id or private.are_friends((select auth.uid()), p_user_id))
    and not private.is_blocked_between((select auth.uid()), p_user_id)
    and not private.is_blocked_between((select auth.uid()), p.id)
  order by p.firstname, p.lastname;
$$;

-- Personensuche (in der Freundesliste): Name, ab 2 Zeichen, höchstens 20 Treffer.
create function public.search_people(p_query text)
returns table (user_id uuid, firstname text, lastname text, avatar_url text, avatar_color text, friendship text)
language sql stable security definer set search_path = '' as $$
  with q as (
    select replace(replace(replace(btrim(coalesce(p_query, '')), '\', '\\'), '%', '\%'), '_', '\_') as pattern
  )
  select p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color,
         private.friendship_state((select auth.uid()), p.id)
  from public.profiles p, q
  where char_length(btrim(coalesce(p_query, ''))) >= 2
    and (select auth.uid()) is not null
    and p.id <> (select auth.uid())
    and p.id is distinct from private.agent_system_account()
    and coalesce(p.firstname, '') <> ''
    and (p.firstname || ' ' || coalesce(p.lastname, '')) ilike '%' || q.pattern || '%'
    and not private.is_blocked_between((select auth.uid()), p.id)
  order by p.firstname, p.lastname
  limit 20;
$$;

-- Gemerkt: wie get_explore_parties, nur die eigenen gemerkten.
create function public.get_saved_parties()
returns table (
  id uuid, title text, background_url text, event_date timestamptz, ends_at timestamptz,
  is_public boolean, host_id uuid, host_firstname text, host_lastname text,
  host_avatar_url text, host_avatar_color text, lat double precision, lng double precision,
  is_exact boolean, my_status text, category text, category_other text, is_all_day boolean,
  organizer_name text
)
language sql stable security definer set search_path = '' as $$
  select
    e.id, e.title, e.background_url, e.event_date, e.ends_at, e.is_public,
    e.host_id, p.firstname, p.lastname,
    p.avatar_url, p.avatar_color,
    case when private.has_exact_access(e.id, e.is_public) then e.lat else e.fuzzy_lat end,
    case when private.has_exact_access(e.id, e.is_public) then e.lng else e.fuzzy_lng end,
    private.has_exact_access(e.id, e.is_public),
    coalesce(r.status, case when jr.user_id is not null then 'requested' end),
    e.category, e.category_other, e.is_all_day,
    coalesce(e.organizer_name, d.organizer_name)
  from public.saved_parties s
  join public.events e on e.id = s.event_id
  join public.profiles p on p.id = e.host_id
  left join public.rsvps r on r.event_id = e.id and r.user_id = (select auth.uid())
  left join public.join_requests jr on jr.event_id = e.id and jr.user_id = (select auth.uid())
  left join public.agent_event_details d on d.event_id = e.id and e.is_public
  where s.user_id = (select auth.uid())
    and e.lat is not null
    and private.party_visible_until(e.event_date, e.ends_at) > now()
    and not private.is_blocked_between((select auth.uid()), e.host_id)
  order by e.event_date;
$$;

-- Blockieren löscht auch Freundschaft und Anfragen -----------------------------------------

create or replace function public.block_user(p_user_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;

  if p_user_id = v_uid then
    raise exception 'Du kannst dich nicht selbst blockieren.' using errcode = '22023';
  end if;

  if p_user_id = private.agent_system_account() then
    raise exception 'areuout kannst du nicht blockieren.' using errcode = '22023';
  end if;

  if not exists (select 1 from public.profiles p where p.id = p_user_id) then
    raise exception 'Diese Person gibt es nicht mehr.' using errcode = 'P0002';
  end if;

  perform pg_advisory_xact_lock(hashtext('join_requests:' || least(v_uid, p_user_id)::text));
  perform pg_advisory_xact_lock(hashtext('join_requests:' || greatest(v_uid, p_user_id)::text));

  insert into public.blocks (blocker_id, blocked_id)
  values (v_uid, p_user_id)
  on conflict (blocker_id, blocked_id) do nothing;

  delete from public.friendships f
  where (f.requester_id = v_uid and f.addressee_id = p_user_id)
     or (f.requester_id = p_user_id and f.addressee_id = v_uid);

  delete from public.join_requests jr
  using public.events e
  where e.id = jr.event_id
    and ((jr.user_id = p_user_id and e.host_id = v_uid)
      or (jr.user_id = v_uid and e.host_id = p_user_id));

  delete from public.rsvps r
  using public.events e
  where e.id = r.event_id
    and ((r.user_id = p_user_id and e.host_id = v_uid)
      or (r.user_id = v_uid and e.host_id = p_user_id))
    and private.party_visible_until(e.event_date, e.ends_at) > now();

  delete from private.invite_opens io
  using public.events e
  where e.id = io.event_id
    and ((io.user_id = p_user_id and e.host_id = v_uid)
      or (io.user_id = v_uid and e.host_id = p_user_id))
    and private.party_visible_until(e.event_date, e.ends_at) > now();
end;
$$;

-- Rechte ----------------------------------------------------------------------------------

revoke all on function private.are_friends(uuid, uuid) from public, anon, authenticated;
revoke all on function private.friendship_state(uuid, uuid) from public, anon, authenticated;

revoke all on function public.send_friend_request(uuid) from public, anon;
revoke all on function public.accept_friend_request(uuid) from public, anon;
revoke all on function public.remove_friendship(uuid) from public, anon;
revoke all on function public.get_friend_requests() from public, anon;
revoke all on function public.get_my_join_requests() from public, anon;
revoke all on function public.get_profile(uuid) from public, anon;
revoke all on function public.get_profile_parties(uuid, text) from public, anon;
revoke all on function public.get_friends(uuid) from public, anon;
revoke all on function public.search_people(text) from public, anon;
revoke all on function public.get_saved_parties() from public, anon;

grant execute on function public.send_friend_request(uuid) to authenticated;
grant execute on function public.accept_friend_request(uuid) to authenticated;
grant execute on function public.remove_friendship(uuid) to authenticated;
grant execute on function public.get_friend_requests() to authenticated;
grant execute on function public.get_my_join_requests() to authenticated;
grant execute on function public.get_profile(uuid) to authenticated;
grant execute on function public.get_profile_parties(uuid, text) to authenticated;
grant execute on function public.get_friends(uuid) to authenticated;
grant execute on function public.search_people(text) to authenticated;
grant execute on function public.get_saved_parties() to authenticated;
