-- Wachstum (Arthur 2026-12-25): Partys in der App ohne Konto sehen, und ein Trichter
-- ohne Personenbezug.

-- 1. Partys ohne Konto ------------------------------------------------------------------------
-- Nur Partys, die areuout selbst listet (Clubs und Veranstalter). Öffentliche Partys von
-- Nutzern bleiben hinter der Anmeldung: dort steht vielleicht eine private Adresse.

create function public.get_public_parties()
returns table(id uuid, title text, background_url text, event_date timestamptz, ends_at timestamptz,
  is_public boolean, host_id uuid, host_firstname text, host_lastname text, host_avatar_url text,
  host_avatar_color text, lat double precision, lng double precision, is_exact boolean, my_status text,
  category text, category_other text, is_all_day boolean, organizer_name text, price numeric, min_age smallint)
language sql stable security definer set search_path to ''
as $$
  select x.id, x.title, x.background_url, x.event_date, x.ends_at, x.is_public, x.host_id,
    x.host_firstname, x.host_lastname, x.host_avatar_url, x.host_avatar_color, x.lat, x.lng,
    x.is_exact, x.my_status, x.category, x.category_other, x.is_all_day, x.organizer_name, x.price, x.min_age
  from public.get_explore_parties() x
  where x.is_public
    and x.host_id = private.agent_system_account()
    and not exists (select 1 from public.agent_event_details d where d.event_id = x.id and d.cancelled_at is not null)
  order by x.event_date;
$$;

-- Eine einzelne davon, mit allem, was die Partyseite zeigt. NULL, wenn es sie nicht gibt, sie
-- vorbei ist oder nicht von areuout gelistet wird. Die Felder stehen einzeln da: ein neues Feld
-- an get_party_detail wird so nie versehentlich öffentlich.
create function public.get_public_party(p_event_id uuid)
returns jsonb
language sql stable security definer set search_path to ''
as $$
  select jsonb_build_object(
    'id', x.id, 'host_id', x.host_id, 'host_firstname', x.host_firstname, 'host_lastname', x.host_lastname,
    'host_avatar_url', x.host_avatar_url, 'host_avatar_color', x.host_avatar_color,
    'title', x.title, 'description', x.description, 'motto', x.motto, 'dresscode', x.dresscode,
    'event_date', x.event_date, 'ends_at', x.ends_at, 'is_all_day', x.is_all_day,
    'background_url', x.background_url, 'image_urls', x.image_urls, 'max_guests', x.max_guests,
    'is_public', x.is_public, 'lat', x.lat, 'lng', x.lng, 'is_exact', x.is_exact, 'location', x.location,
    'my_status', x.my_status, 'website_url', x.website_url, 'website_title', x.website_title,
    'ticket_url', x.ticket_url, 'category', x.category, 'category_other', x.category_other,
    'min_age', x.min_age, 'price', x.price, 'price_early', x.price_early, 'price_door', x.price_door,
    'price_note', x.price_note, 'floors', x.floors, 'genres', x.genres, 'schedule', x.schedule,
    'organizer_name', coalesce(x.organizer_name, d.organizer_name),
    'cancelled_at', d.cancelled_at,
    'going_count', (select count(*) from public.rsvps r where r.event_id = x.id and r.status = 'going'))
  from public.get_party_detail(p_event_id) x
  left join public.agent_event_details d on d.event_id = x.id
  where x.is_public
    and x.host_id = private.agent_system_account()
    and private.party_visible_until(x.event_date, x.ends_at) > now();
$$;

revoke all on function public.get_public_parties() from public;
revoke all on function public.get_public_party(uuid) from public;
grant execute on function public.get_public_parties() to anon, authenticated;
grant execute on function public.get_public_party(uuid) to anon, authenticated;

-- 2. Messen ohne Personenbezug ----------------------------------------------------------------
-- Eine Zahl pro Tag und Ereignis. Keine Kennung, keine IP, keine Zeile pro Person.

create table private.daily_counts (
  day date not null,
  name text not null,
  n integer not null default 0,
  primary key (day, name)
);
alter table private.daily_counts enable row level security;
revoke all on private.daily_counts from public, anon, authenticated;

create function public.count_event(p_name text)
returns void
language plpgsql security definer set search_path to ''
as $$
begin
  if p_name is null or p_name not in (
    'guest_start', 'guest_party', 'login_shown', 'share'
  ) then
    return;
  end if;
  insert into private.daily_counts as c (day, name, n)
  values ((now() at time zone 'Europe/Berlin')::date, p_name, 1)
  on conflict (day, name) do update set n = c.n + 1 where c.n < 1000000;
end;
$$;
revoke all on function public.count_event(text) from public;
grant execute on function public.count_event(text) to anon, authenticated;

-- Der Trichter je Woche für den Admin-Bereich der App. Nur Summen.
create function public.get_growth_stats()
returns table(week date, accounts integer, profiles integer, activated integer, returned integer,
  guest_starts integer, guest_parties integer, logins_shown integer, shares integer)
language plpgsql stable security definer set search_path to ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Nur Admins dürfen das.' using errcode = '42501';
  end if;
  return query
  with weeks as (
    select (date_trunc('week', now() at time zone 'Europe/Berlin') - make_interval(weeks => i))::date as w
    from generate_series(0, 11) i
  ), people as (
    select date_trunc('week', u.created_at at time zone 'Europe/Berlin')::date as w,
      exists (select 1 from public.profiles p where p.id = u.id) as has_profile,
      -- Erster echter Nutzen in 7 Tagen: zugesagt, gemerkt, angefragt oder selbst eine Party erstellt.
      exists (select 1 from public.rsvps r where r.user_id = u.id and r.responded_at < u.created_at + interval '7 days')
        or exists (select 1 from public.saved_parties s where s.user_id = u.id and s.created_at < u.created_at + interval '7 days')
        or exists (select 1 from public.join_requests j where j.user_id = u.id)
        or exists (select 1 from public.events e where coalesce(e.created_by, e.host_id) = u.id and e.created_at < u.created_at + interval '7 days')
        as is_active,
      exists (select 1 from auth.sessions s where s.user_id = u.id
        and greatest(s.created_at, s.updated_at) > u.created_at + interval '7 days') as came_back
    from auth.users u
    where u.created_at > now() - interval '13 weeks'
  )
  select weeks.w,
    (select count(*)::integer from people p where p.w = weeks.w),
    (select count(*)::integer from people p where p.w = weeks.w and p.has_profile),
    (select count(*)::integer from people p where p.w = weeks.w and p.is_active),
    (select count(*)::integer from people p where p.w = weeks.w and p.came_back),
    c.guest_start, c.guest_party, c.login_shown, c.share
  from weeks
  cross join lateral (
    select
      coalesce(sum(d.n) filter (where d.name = 'guest_start'), 0)::integer as guest_start,
      coalesce(sum(d.n) filter (where d.name = 'guest_party'), 0)::integer as guest_party,
      coalesce(sum(d.n) filter (where d.name = 'login_shown'), 0)::integer as login_shown,
      coalesce(sum(d.n) filter (where d.name = 'share'), 0)::integer as share
    from private.daily_counts d where d.day >= weeks.w and d.day < weeks.w + 7
  ) c
  order by weeks.w desc;
end;
$$;
revoke all on function public.get_growth_stats() from public, anon;
grant execute on function public.get_growth_stats() to authenticated;
