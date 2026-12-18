-- Eintritt (alle Preise und Hinweis), Musik und Ablauf auch fuer private Partys (Arthur
-- 2026-12-18). Nur oeffentlich bleiben Ticket-Link, Floors, weitere Bilder und Website.

create or replace function private.set_party_extras(p_id uuid, p_extras jsonb)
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
  v_minutes integer;
  v_last integer;
  v_day integer := 0;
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
      -- Zeitlich in Reihenfolge. Nach Mitternacht zaehlt als naechster Tag, aber nur von
      -- abends (ab 12:00) auf frueh (vor 12:00), und nur einmal.
      v_minutes := split_part(v_item->>'time', ':', 1)::integer * 60 + split_part(v_item->>'time', ':', 2)::integer;
      if v_last is not null and v_minutes + v_day < v_last then
        if v_day = 0 and v_last >= 720 and v_minutes < 720 then
          v_day := 1440;
        else
          raise exception 'Der Ablauf muss zeitlich der Reihe nach gehen.' using errcode = 'check_violation';
        end if;
      end if;
      v_last := v_minutes + v_day;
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

  -- Ticket-Link, Floors, weitere Bilder und Website gibt es nur bei oeffentlichen Partys.
  if not v_public then
    update public.events set ticket_url = null, floors = null, image_urls = null,
      website_url = null, website_title = null
    where id = p_id;
  end if;
end;
$$;
revoke all on function private.set_party_extras(uuid, jsonb) from public, anon, authenticated;

do $migration$
declare
  v_detail text := pg_get_functiondef('public.get_party_detail(uuid)'::regprocedure);
  v_col text;
begin
  foreach v_col in array array['price_early', 'price_door', 'price_note', 'genres', 'schedule'] loop
    if position(format('CASE WHEN e.is_public THEN e.%s END', v_col) in v_detail) = 0 then
      raise exception 'get_party_detail: % not found', v_col;
    end if;
    v_detail := replace(v_detail, format('CASE WHEN e.is_public THEN e.%s END', v_col), format('e.%s', v_col));
  end loop;
  execute v_detail;
end;
$migration$;
