-- Zwei neue Party-Kategorien: birthday (Geburtstag) und bar (Bar / Kneipe), Arthur 2026-12-02.
--
-- Rückwärtskompatibel: Die Liste wird nur länger. Web-App und App-Store-Version 1.0 lesen
-- keine Kategorie; ältere Native-Builds zeigen eine unbekannte Kategorie einfach nicht an.
--
-- create_party und update_party werden nicht neu abgeschrieben, sondern aus ihrer
-- Live-Definition gebaut: genau die eine Kategorie-Liste darin wird ersetzt, alles andere
-- (auch spätere Änderungen, die nicht in diesem Ordner stehen) bleibt, wie es ist. Steht die
-- Liste nicht genau einmal drin, bricht die Migration ab, statt still nichts zu tun.

-- 1. Constraint an events.
alter table public.events drop constraint events_category_check;
alter table public.events add constraint events_category_check
  check (category is null or category in ('house', 'birthday', 'club', 'bar', 'open_air', 'festival', 'other'));

-- 2. Die Prüfung in create_party und update_party.
do $$
declare
  fn regprocedure;
  def text;
  old_list constant text := $l$('house', 'club', 'open_air', 'festival', 'other')$l$;
  new_list constant text := $l$('house', 'birthday', 'club', 'bar', 'open_air', 'festival', 'other')$l$;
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
