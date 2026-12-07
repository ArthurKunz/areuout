-- Profil-Redesign, Nachtrag: Push für Freundschaftsanfragen (Arthur 2026-12-07).
--
-- Neue Anfrage: die angefragte Person bekommt `Neue Freundschaftsanfrage`, ein Tipp öffnet
-- News (data.open = 'news'). Angenommen: wer gefragt hat, bekommt `Deine
-- Freundschaftsanfrage wurde angenommen`, ein Tipp öffnet das Profil des neuen Freundes
-- (data.open = 'profile', data.user_id). Wie alle Pushes ohne Namen auf dem Sperrbildschirm.
-- Nicht über eine Blockierung hinweg. Ablehnen, Zurückziehen und Entfernen pushen nicht.
--
-- Gegen Spam durch Zurückziehen und neu Anfragen: dieselbe Person bekommt von derselben
-- Person höchstens eine Anfrage-Mitteilung pro 24 Stunden (private.friend_request_pushes).
--
-- Rollback: supabase/rollbacks/20261207222242_push_friend_requests.sql

-- Wann zuletzt eine Anfrage-Mitteilung von requester an addressee ging. Nur intern.
create table private.friend_request_pushes (
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  pushed_at timestamptz not null default now(),
  primary key (requester_id, addressee_id)
);

revoke all on table private.friend_request_pushes from public, anon, authenticated;

-- Wie private.queue_push, aber ohne Party: Titel fest `areuout`, data frei.
create function private.queue_user_push(p_recipient uuid, p_actor uuid, p_body text, p_data jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_tokens text[];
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

    select s.decrypted_secret into v_secret
    from vault.decrypted_secrets s
    where s.name = 'push_secret';
    if v_secret is null then
      raise warning 'user push not queued: no secret';
      return;
    end if;

    perform net.http_post(
      url := 'https://desolyjfpbxlydbdqixp.supabase.co/functions/v1/send-push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-push-secret', v_secret),
      body := jsonb_build_object(
        'tokens', to_jsonb(v_tokens),
        'title', 'areuout',
        'body', left(p_body, 200),
        'data', p_data),
      timeout_milliseconds := 20000);
  exception when others then
    raise warning 'user push not queued: %', sqlerrm;
  end;
end;
$$;

revoke all on function private.queue_user_push(uuid, uuid, text, jsonb) from public, anon, authenticated, service_role;

-- Neue Anfrage (INSERT pending) und angenommen (pending -> accepted). Ein Fehler wird zur
-- Warnung, die Freundschaft bleibt.
create function private.push_friendship() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  begin
    if tg_op = 'INSERT' and new.status = 'pending' then
      if not exists (
        select 1 from private.friend_request_pushes p
        where p.requester_id = new.requester_id
          and p.addressee_id = new.addressee_id
          and p.pushed_at > now() - interval '24 hours'
      ) then
        perform private.queue_user_push(new.addressee_id, new.requester_id,
          'Neue Freundschaftsanfrage', jsonb_build_object('open', 'news'));
        insert into private.friend_request_pushes (requester_id, addressee_id, pushed_at)
        values (new.requester_id, new.addressee_id, now())
        on conflict (requester_id, addressee_id) do update set pushed_at = excluded.pushed_at;
      end if;
    elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'accepted' then
      perform private.queue_user_push(new.requester_id, new.addressee_id,
        'Deine Freundschaftsanfrage wurde angenommen',
        jsonb_build_object('open', 'profile', 'user_id', new.addressee_id));
    end if;
  exception when others then
    raise warning 'friend push not queued: %', sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function private.push_friendship() from public, anon, authenticated, service_role;

create trigger friendships_push
  after insert or update of status on public.friendships
  for each row execute function private.push_friendship();
