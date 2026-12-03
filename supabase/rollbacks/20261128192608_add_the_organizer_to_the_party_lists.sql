-- Rollback zu supabase/migrations/20261128192608_add_the_organizer_to_the_party_lists.sql.
-- Stellt die drei Listen-Funktionen ohne organizer_name wieder her. Die native App zeigt
-- dann wieder den Host statt des Veranstalters.

drop function if exists public.get_explore_parties();
CREATE FUNCTION public.get_explore_parties()
 RETURNS TABLE(id uuid, title text, background_url text, event_date timestamp with time zone, ends_at timestamp with time zone, is_public boolean, host_id uuid, host_firstname text, host_lastname text, host_avatar_url text, host_avatar_color text, lat double precision, lng double precision, is_exact boolean, my_status text, category text, category_other text, is_all_day boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT
    e.id, e.title, e.background_url, e.event_date, e.ends_at, e.is_public,
    e.host_id, p.firstname, p.lastname,
    p.avatar_url, p.avatar_color,
    CASE WHEN private.has_exact_access(e.id, e.is_public) THEN e.lat ELSE e.fuzzy_lat END,
    CASE WHEN private.has_exact_access(e.id, e.is_public) THEN e.lng ELSE e.fuzzy_lng END,
    private.has_exact_access(e.id, e.is_public),
    COALESCE(r.status, CASE WHEN jr.user_id IS NOT NULL THEN 'requested' END),
    e.category, e.category_other, e.is_all_day
  FROM public.events e
  JOIN public.profiles p ON p.id = e.host_id
  LEFT JOIN public.rsvps r ON r.event_id = e.id AND r.user_id = (SELECT auth.uid())
  LEFT JOIN public.join_requests jr ON jr.event_id = e.id AND jr.user_id = (SELECT auth.uid())
  WHERE e.lat IS NOT NULL
    AND private.party_visible_until(e.event_date, e.ends_at) > now()
    AND NOT private.has_blocked((SELECT auth.uid()), e.host_id)
  ORDER BY e.event_date;
$function$;
alter function public.get_explore_parties() owner to postgres;
revoke all on function public.get_explore_parties() from public, anon;
grant execute on function public.get_explore_parties() to authenticated, service_role;

drop function if exists public.get_my_parties();
CREATE FUNCTION public.get_my_parties()
 RETURNS TABLE(id uuid, title text, background_url text, event_date timestamp with time zone, ends_at timestamp with time zone, is_public boolean, host_id uuid, host_firstname text, host_lastname text, host_avatar_url text, host_avatar_color text, lat double precision, lng double precision, is_exact boolean, my_status text, category text, category_other text, is_all_day boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT
    e.id, e.title, e.background_url, e.event_date, e.ends_at, e.is_public,
    e.host_id, p.firstname, p.lastname,
    p.avatar_url, p.avatar_color,
    CASE WHEN private.has_exact_access(e.id, e.is_public) THEN e.lat ELSE e.fuzzy_lat END,
    CASE WHEN private.has_exact_access(e.id, e.is_public) THEN e.lng ELSE e.fuzzy_lng END,
    private.has_exact_access(e.id, e.is_public),
    COALESCE(r.status, CASE WHEN jr.user_id IS NOT NULL THEN 'requested' END),
    e.category, e.category_other, e.is_all_day
  FROM public.events e
  JOIN public.profiles p ON p.id = e.host_id
  LEFT JOIN public.rsvps r ON r.event_id = e.id AND r.user_id = (SELECT auth.uid())
  LEFT JOIN public.join_requests jr ON jr.event_id = e.id AND jr.user_id = (SELECT auth.uid())
  WHERE (r.user_id IS NOT NULL OR jr.user_id IS NOT NULL)
    AND e.lat IS NOT NULL
    AND private.party_visible_until(e.event_date, e.ends_at) > now()
    AND NOT private.has_blocked((SELECT auth.uid()), e.host_id)
  ORDER BY e.event_date;
$function$;
alter function public.get_my_parties() owner to postgres;
revoke all on function public.get_my_parties() from public, anon;
grant execute on function public.get_my_parties() to authenticated, service_role;

drop function if exists public.get_hosting_parties();
CREATE FUNCTION public.get_hosting_parties()
 RETURNS TABLE(id uuid, title text, background_url text, event_date timestamp with time zone, ends_at timestamp with time zone, is_public boolean, host_id uuid, host_firstname text, host_lastname text, host_avatar_url text, host_avatar_color text, lat double precision, lng double precision, is_exact boolean, my_status text, category text, category_other text, is_all_day boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT
    e.id, e.title, e.background_url, e.event_date, e.ends_at, e.is_public,
    e.host_id, p.firstname, p.lastname,
    p.avatar_url, p.avatar_color,
    e.lat, e.lng, true,
    r.status,
    e.category, e.category_other, e.is_all_day
  FROM public.events e
  JOIN public.profiles p ON p.id = e.host_id
  LEFT JOIN public.rsvps r ON r.event_id = e.id AND r.user_id = (SELECT auth.uid())
  WHERE e.lat IS NOT NULL
    AND e.host_id = (SELECT auth.uid())
    AND private.party_visible_until(e.event_date, e.ends_at) > now()
  ORDER BY e.event_date;
$function$;
alter function public.get_hosting_parties() owner to postgres;
revoke all on function public.get_hosting_parties() from public, anon;
grant execute on function public.get_hosting_parties() to authenticated, service_role;
