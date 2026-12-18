-- Oeffentliche Partys von Hand (Discovery Focus, Aufgaben 2 und 4, Arthur 2026-12-17):
-- Ticket-Link, Preise, Floors, Genres, Ablauf, bis zu 4 Zusatzbilder und created_by.
-- Alles optional. background_url bleibt das Titelbild, price der regulaere Preis, damit
-- Website, Android und aeltere App-Versionen unveraendert weiterlaufen.
--
-- Kein SELECT-Recht auf die neuen Spalten: lesbar nur ueber get_party_detail.

alter table public.events
  add column ticket_url text,
  add column price_early numeric(6, 2),
  add column price_door numeric(6, 2),
  add column price_note text,
  add column floors text[],
  add column genres text[],
  add column schedule jsonb,
  add column image_urls text[],
  -- Wer die Party eingetragen hat. Bei Partys von areuout ist host_id das Systemkonto;
  -- spaeter kann hier auch ein Club stehen.
  add column created_by uuid references public.profiles (id) on delete set null,
  add constraint events_ticket_url_check check (
    ticket_url is null or (ticket_url ~ '^https://[^[:space:]]+$' and char_length(ticket_url) <= 500)),
  add constraint events_price_early_check check (price_early is null or price_early between 0 and 9999.99),
  add constraint events_price_door_check check (price_door is null or price_door between 0 and 9999.99),
  add constraint events_price_note_check check (
    price_note is null or char_length(btrim(price_note)) between 1 and 60),
  add constraint events_floors_check check (
    floors is null or (cardinality(floors) between 1 and 10 and array_position(floors, null) is null)),
  add constraint events_genres_check check (
    genres is null or (cardinality(genres) between 1 and 10 and array_position(genres, null) is null)),
  add constraint events_schedule_check check (
    schedule is null or (jsonb_typeof(schedule) = 'array' and jsonb_array_length(schedule) between 1 and 15)),
  add constraint events_image_urls_check check (
    image_urls is null or (
      cardinality(image_urls) between 1 and 4
      and array_to_string(image_urls, ' ', ' ') ~
        '^(https://desolyjfpbxlydbdqixp\.supabase\.co/storage/v1/object/public/event-backgrounds/[^[:space:]]+( |$))+$'));

create index events_created_by_idx on public.events (created_by);

-- Link zur WhatsApp-Gruppe (Aufgabe 5). Eigene Tabelle, weil ihn weniger Leute sehen duerfen
-- als die Party: Gastgeber, Admins bei Partys von areuout und wer dabei ist (`going`).
-- Geschrieben wird nur ueber create_party und update_party.
create table public.party_whatsapp (
  event_id uuid primary key references public.events (id) on delete cascade,
  url text not null check (url ~ '^https://chat\.whatsapp\.com/[^[:space:]]+$' and char_length(url) <= 200)
);
alter table public.party_whatsapp enable row level security;
revoke all on public.party_whatsapp from public, anon, authenticated;
grant select on public.party_whatsapp to authenticated;

create function public.can_read_party_whatsapp(p_event_id uuid)
returns boolean
language sql
stable security definer
set search_path to ''
as $$
  select exists (
    select 1 from public.events e
    where e.id = p_event_id
      and (
        e.host_id = (select auth.uid())
        or (private.is_admin() and e.host_id = private.agent_system_account())
        or (
          exists (select 1 from public.rsvps r
                  where r.event_id = e.id and r.user_id = (select auth.uid()) and r.status = 'going')
          and not private.is_blocked_between((select auth.uid()), e.host_id)
        )
      )
  );
$$;
revoke all on function public.can_read_party_whatsapp(uuid) from public, anon;
grant execute on function public.can_read_party_whatsapp(uuid) to authenticated, service_role;

create policy party_whatsapp_select_going on public.party_whatsapp
  for select to authenticated
  using (public.can_read_party_whatsapp(event_id));

-- Prueft und speichert die Zusatzfelder. Ersetzt immer alle (ausser WhatsApp): was fehlt, wird leer.
create function private.set_party_extras(p_id uuid, p_extras jsonb)
returns void
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_public boolean;
  v_key text;
  v_item jsonb;
  v_list text[];
  v_floors text[];
  v_genres text[];
  v_images text[];
  v_schedule jsonb := '[]'::jsonb;
  v_early numeric;
  v_door numeric;
  v_whatsapp text := btrim(p_extras->>'whatsapp_url');
