-- Link-Vorschau für geteilte Gast- und Profil-Links (/p/<id>, /u/<id>).
--
-- Ein Vorschau-Crawler (WhatsApp, iMessage) ist nicht angemeldet, also anon. events und
-- profiles sind für anon gesperrt, darum zwei schmale Funktionen, die nur das hergeben,
-- was ohnehin im Chat stehen soll:
--
-- get_party_preview: Titel, Zeit und Beschreibung nur für öffentliche Partys, das Bild
--   immer (Arthur 2026-12-12). Bei einer privaten bleiben Name, Zeit und Beschreibung
--   leer, damit ein weitergeleiteter Gast-Link nicht verrät, was wann ist. Nie die Adresse.
-- get_profile_preview: nur Vorname und Profilbild.

create or replace function public.get_party_preview(p_event_id uuid)
returns table (
  is_public boolean,
  title text,
  description text,
  event_date timestamptz,
  ends_at timestamptz,
  background_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    e.is_public,
    case when e.is_public then e.title end,
    case when e.is_public then e.description end,
    case when e.is_public then e.event_date end,
    case when e.is_public then e.ends_at end,
    e.background_url
  from public.events e
  where e.id = p_event_id;
$$;

create or replace function public.get_profile_preview(p_user_id uuid)
returns table (
  firstname text,
  avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.firstname, p.avatar_url
  from public.profiles p
  where p.id = p_user_id;
$$;

revoke all on function public.get_party_preview(uuid) from public;
revoke all on function public.get_profile_preview(uuid) from public;
grant execute on function public.get_party_preview(uuid) to anon, authenticated;
grant execute on function public.get_profile_preview(uuid) to anon, authenticated;
