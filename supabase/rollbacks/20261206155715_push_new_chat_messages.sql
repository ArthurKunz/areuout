-- Rollback für 20261206155715_push_new_chat_messages.sql: kein Chat-Push mehr, queue_push wieder
-- mit vier Werten wie vorher.

drop trigger chat_messages_push on public.chat_messages;
drop function private.push_chat_message();

drop function private.queue_push(uuid, uuid, uuid, text, text);

create function private.queue_push(p_recipient uuid, p_actor uuid, p_event_id uuid, p_body text)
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
        'data', jsonb_build_object('event_id', p_event_id)),
      -- send-push fragt erst den Produktions-, dann den Sandbox-Host, je bis zu 10 Sekunden.
      timeout_milliseconds := 20000);
  exception when others then
    raise warning 'push not queued for %: %', p_event_id, sqlerrm;
  end;
end;
$$;

revoke all on function private.queue_push(uuid, uuid, uuid, text) from public, anon, authenticated, service_role;

alter table public.chat_state drop column pushed_at;
