-- Rollback für 20261225220000_growth_guest_mode. Löscht alle Tageszahlen.
drop function public.get_growth_stats();
drop function public.count_event(text);
drop table private.daily_counts;
drop function public.get_public_party(uuid);
drop function public.get_public_parties();
