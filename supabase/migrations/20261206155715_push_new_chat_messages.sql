-- Chat einer Party, Schritt 3: Push (Chat Plan, Arthur 2026-12-03).
--
-- Neue Nachricht: alle im Chat außer dem Absender bekommen `Neue Nachricht im Chat`,
-- mit dem Titel der Party, ohne Namen und ohne Text. Höchstens eine, bis der Chat wieder
-- geöffnet wurde. Nicht bei stummgeschaltetem Chat, nicht für `abgesagt`, nicht über eine
-- Blockierung hinweg, nicht nach dem Ende der Party (wie alle Pushes, queue_push).
-- Ein Tipp auf die Mitteilung öffnet den Chat (data.open = 'chat').
--
-- Rollback: supabase/rollbacks/20261206155715_push_new_chat_messages.sql

-- Wann zuletzt gepusht. Erst wenn last_read_at danach liegt, gibt es wieder einen Push.
alter table public.chat_state add column pushed_at timestamptz;

-- queue_push bekommt ein optionales p_open, das die App beim Tippen liest. Alle
-- bisherigen Aufrufe mit vier Werten bleiben gleich.
drop function private.queue_push(uuid, uuid, uuid, text);

create function private.queue_push(p_recipient uuid, p_actor uuid, p_event_id uuid, p_body text, p_open text default null)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_tokens text[];
  v_title text;
  v_event_date timestamptz;
  v_ends_at timestamptz;
  v_secret text;
begin
  begin
    if p_recipient is null or p_recipient = p_actor then
      return;
    end if;

    select array_agg(pt.token) into v_tokens
    from public.push_tokens pt
    where pt.user_id = p_recipient;
    if v_tokens is null then
      return;
    end if;

    if private.is_blocked_between(p_recipient, p_actor) then
      return;
    end if;

    select e.title, e.event_date, e.ends_at
      into v_title, v_event_date, v_ends_at
    from public.events e
    where e.id = p_event_id;
    if not found or now() >= private.party_visible_until(v_event_date, v_ends_at) then
      return;
    end if;

    select s.decrypted_secret into v_secret
    from vault.decrypted_secrets s
    where s.name = 'push_secret';
    if v_secret is null then
      raise warning 'push not queued for %: no secret', p_event_id;
      return;
    end if;

    perform net.http_post(
      url := 'https://desolyjfpbxlydbdqixp.supabase.co/functions/v1/send-push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-push-secret', v_secret),
      body := jsonb_build_object(
        'tokens', to_jsonb(v_tokens),
        'title', left(v_title, 100),
        'body', p_body,
        'data', jsonb_strip_nulls(jsonb_build_object('event_id', p_event_id, 'open', p_open))),
      -- send-push fragt erst den Produktions-, dann den Sandbox-Host, je bis zu 10 Sekunden.
      timeout_milliseconds := 20000);
  exception when others then
    raise warning 'push not queued for %: %', p_event_id, sqlerrm;
  end;
end;
$$;

revoke all on function private.queue_push(uuid, uuid, uuid, text, text) from public, anon, authenticated, service_role;

-- Nach jeder neuen Nachricht. Ein Fehler wird zur Warnung, die Nachricht bleibt.
create function private.push_chat_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_recipient uuid;
begin
  begin
    for v_recipient in
      select u.user_id
      from (
        select e.host_id as user_id from public.events e where e.id = new.event_id
        union
        select r.user_id from public.rsvps r
        where r.event_id = new.event_id and r.status in ('going', 'maybe', 'waitlisted')
      ) u
      left join public.chat_state s on s.event_id = new.event_id and s.user_id = u.user_id
      where u.user_id <> new.sender_id
        and not coalesce(s.muted, false)
        and not private.is_blocked_between(u.user_id, new.sender_id)
        and (s.pushed_at is null or (s.last_read_at is not null and s.pushed_at <= s.last_read_at))
    loop
      perform private.queue_push(v_recipient, new.sender_id, new.event_id, 'Neue Nachricht im Chat', 'chat');
      insert into public.chat_state (event_id, user_id, pushed_at)
      values (new.event_id, v_recipient, now())
      on conflict (event_id, user_id) do update set pushed_at = excluded.pushed_at;
    end loop;
  exception when others then
    raise warning 'chat push not queued for %: %', new.event_id, sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function private.push_chat_message() from public, anon, authenticated, service_role;

create trigger chat_messages_push
  after insert on public.chat_messages
  for each row execute function private.push_chat_message();
