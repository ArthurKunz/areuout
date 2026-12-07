-- Private Partys zeigten Außenstehenden "0 zugesagt", obwohl sie die Gästeliste öffnen dürfen.
-- Die Zählung antwortet jetzt auch allen, für die private.may_see_guest_list gilt (mit derselben
-- Blockierungs-Prüfung wie get_party_guest_list). Öffentliche Partys: unverändert. Rechte bleiben.
-- Arthur: ja, 2026-12-03.
--
-- Rollback: supabase/rollbacks/20261203155812_count_rsvps_for_whoever_sees_the_guest_list.sql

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
    and (
      is_party_member(p_event_id)
      or (
        private.may_see_guest_list(p_event_id)
        and not exists (select 1 from events e where e.id = p_event_id and private.has_blocked((select auth.uid()), e.host_id))
      )
    );
$function$;
