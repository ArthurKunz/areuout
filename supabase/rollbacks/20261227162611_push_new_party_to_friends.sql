-- Rollback für supabase/migrations/20261227162611_push_new_party_to_friends.sql
drop trigger if exists events_push_new_party on public.events;
drop function if exists private.push_new_party();
drop table if exists private.new_party_pushes;
