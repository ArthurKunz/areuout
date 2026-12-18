-- Alle Zusatzfelder gibt es jetzt bei privaten und oeffentlichen Partys (Arthur 2026-12-18):
-- Ticket-Link, Floors, weitere Bilder und Website werden bei privaten Partys nicht mehr geleert.
do $migration$
declare
  v_fn text := pg_get_functiondef('private.set_party_extras(uuid, jsonb)'::regprocedure);
  v_detail text := pg_get_functiondef('public.get_party_detail(uuid)'::regprocedure);
  v_block constant text := '  -- Ticket-Link, Floors, weitere Bilder und Website gibt es nur bei oeffentlichen Partys.
  if not v_public then
    update public.events set ticket_url = null, floors = null, image_urls = null,
      website_url = null, website_title = null
    where id = p_id;
  end if;
';
  v_col text;
begin
  if position(v_block in v_fn) = 0 then raise exception 'set_party_extras: block not found'; end if;
  execute replace(v_fn, v_block, '');

  foreach v_col in array array['ticket_url', 'floors', 'image_urls'] loop
    if position(format('CASE WHEN e.is_public THEN e.%s END', v_col) in v_detail) = 0 then
      raise exception 'get_party_detail: % not found', v_col;
    end if;
    v_detail := replace(v_detail, format('CASE WHEN e.is_public THEN e.%s END', v_col), format('e.%s', v_col));
  end loop;
  execute v_detail;
end;
$migration$;
revoke all on function private.set_party_extras(uuid, jsonb) from public, anon, authenticated;
