-- Push an Freunde, wenn jemand eine Party erstellt (Arthur 2026-12-25).
--
-- Titel der Party, darunter `Lena hat eine Party erstellt`. Der einzige Push mit einem Namen
-- auf dem Sperrbildschirm, so von Arthur entschieden: nur der Vorname, nur an bestätigte
-- Freunde. Ein Tipp öffnet die Party. Adresse und Uhrzeit stehen nie darin.
--
-- Nicht über eine Blockierung hinweg und nicht für vergangene Partys (beides queue_push),
-- nicht für Partys, die areuout listet. Höchstens einmal in 24 Stunden pro Gastgeber, sonst
-- ließe sich mit Erstellen und Löschen beliebig oft pushen.
--
-- Rollback: supabase/rollbacks/20261225233000_push_new_party_to_friends.sql

-- Wann zuletzt Freunde von einer neuen Party dieser Person erfahren haben. Nur intern.
create table private.new_party_pushes (
  host_id uuid primary key references public.profiles(id) on delete cascade,
  pushed_at timestamptz not null default now()
);

revoke all on table private.new_party_pushes from public, anon, authenticated;

-- Ein Fehler wird zur Warnung, die Party bleibt.
create function private.push_new_party() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_name text;
  v_friend uuid;
begin
  begin
    -- Ohne Position steht die Party auf keiner Karte und in keiner Liste.
    if new.lat is null or new.host_id = private.agent_system_account() then
      return null;
    end if;

    select left(btrim(p.firstname), 40) into v_name
    from public.profiles p
    where p.id = new.host_id;
    if coalesce(v_name, '') = '' then
      return null;
    end if;

    insert into private.new_party_pushes as n (host_id) values (new.host_id)
    on conflict (host_id) do update set pushed_at = now()
      where n.pushed_at <= now() - interval '24 hours';
    if not found then
      return null;
    end if;

    for v_friend in
      select case when f.requester_id = new.host_id then f.addressee_id else f.requester_id end
      from public.friendships f
      where f.status = 'accepted'
        and new.host_id in (f.requester_id, f.addressee_id)
    loop
      perform private.queue_push(v_friend, new.host_id, new.id, v_name || ' hat eine Party erstellt');
    end loop;
  exception when others then
    raise warning 'new party push not queued for %: %', new.id, sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function private.push_new_party() from public, anon, authenticated, service_role;

create trigger events_push_new_party
  after insert on public.events
  for each row execute function private.push_new_party();
