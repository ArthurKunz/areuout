create or replace function public.get_rsvp_counts_by_status(p_event_id uuid)
 returns table(going_count integer, maybe_count integer, not_going_count integer, waitlist_count integer)
 language sql
 security definer
 set search_path to 'public'
as $function$
  select
    count(*) filter (where r.status = 'going')::integer,
    count(*) filter (where r.status = 'maybe')::integer,
    count(*) filter (where r.status = 'not_going')::integer,
    count(*) filter (where r.status = 'waitlisted')::integer
  from rsvps r
  where r.event_id = p_event_id
    and is_party_member(p_event_id);
$function$;
