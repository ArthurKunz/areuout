-- Rollback zu 20261205145539_add_a_minimum_age_to_a_party.sql: nimmt p_min_age und die Spalte
-- min_age wieder heraus. Die Funktionen werden aus ihrer Live-Definition zurückgebaut.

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
  fn := 'public.create_party(uuid,text,boolean,timestamp with time zone,timestamp with time zone,text,double precision,double precision,text,text,text,text,text,integer,jsonb,jsonb,numeric,text,text,text,text,boolean,text,integer)'::regprocedure;
  def := pg_get_functiondef(fn);
  def := pg_temp.replace_once(def, ', p_min_age integer DEFAULT NULL::integer)', ')');
  def := pg_temp.replace_once(def, chk || E'\n  if jsonb_typeof(v_polls)', E'\n\n  if jsonb_typeof(v_polls)');
  def := pg_temp.replace_once(def, 'website_title, min_age' || E'\n  ) values (', E'website_title\n  ) values (');
  def := pg_temp.replace_once(def, E' end,\n    nullif(p_min_age, 0)\n  );', E' end\n  );');
  execute 'drop function ' || fn;
  execute def;
  revoke all on function public.create_party from public, anon;
  grant execute on function public.create_party to authenticated, service_role;

  fn := 'public.update_party(uuid,text,boolean,timestamp with time zone,timestamp with time zone,text,double precision,double precision,text,text,text,text,integer,jsonb,jsonb,numeric,text,text,text,text,boolean,text,integer)'::regprocedure;
  def := pg_get_functiondef(fn);
  def := pg_temp.replace_once(def, ', p_min_age integer DEFAULT NULL::integer)', ')');
  def := pg_temp.replace_once(def, chk || E'\n  if jsonb_typeof(v_polls)', E'\n\n  if jsonb_typeof(v_polls)');
  def := pg_temp.replace_once(def, E'end,\n    -- NULL behält den Wert (die Web-App schickt das Feld nicht), 0 entfernt ihn.\n    min_age = case when p_min_age is null then min_age else nullif(p_min_age, 0) end\n  where id = p_id', E'end\n  where id = p_id');
  execute 'drop function ' || fn;
  execute def;
  revoke all on function public.update_party from public, anon;
  grant execute on function public.update_party to authenticated, service_role;

  fn := 'public.get_party_detail(uuid)'::regprocedure;
  def := pg_get_functiondef(fn);
  def := pg_temp.replace_once(def, ', min_age smallint)', ')');
  def := pg_temp.replace_once(def, E',\n    e.min_age\n  FROM', E'\n  FROM');
  execute 'drop function ' || fn;
  execute def;
  revoke all on function public.get_party_detail(uuid) from public, anon;
  grant execute on function public.get_party_detail(uuid) to authenticated, service_role;
end
$$;

alter table public.events drop column min_age;
