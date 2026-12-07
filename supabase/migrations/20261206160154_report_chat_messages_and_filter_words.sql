-- Chat einer Party, Schritt 4: Melden und Wortfilter (Chat Plan, Arthur 2026-12-03).
--
-- Melden: eine Chat-Nachricht geht in dieselbe Tabelle reports wie Party, Antwort und
-- Person, mit denselben Gründen, demselben Limit (20 am Tag) und derselben E-Mail an Arthur.
-- Der Server nimmt Absender, Party und Text selbst aus der Nachricht; der Text bleibt in der
-- Meldung, auch wenn die Nachricht danach gelöscht wird.
--
-- Wortfilter: send_chat_message weist Nachrichten mit einem Wort aus
-- private.chat_blocked_words ab (ganze Wörter, Groß- und Kleinschreibung egal). Die Liste
-- lässt sich ohne Migration ergänzen: insert into private.chat_blocked_words values ('…');
--
-- Blockieren braucht nichts Neues: block_user gibt es schon, und der Chat blendet
-- blockierte Personen bereits aus (chat_messages_members_read, get_chat_messages).
--
-- Rollback: supabase/rollbacks/20261206160154_report_chat_messages_and_filter_words.sql

-- Melden ----------------------------------------------------------------------------------

alter table public.reports
  add column message_id uuid references public.chat_messages (id) on delete set null,
  add column message_text text;
create index reports_message_id on public.reports (message_id);

alter table public.reports drop constraint reports_kind_check;
alter table public.reports add constraint reports_kind_check
  check (kind = any (array['party', 'answer', 'user', 'message']));
alter table public.reports add constraint reports_message_text_only_for_messages
  check ((kind = 'message') = (message_text is not null));
alter table public.reports add constraint reports_message_text_max_500
  check (char_length(message_text) <= 500);
-- Pro Nachricht einmal, nicht pro Person und Party.
alter table public.reports drop constraint reports_once_per_target;
alter table public.reports add constraint reports_once_per_target
  unique nulls not distinct (reporter_id, kind, reported_user_id, event_id, answer_text, message_id);

create function public.report_chat_message(p_message_id uuid, p_reason text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_event uuid;
  v_sender uuid;
  v_body text;
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;
  if p_reason is null or p_reason not in ('spam', 'harassment', 'inappropriate', 'other') then
    raise exception 'Diesen Grund gibt es nicht.' using errcode = '22023';
  end if;

  select m.event_id, m.sender_id, m.body into v_event, v_sender, v_body
  from public.chat_messages m where m.id = p_message_id;
  if not found or not private.may_use_chat(v_event) then
    raise exception 'Das können wir nicht mehr finden.' using errcode = 'P0002';
  end if;
  if v_sender = v_uid then
    raise exception 'Du kannst dich nicht selbst melden.' using errcode = '22023';
  end if;

  insert into public.reports (reporter_id, reported_user_id, event_id, kind, reason, message_id, message_text)
  values (v_uid, v_sender, v_event, 'message', p_reason, p_message_id, v_body)
  on conflict on constraint reports_once_per_target do nothing;
end;
$$;

revoke all on function public.report_chat_message(uuid, text) from public, anon;
grant execute on function public.report_chat_message(uuid, text) to authenticated, service_role;

-- Wortfilter ------------------------------------------------------------------------------

create table private.chat_blocked_words (
  word text primary key,
  constraint chat_blocked_words_clean check (word = lower(btrim(word)) and word <> '')
);
revoke all on private.chat_blocked_words from public, anon, authenticated;

-- Beleidigungen, abwertende Wörter für Gruppen, Nazi-Parolen, Aufforderungen zum Suizid.
insert into private.chat_blocked_words (word) values
  ('hurensohn'), ('hurensöhne'), ('missgeburt'), ('spast'), ('spasti'), ('fotze'), ('fotzen'),
  ('wichser'), ('schwuchtel'), ('kanake'), ('kanaken'), ('neger'), ('nigger'), ('nigga'),
  ('judensau'), ('heil hitler'), ('sieg heil'), ('bring dich um'), ('häng dich auf'),
  ('faggot'), ('retard'), ('tranny'), ('cunt'), ('kill yourself'), ('kys');

create function private.has_blocked_word(p_text text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.chat_blocked_words w
    where p_text ~* ('\m' || w.word || '\M')
  );
$$;
revoke all on function private.has_blocked_word(text) from public, anon, authenticated;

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
  if private.has_blocked_word(v_body) then
    raise exception 'Diese Nachricht enthält ein Wort, das im Chat nicht erlaubt ist.' using errcode = '22023';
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