begin
  if jsonb_typeof(p_extras) <> 'object' then
    raise exception 'Extras must be an object' using errcode = 'check_violation';
  end if;
  select e.is_public into strict v_public from public.events e where e.id = p_id;

  -- WhatsApp gibt es fuer alle Partys. Fehlt der Schluessel, bleibt der Link, '' entfernt ihn.
  if v_whatsapp = '' then
    delete from public.party_whatsapp w where w.event_id = p_id;
  elsif v_whatsapp is not null then
    if v_whatsapp !~ '^https://chat\.whatsapp\.com/[^[:space:]]+$' then
      raise exception 'Der Gruppenlink muss mit https://chat.whatsapp.com/ anfangen.' using errcode = 'check_violation';
    end if;
    insert into public.party_whatsapp (event_id, url) values (p_id, v_whatsapp)
    on conflict (event_id) do update set url = excluded.url;
  end if;

  -- Nur oeffentliche Partys haben die uebrigen Felder.
  if not v_public then
    update public.events set ticket_url = null, price_early = null, price_door = null, price_note = null,
      floors = null, genres = null, schedule = null, image_urls = null
    where id = p_id;
    return;
  end if;

  foreach v_key in array array['floors', 'genres', 'image_urls'] loop
    v_list := '{}';
    if coalesce(jsonb_typeof(p_extras->v_key), 'null') <> 'null' then
      if jsonb_typeof(p_extras->v_key) <> 'array' then
        raise exception '% must be a list', v_key using errcode = 'check_violation';
      end if;
      for v_item in select value from jsonb_array_elements(p_extras->v_key) loop
        if jsonb_typeof(v_item) <> 'string'
           or (v_key <> 'image_urls' and length(btrim(v_item #>> '{}')) not between 1 and 30) then
          raise exception '%: 1 to 30 characters each', v_key using errcode = 'check_violation';
        end if;
        v_list := array_append(v_list, btrim(v_item #>> '{}'));
      end loop;
    end if;
    case v_key
      when 'floors' then v_floors := v_list;
      when 'genres' then v_genres := v_list;
      else v_images := v_list;
    end case;
  end loop;

  if coalesce(jsonb_typeof(p_extras->'schedule'), 'null') <> 'null' then
    if jsonb_typeof(p_extras->'schedule') <> 'array' then
      raise exception 'schedule must be a list' using errcode = 'check_violation';
    end if;
    for v_item in select value from jsonb_array_elements(p_extras->'schedule') loop
      if coalesce(v_item->>'time', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
         or length(btrim(coalesce(v_item->>'title', ''))) not between 1 and 40 then
        raise exception 'schedule: time HH:MM and title 1 to 40 characters' using errcode = 'check_violation';
      end if;
      v_schedule := v_schedule || jsonb_build_object('time', v_item->>'time', 'title', btrim(v_item->>'title'));
    end loop;
  end if;

  v_early := (p_extras->>'price_early')::numeric;
  v_door := (p_extras->>'price_door')::numeric;
  if v_early <> round(v_early, 2) or v_door <> round(v_door, 2) then
    raise exception 'Prices have at most 2 decimals' using errcode = 'check_violation';
  end if;

  update public.events set
    ticket_url = nullif(btrim(p_extras->>'ticket_url'), ''),
    price_early = v_early,
    price_door = v_door,
    price_note = nullif(btrim(p_extras->>'price_note'), ''),
    floors = nullif(v_floors, '{}'),
    genres = nullif(v_genres, '{}'),
    image_urls = nullif(v_images, '{}'),
    schedule = nullif(v_schedule, '[]'::jsonb)
  where id = p_id;
end;
$$;
revoke all on function private.set_party_extras(uuid, jsonb) from public, anon, authenticated;

-- create_party, update_party und get_party_detail bekommen je einen neuen Teil. Der Rest
-- bleibt Zeichen fuer Zeichen, deshalb Ersetzen im bestehenden Text; jede Stelle muss genau
-- einmal vorkommen, sonst bricht die Migration ab.
create function pg_temp.swap(p_text text, p_old text, p_new text) returns text
language plpgsql as $$
begin
  if (length(p_text) - length(replace(p_text, p_old, ''))) / length(p_old) <> 1 then
    raise exception 'swap: not exactly one match for %', p_old;
  end if;
  return replace(p_text, p_old, p_new);
end;
$$;

do $migration$
declare
  v_create text;
  v_update text;
  v_detail text;
  v_create_old constant regprocedure := (select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'create_party');
  v_update_old constant regprocedure := (select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'update_party');
begin
  v_create := pg_get_functiondef(v_create_old);
  v_update := pg_get_functiondef(v_update_old);
  v_detail := pg_get_functiondef('public.get_party_detail(uuid)'::regprocedure);

  -- NULL (aeltere Apps) laesst die Zusatzfelder, wie sie sind.
  v_create := pg_temp.swap(v_create, 'p_min_age integer DEFAULT NULL::integer)', 'p_min_age integer DEFAULT NULL::integer, p_extras jsonb DEFAULT NULL::jsonb)');
  v_update := pg_temp.swap(v_update, 'p_min_age integer DEFAULT NULL::integer)', 'p_min_age integer DEFAULT NULL::integer, p_extras jsonb DEFAULT NULL::jsonb)');

  -- Namen oeffentlicher Partys bis 40 Zeichen, private bleiben bei 20.
  v_create := pg_temp.swap(v_create, 'length(btrim(p_title)) not between 1 and 20 then
    raise exception ''Title must be 1 to 20 characters''', 'length(btrim(p_title)) not between 1 and (case when p_is_public then 40 else 20 end) then
    raise exception ''Title must be 1 to 20 characters, public 40''');
  v_update := pg_temp.swap(v_update, 'length(btrim(p_title)) not between 1 and 20 then
    raise exception ''Title must be 1 to 20 characters''', 'length(btrim(p_title)) not between 1 and (case when p_is_public then 40 else 20 end) then
    raise exception ''Title must be 1 to 20 characters, public 40''');

  -- Oeffentliche Partys eines Admins laufen ueber das Konto areuout.
  v_create := pg_temp.swap(v_create, '  -- Validate everything before the first insert.', '  if p_is_public and private.is_admin() then
    v_host := coalesce(private.agent_system_account(), v_host);
  end if;

  -- Validate everything before the first insert.');
  v_create := pg_temp.swap(v_create, 'id, host_id, title, is_public,', 'id, host_id, created_by, title, is_public,');
  v_create := pg_temp.swap(v_create, 'p_id, v_host, btrim(p_title),', 'p_id, v_host, auth.uid(), btrim(p_title),');
  v_create := pg_temp.swap(v_create, '  return p_id;', '  if p_extras is not null then
    perform private.set_party_extras(p_id, p_extras);
  end if;

  return p_id;');

  v_update := pg_temp.swap(v_update, 'raise exception ''update_party: no such party of yours'' using errcode = ''42501'';
  end if;', 'raise exception ''update_party: no such party of yours'' using errcode = ''42501'';
  end if;
  if not p_is_public and private.is_agent_event(p_id) then
    raise exception ''Partys von areuout sind immer öffentlich.'' using errcode = ''check_violation'';
  end if;
  if p_extras is not null then
    perform private.set_party_extras(p_id, p_extras);
  end if;');

  v_detail := pg_temp.swap(v_detail, 'website_title text, min_age smallint)', 'website_title text, min_age smallint, ticket_url text, price_early numeric, price_door numeric, price_note text, floors text[], genres text[], schedule jsonb, image_urls text[])');
  v_detail := pg_temp.swap(v_detail, '    e.min_age
  FROM', '    e.min_age,
    CASE WHEN e.is_public THEN e.ticket_url END,
    CASE WHEN e.is_public THEN e.price_early END,
    CASE WHEN e.is_public THEN e.price_door END,
    CASE WHEN e.is_public THEN e.price_note END,
    CASE WHEN e.is_public THEN e.floors END,
    CASE WHEN e.is_public THEN e.genres END,
    CASE WHEN e.is_public THEN e.schedule END,
    CASE WHEN e.is_public THEN e.image_urls END
  FROM');

  execute format('drop function %s', v_create_old);
  execute format('drop function %s', v_update_old);
  drop function public.get_party_detail(uuid);
  execute v_create;
  execute v_update;
  execute v_detail;
end;
$migration$;

do $$
declare v_fn regprocedure;
begin
  for v_fn in select p.oid from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.proname in ('create_party', 'update_party', 'get_party_detail')
  loop
    execute format('revoke all on function %s from public, anon', v_fn);
    execute format('grant execute on function %s to authenticated, service_role', v_fn);
  end loop;
end $$;

-- Partys von areuout ohne Agent-Zeile (von Hand eingetragen) verhalten sich in allen
-- App-Versionen wie bisher die des Agents: gelistet von areuout, vom Admin verwaltet.
create or replace function public.get_agent_event_details(p_event_id uuid)
returns table (source_url text, organizer_name text, cancelled_at timestamptz, going_count integer)
language sql
stable security definer
set search_path to ''
as $$
  select d.source_url, d.organizer_name, d.cancelled_at,
    (select count(*)::integer from public.rsvps r where r.event_id = e.id and r.status = 'going')
  from public.events e
  left join public.agent_event_details d on d.event_id = e.id
  where e.id = p_event_id
    and e.is_public
    and e.host_id = private.agent_system_account()
    and private.party_visible_until(e.event_date, e.ends_at) > now()
    and (select auth.uid()) is not null;
$$;

create or replace function public.remove_agent_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_source text;
begin
  if not private.is_admin() then
    raise exception 'Nur Admins dürfen das.' using errcode = '42501';
  end if;

  perform 1 from public.events e
  where e.id = p_event_id and e.host_id = private.agent_system_account()
  for update;
  if not found then
    raise exception 'Dieses Event gibt es nicht mehr.' using errcode = 'P0002';
  end if;

  -- Nur Events des Agents haben eine Quelle, die gesperrt werden muss.
  select d.source_url into v_source from public.agent_event_details d where d.event_id = p_event_id;
  if v_source is not null then
    insert into private.agent_blocked_sources (source_url, reason)
    values (v_source, 'organizer_request')
    on conflict (source_url) do nothing;

    -- Offene Entwuerfe derselben Seite (andere Termine) verlassen den Admin-Screen.
    update private.agent_candidates c
    set status = 'discarded', decided_at = now()
    where c.source_url = v_source and c.status = 'draft';
  end if;

  -- Details, RSVPs, Meldungen und der freigegebene Entwurf gehen per Cascade mit.
  delete from public.events e where e.id = p_event_id;
end;
$$;

create or replace function public.get_agent_reports()
returns table (event_id uuid, title text, event_date timestamptz, source_url text, report_count integer)
language plpgsql
stable security definer
set search_path to ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Nur Admins dürfen das.' using errcode = '42501';
  end if;

  return query
  select e.id, e.title, e.event_date,
         coalesce(d.source_url, e.website_url, e.ticket_url, 'https://www.areuout.de'), count(*)::integer
  from public.reports r
  join public.events e on e.id = r.event_id
  left join public.agent_event_details d on d.event_id = e.id
  where r.kind = 'party'
    and r.reason = 'organizer'
    and r.status = 'open'
    and e.host_id = private.agent_system_account()
  group by e.id, e.title, e.event_date, d.source_url, e.website_url, e.ticket_url
  order by min(r.created_at);
end;
$$;

-- Admins sehen die Zahlen der Partys von areuout und finden ihre eigenen unter `Meine Parties`.
do $migration$
declare
  v_counts text := pg_get_functiondef('public.get_rsvp_counts_by_status(uuid)'::regprocedure);
  v_hosting text := pg_get_functiondef('public.get_hosting_parties()'::regprocedure);
begin
  execute pg_temp.swap(v_counts, '      is_party_member(p_event_id)
', '      is_party_member(p_event_id)
      or (private.is_admin() and private.is_agent_event(p_event_id))
');
  execute pg_temp.swap(v_hosting, '    AND e.host_id = (SELECT auth.uid())
', '    AND (e.host_id = (SELECT auth.uid())
         OR (e.created_by = (SELECT auth.uid()) AND e.host_id = private.agent_system_account()))
');
end;
$migration$;

-- Bestehende Partys: eingetragen hat sie ihr Host. Die kommenden oeffentlichen Partys der
-- Admins (Silvester 2026) ziehen zu areuout um.
update public.events set created_by = host_id;
update public.events e
set host_id = private.agent_system_account()
where e.is_public
  and e.event_date > now()
  and e.host_id in (select a.user_id from private.admins a)
  and private.agent_system_account() is not null;
