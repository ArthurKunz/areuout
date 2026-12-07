-- Rollback für supabase/migrations/20261207223910_add_direct_messages.sql
drop function if exists public.report_dm_message(uuid, text);
delete from public.reports where kind = 'dm';
alter table public.reports drop constraint reports_once_per_target;
alter table public.reports add constraint reports_once_per_target
  unique nulls not distinct (reporter_id, kind, reported_user_id, event_id, answer_text, message_id);
alter table public.reports drop constraint reports_message_text_only_for_messages;
alter table public.reports add constraint reports_message_text_only_for_messages
  check ((kind = 'message') = (message_text is not null));
alter table public.reports drop constraint reports_event_only_for_content;
alter table public.reports add constraint reports_event_only_for_content
  check ((kind = 'user') = (event_id is null));
alter table public.reports drop constraint reports_kind_check;
alter table public.reports add constraint reports_kind_check
  check (kind = any (array['party', 'answer', 'user', 'message']));
alter table public.reports drop column if exists dm_message_id;

drop trigger if exists dm_messages_push on public.dm_messages;
drop function if exists private.push_dm_message();
drop function if exists public.get_inbox();
drop function if exists public.set_dm_muted(uuid, boolean);
drop function if exists public.mark_dm_read(uuid);
drop function if exists public.set_dm_reaction(uuid, text);
drop function if exists public.delete_dm_message(uuid);
drop function if exists public.send_dm_message(uuid, text);
drop function if exists public.get_dm_messages(uuid, timestamptz, integer);
drop function if exists public.get_dm_thread(uuid);
drop function if exists public.open_dm(uuid);
drop function if exists private.dm_partner(uuid);

alter publication supabase_realtime drop table public.dm_messages;
drop table if exists public.dm_state;
drop table if exists public.dm_reactions;
drop table if exists public.dm_messages;
drop table if exists public.dm_threads;
