-- Mindestalter einer Party (Arthur, 2026-12-05, angewendet mit seinem Ja): nur eine Angabe wie der Dresscode. Die App
-- kennt das Alter ihrer Nutzer nicht und prüft nichts; am Eingang entscheidet der Host.
--
--   min_age: 16, 18 oder 21, sonst NULL.
--   create_party, update_party: neuer letzter Parameter p_min_age (DEFAULT NULL), damit
--     Web-App und App 2.0 unverändert weiterlaufen. update_party: NULL behält den Wert
--     (die Web-App schickt das Feld nicht), 0 entfernt ihn.
--   get_party_detail: neue letzte Spalte min_age, für jeden, der die Party öffnen kann.
--
-- Die drei Funktionen werden aus ihrer Live-Definition gebaut, nur die markierten Stellen
-- ändern sich. Steht eine Stelle nicht genau einmal drin, bricht die Migration ab.
-- Rechte wie vorher: authenticated und service_role, nicht public und anon.
--
-- Rollback: supabase/rollbacks/20261205145539_add_a_minimum_age_to_a_party.sql

alter table public.events add column min_age smallint;
alter table public.events add constraint events_min_age_check
  check (min_age is null or min_age in (16, 18, 21));
grant select (min_age) on public.events to authenticated;

-- Hilfsfunktion nur für diese Sitzung: ersetzt genau ein Vorkommen, sonst Abbruch.
create function pg_temp.replace_once(p_text text, p_old text, p_new text) returns text
language plpgsql as $f$
begin
  if (length(p_text) - length(replace(p_text, p_old, ''))) / length(p_old) <> 1 then
    raise exception 'Stelle nicht genau einmal gefunden: %', p_old;
  end if;
  return replace(p_text, p_old, p_new);
end
$f$;

do $$
declare
  def text;
  fn regprocedure;
  chk constant text := $c$

  if p_min_age is not null and p_min_age not in (0, 16, 18, 21) then
    raise exception 'Minimum age must be 16, 18 or 21' using errcode = 'check_violation';
  end if;
$c$;
begin
  -- create_party
  fn := 'public.create_party(uuid,text,boolean,timestamp with time zone,timestamp with time zone,text,double precision,double precision,text,text,text,text,text,integer,jsonb,jsonb,numeric,text,text,text,text,boolean,text)'::regprocedure;
  def := pg_get_functiondef(fn);
  def := pg_temp.replace_once(def, 'p_website_title text DEFAULT NULL::text)', 'p_website_title text DEFAULT NULL::text, p_min_age integer DEFAULT NULL::integer)');
  def := pg_temp.replace_once(def, E'\n\n  if jsonb_typeof(v_polls) <> ''array'' then', chk || E'\n  if jsonb_typeof(v_polls) <> ''array'' then');
  def := pg_temp.replace_once(def, E'category, category_other, is_all_day, website_title\n  ) values (', E'category, category_other, is_all_day, website_title, min_age\n  ) values (');
  def := pg_temp.replace_once(def, E'nullif(btrim(p_website_title), '''') end\n  );', E'nullif(btrim(p_website_title), '''') end,\n    nullif(p_min_age, 0)\n  );');
  execute 'drop function ' || fn;
  execute def;
  revoke all on function public.create_party from public, anon;
  grant execute on function public.create_party to authenticated, service_role;

  -- update_party
  fn := 'public.update_party(uuid,text,boolean,timestamp with time zone,timestamp with time zone,text,double precision,double precision,text,text,text,text,integer,jsonb,jsonb,numeric,text,text,text,text,boolean,text)'::regprocedure;
  def := pg_get_functiondef(fn);
  def := pg_temp.replace_once(def, 'p_website_title text DEFAULT NULL::text)', 'p_website_title text DEFAULT NULL::text, p_min_age integer DEFAULT NULL::integer)');
  def := pg_temp.replace_once(def, E'\n\n  if jsonb_typeof(v_polls) <> ''array'' then', chk || E'\n  if jsonb_typeof(v_polls) <> ''array'' then');
  def := pg_temp.replace_once(def, E'else nullif(btrim(p_website_title), '''')\n                    end\n  where id = p_id', E'else nullif(btrim(p_website_title), '''')\n                    end,\n    -- NULL behält den Wert (die Web-App schickt das Feld nicht), 0 entfernt ihn.\n    min_age = case when p_min_age is null then min_age else nullif(p_min_age, 0) end\n  where id = p_id');
  execute 'drop function ' || fn;
  execute def;
  revoke all on function public.update_party from public, anon;
  grant execute on function public.update_party to authenticated, service_role;

  -- get_party_detail
  fn := 'public.get_party_detail(uuid)'::regprocedure;
  def := pg_get_functiondef(fn);
  def := pg_temp.replace_once(def, 'website_title text)', 'website_title text, min_age smallint)');
  def := pg_temp.replace_once(def, E'CASE WHEN x.exact THEN e.website_title ELSE NULL END\n  FROM', E'CASE WHEN x.exact THEN e.website_title ELSE NULL END,\n    e.min_age\n  FROM');
  execute 'drop function ' || fn;
  execute def;
  revoke all on function public.get_party_detail(uuid) from public, anon;
  grant execute on function public.get_party_detail(uuid) to authenticated, service_role;
end
$$;
