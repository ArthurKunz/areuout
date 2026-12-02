-- Korrektur zu 20261202203841: bar (Bar / Kneipe) war ein Missverständnis, gewünscht war
-- school (Schul- / Uni-Party), Arthur 2026-12-02. Beim Anwenden hatte keine Party die
-- Kategorie bar, das Entfernen trifft also keine Daten.
--
-- Wie in 20261202203841: create_party und update_party werden aus ihrer Live-Definition
-- gebaut, nur die eine Kategorie-Liste wird ersetzt. Steht sie nicht genau einmal drin,
-- bricht die Migration ab.

-- 1. Constraint an events.
alter table public.events drop constraint events_category_check;
alter table public.events add constraint events_category_check
  check (category is null or category in ('house', 'birthday', 'club', 'school', 'open_air', 'festival', 'other'));

-- 2. Die Prüfung in create_party und update_party.
do $$
declare
  fn regprocedure;
  def text;
  old_list constant text := $l$('house', 'birthday', 'club', 'bar', 'open_air', 'festival', 'other')$l$;
  new_list constant text := $l$('house', 'birthday', 'club', 'school', 'open_air', 'festival', 'other')$l$;
begin
  foreach fn in array array[
    'public.create_party(uuid,text,boolean,timestamp with time zone,timestamp with time zone,text,double precision,double precision,text,text,text,text,text,integer,jsonb,jsonb,numeric,text,text,text,text,boolean,text)'::regprocedure,
    'public.update_party(uuid,text,boolean,timestamp with time zone,timestamp with time zone,text,double precision,double precision,text,text,text,text,integer,jsonb,jsonb,numeric,text,text,text,text,boolean,text)'::regprocedure
  ] loop
    def := pg_get_functiondef(fn);
    if (length(def) - length(replace(def, old_list, ''))) / length(old_list) <> 1 then
      raise exception '% enthält die Kategorie-Liste nicht genau einmal', fn;
    end if;
    execute replace(def, old_list, new_list);
  end loop;
end
$$;
