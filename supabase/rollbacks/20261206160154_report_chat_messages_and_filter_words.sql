-- Rollback für 20261206160154_report_chat_messages_and_filter_words.sql: kein Wortfilter, keine
-- Meldungen von Chat-Nachrichten mehr. Schon gemeldete Nachrichten werden dabei gelöscht.

create or replace function public.send_chat_message(p_event_id uuid, p_body text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_body text := btrim(coalesce(p_body, ''));
  v_id uuid;
begin
  if not private.may_use_chat(p_event_id) then
    raise exception 'Du kannst in diesem Chat nicht schreiben.' using errcode = '42501';
  end if;
  if char_length(v_body) = 0 or char_length(v_body) > 500 then
    raise exception 'Eine Nachricht hat 1 bis 500 Zeichen.' using errcode = '22023';
  end if;

  insert into public.chat_messages (event_id, sender_id, body)
  values (p_event_id, (select auth.uid()), v_body)
  returning id into v_id;

  -- Was man selbst schreibt, ist gelesen.
  insert into public.chat_state (event_id, user_id, last_read_at)
  values (p_event_id, (select auth.uid()), now())
  on conflict (event_id, user_id) do update set last_read_at = excluded.last_read_at;

  return v_id;
end;
$$;

drop function private.has_blocked_word(text);
drop table private.chat_blocked_words;

drop function public.report_chat_message(uuid, text);
delete from public.reports where kind = 'message';

alter table public.reports drop constraint reports_once_per_target;
alter table public.reports add constraint reports_once_per_target
  unique nulls not distinct (reporter_id, kind, reported_user_id, event_id, answer_text);
alter table public.reports drop constraint reports_message_text_max_500;
alter table public.reports drop constraint reports_message_text_only_for_messages;
alter table public.reports drop constraint reports_kind_check;
alter table public.reports add constraint reports_kind_check
  check (kind = any (array['party', 'answer', 'user']));
drop index public.reports_message_id;
alter table public.reports drop column message_text, drop column message_id;
