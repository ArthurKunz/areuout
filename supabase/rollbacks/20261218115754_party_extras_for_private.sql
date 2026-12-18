-- Rollback fuer 20261218115754_party_extras_for_private und 20261218115821_schedule_order_after_midnight:
-- set_party_extras wieder wie am 17.12.2026 (Zusatzfelder nur oeffentlich, keine Reihenfolge-Pruefung),
-- get_party_detail liefert Preise, Musik und Ablauf wieder nur bei oeffentlichen Partys.
-- Gespeicherte Werte privater Partys bleiben in der Tabelle, sind dann aber unsichtbar.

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

do $rollback$
declare
  v_detail text := pg_get_functiondef('public.get_party_detail(uuid)'::regprocedure);
  v_col text;
begin
  foreach v_col in array array['price_early', 'price_door', 'price_note', 'genres', 'schedule'] loop
    v_detail := regexp_replace(v_detail, format('\me\.%s\M(?!\s+END)', v_col), format('CASE WHEN e.is_public THEN e.%s END', v_col), 'g');
  end loop;
  execute v_detail;
end;
$rollback$;
