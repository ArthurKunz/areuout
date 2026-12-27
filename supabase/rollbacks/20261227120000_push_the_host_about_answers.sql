-- Rollback für supabase/migrations/20261227120000_push_the_host_about_answers.sql
select cron.unschedule('host-pushes');
drop trigger if exists rsvps_note_new_answer_insert on public.rsvps;
drop trigger if exists rsvps_note_new_answer_update on public.rsvps;
drop function if exists private.send_host_pushes();
drop function if exists private.note_new_answer();
drop table if exists private.host_answer_pushes;
drop table if exists private.host_request_reminders;
