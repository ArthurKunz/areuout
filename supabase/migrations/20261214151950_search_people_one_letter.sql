-- Personensuche ab 1 Buchstabe (Arthur 2026-12-14).
-- Ein Buchstabe findet nur Vor- oder Nachnamen, die damit anfangen ("M" -> Max, Mia),
-- ab 2 Zeichen wie bisher irgendwo im Namen. Höchstens 20 Treffer.
create or replace function public.search_people(p_query text)
returns table(user_id uuid, firstname text, lastname text, avatar_url text, avatar_color text, friendship text)
language sql
stable security definer
set search_path to ''
as $function$
  with q as (
    select btrim(coalesce(p_query, '')) as text,
           replace(replace(replace(btrim(coalesce(p_query, '')), '\', '\\'), '%', '\%'), '_', '\_') as pattern
  )
  select p.id, p.firstname, p.lastname, p.avatar_url, p.avatar_color,
         private.friendship_state((select auth.uid()), p.id)
  from public.profiles p, q
  where char_length(q.text) >= 1
    and (select auth.uid()) is not null
    and p.id <> (select auth.uid())
    and p.id is distinct from private.agent_system_account()
    and coalesce(p.firstname, '') <> ''
    and case
          when char_length(q.text) = 1
            then p.firstname ilike q.pattern || '%' or coalesce(p.lastname, '') ilike q.pattern || '%'
          else (p.firstname || ' ' || coalesce(p.lastname, '')) ilike '%' || q.pattern || '%'
        end
    and not private.is_blocked_between((select auth.uid()), p.id)
  order by p.firstname, p.lastname
  limit 20;
$function$;

revoke all on function public.search_people(text) from public, anon;
grant execute on function public.search_people(text) to authenticated;
