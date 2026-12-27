-- Zwei Mitteilungen für den Host (Arthur 2026-12-27), beide ohne Namen:
--   1. `3 neue Zusagen`: gebündelt, höchstens eine pro Stunde und Party, jede Person zählt
--      pro Party nur einmal. Wen der Host selbst annimmt, zählt nicht.
--   2. `2 Anfragen warten auf deine Antwort`: wenn eine Anfrage 24 Stunden offen ist, in den
--      letzten 24 Stunden vor der Party schon nach 3. Jede Anfrage löst höchstens einmal aus.
--
-- Der Job läuft nur von 7 bis 20 Uhr UTC, damit nachts nichts klingelt; Zusagen aus der
-- Nacht kommen gesammelt am Morgen.
--
-- Rollback: supabase/rollbacks/20261227162613_push_the_host_about_answers.sql

-- Wer wann zugesagt hat und ob der Host davon schon weiß. Nur intern.
create table private.host_answer_pushes (
  event_id uuid not null references public.events(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  sent_at timestamptz,
  primary key (event_id, user_id)
);

-- Wann der Host zuletzt an offene Anfragen erinnert wurde. Nur intern.
create table private.host_request_reminders (
  event_id uuid primary key references public.events(id) on delete cascade,
  sent_at timestamptz not null default now()
);

revoke all on table private.host_answer_pushes, private.host_request_reminders from public, anon, authenticated;

-- Merkt nur vor, gesendet wird im Job. Ein Fehler wird zur Warnung, die Antwort bleibt.
create function private.note_new_answer() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  begin
    insert into private.host_answer_pushes (event_id, user_id)
    select e.id, new.user_id
    from public.events e
    where e.id = new.event_id
      and e.host_id <> new.user_id
      and e.host_id is distinct from auth.uid()
      and e.host_id is distinct from private.agent_system_account()
    on conflict do nothing;
  exception when others then
    raise warning 'answer not noted for %: %', new.event_id, sqlerrm;
  end;
  return null;
end;
$$;

create trigger rsvps_note_new_answer_insert after insert on public.rsvps
  for each row when (new.status = 'going') execute function private.note_new_answer();
create trigger rsvps_note_new_answer_update after update of status on public.rsvps
  for each row when (new.status = 'going' and old.status <> 'going') execute function private.note_new_answer();

create function private.send_host_pushes() returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_party record;
  v_count integer;
begin
  for v_party in
    select e.id, e.host_id
    from public.events e
    where e.event_date > now()
      and exists (select 1 from private.host_answer_pushes h where h.event_id = e.id and h.sent_at is null)
      and not exists (select 1 from private.host_answer_pushes h
                      where h.event_id = e.id and h.sent_at > now() - interval '1 hour')
  loop
    -- Wer inzwischen wieder abgesagt hat, bleibt vorgemerkt und zählt erst, wenn er dabei ist.
    update private.host_answer_pushes h set sent_at = now()
    where h.event_id = v_party.id and h.sent_at is null
      and exists (select 1 from public.rsvps r
                  where r.event_id = h.event_id and r.user_id = h.user_id and r.status = 'going')
      and not private.is_blocked_between(v_party.host_id, h.user_id);
    get diagnostics v_count = row_count;
    if v_count > 0 then
      perform private.queue_push(v_party.host_id, null, v_party.id,
        case when v_count = 1 then 'Eine neue Zusage' else v_count || ' neue Zusagen' end);
    end if;
  end loop;

  for v_party in
    select e.id, e.host_id, count(*)::integer as open_count
    from public.events e
    join public.join_requests jr on jr.event_id = e.id
    left join private.host_request_reminders hr on hr.event_id = e.id
    where e.event_date > now()
      and not private.is_blocked_between(e.host_id, jr.user_id)
    group by e.id, e.host_id, e.event_date, hr.sent_at
    having bool_or(
      jr.created_at > coalesce(hr.sent_at, '-infinity')
      and jr.created_at <= now() - case when e.event_date <= now() + interval '24 hours'
                                        then interval '3 hours' else interval '24 hours' end)
  loop
    insert into private.host_request_reminders (event_id) values (v_party.id)
    on conflict (event_id) do update set sent_at = now();
    perform private.queue_push(v_party.host_id, null, v_party.id,
      case when v_party.open_count = 1 then 'Eine Anfrage wartet auf deine Antwort'
           else v_party.open_count || ' Anfragen warten auf deine Antwort' end);
  end loop;
end;
$$;

revoke all on function private.note_new_answer() from public, anon, authenticated, service_role;
revoke all on function private.send_host_pushes() from public, anon, authenticated, service_role;

select cron.schedule('host-pushes', '*/10 7-20 * * *', 'select private.send_host_pushes()');
