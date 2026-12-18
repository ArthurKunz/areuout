-- Rollback fuer 20261218122121_all_party_extras_for_private: Ticket-Link, Floors und weitere
-- Bilder wieder nur bei oeffentlichen Partys. Den Leer-Block in set_party_extras stellt die
-- Rollback-Datei 20261218115754_party_extras_for_private.sql ganz zurueck, falls noetig.
do $rollback$
declare
  v_detail text := pg_get_functiondef('public.get_party_detail(uuid)'::regprocedure);
  v_col text;
begin
  foreach v_col in array array['ticket_url', 'floors', 'image_urls'] loop
    v_detail := regexp_replace(v_detail, format('\me\.%s\M(?!\s+END)', v_col), format('CASE WHEN e.is_public THEN e.%s END', v_col), 'g');
  end loop;
  execute v_detail;
end;
$rollback$;
