-- Rollback zu supabase/migrations/20261217210845_public_party_fields.sql. Loescht Ticket-Links,
-- Zusatzpreise, Floors, Genres, Ablauf, Zusatzbilder und WhatsApp-Links. Danach darf keine
-- App-Version mehr laufen, die p_extras schickt: sie koennte keine Partys mehr speichern.
--
-- get_agent_event_details und remove_agent_event bleiben in der neuen Fassung: sie kommen auch
-- ohne die neuen Spalten aus und verhalten sich fuer Events des Agents wie vorher.

begin;

-- Von Hand eingetragene Partys gehen zurueck an die Person, die sie eingetragen hat.
update public.events e
set host_id = e.created_by
where e.host_id = private.agent_system_account()
  and e.created_by is not null
  and e.created_by <> e.host_id;

do $rollback$
declare
  v_create text := pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'create_party'));
  v_update text := pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'update_party'));
  v_detail text := pg_get_functiondef('public.get_party_detail(uuid)'::regprocedure);
  v_reports text := pg_get_functiondef('public.get_agent_reports()'::regprocedure);
  v_counts text := pg_get_functiondef('public.get_rsvp_counts_by_status(uuid)'::regprocedure);
  v_hosting text := pg_get_functiondef('public.get_hosting_parties()'::regprocedure);
  v_extras text := '  if p_extras is not null then
    perform private.set_party_extras(p_id, p_extras);
  end if;
';
  v_fn regprocedure;
begin
  v_create := replace(v_create, ', p_extras jsonb DEFAULT NULL::jsonb)', ')');
  v_create := replace(v_create, v_extras || '
', '');
  v_create := replace(v_create, '(case when p_is_public then 40 else 20 end)', '20');
  v_create := replace(v_create, '  if p_is_public and private.is_admin() then
    v_host := coalesce(private.agent_system_account(), v_host);
  end if;

', '');
  v_create := replace(v_create, 'id, host_id, created_by, title,', 'id, host_id, title,');
  v_create := replace(v_create, 'v_host, auth.uid(), btrim(p_title)', 'v_host, btrim(p_title)');

  v_update := replace(v_update, ', p_extras jsonb DEFAULT NULL::jsonb)', ')');
  v_update := replace(v_update, v_extras, '');
  v_update := replace(v_update, '(case when p_is_public then 40 else 20 end)', '20');

  v_detail := replace(v_detail, ', ticket_url text, price_early numeric, price_door numeric, price_note text, floors text[], genres text[], schedule jsonb, image_urls text[])', ')');
  v_detail := regexp_replace(v_detail, 'e\.min_age,\s+CASE WHEN e\.is_public THEN e\.ticket_url END.*?e\.image_urls END', 'e.min_age');

  v_reports := replace(v_reports, ', e.ticket_url', '');
  v_counts := replace(v_counts, '      or (private.is_admin() and private.is_agent_event(p_event_id))
', '');
  v_hosting := replace(v_hosting, '    AND (e.host_id = (SELECT auth.uid())
         OR (e.created_by = (SELECT auth.uid()) AND e.host_id = private.agent_system_account()))
', '    AND e.host_id = (SELECT auth.uid())
');

  if concat(v_create, v_update, v_detail, v_reports, v_counts, v_hosting) ~ 'p_extras|created_by|ticket_url' then
    raise exception 'rollback: new parts left in a function';
  end if;

  for v_fn in select p.oid from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.proname in ('create_party', 'update_party', 'get_party_detail')
  loop
    execute format('drop function %s', v_fn);
  end loop;
  execute v_create;
  execute v_update;
  execute v_detail;
  execute v_reports;
  execute v_counts;
  execute v_hosting;

  for v_fn in select p.oid from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.proname in ('create_party', 'update_party', 'get_party_detail')
  loop
    execute format('revoke all on function %s from public, anon', v_fn);
    execute format('grant execute on function %s to authenticated, service_role', v_fn);
  end loop;
end;
$rollback$;

drop function private.set_party_extras(uuid, jsonb);
drop table public.party_whatsapp;
drop function public.can_read_party_whatsapp(uuid);
drop index public.events_created_by_idx;
alter table public.events
  drop column ticket_url,
  drop column price_early,
  drop column price_door,
  drop column price_note,
  drop column floors,
  drop column genres,
  drop column schedule,
  drop column image_urls,
  drop column created_by;

commit;
