-- Rollback für 20261207215701_add_friends_and_saved_parties.sql: keine Freunde, keine gemerkten
-- Partys, keine Profil- und Suchfunktionen mehr. Alle Freundschaften und gemerkten Partys gehen
-- dabei verloren. block_user ist danach wieder die Fassung ohne Freundschaften.

drop function public.get_saved_parties();
drop function public.search_people(text);
drop function public.get_friends(uuid);
drop function public.get_profile_parties(uuid, text);
drop function public.get_profile(uuid);
drop function public.get_my_join_requests();
drop function public.get_friend_requests();
drop function public.remove_friendship(uuid);
drop function public.accept_friend_request(uuid);
drop function public.send_friend_request(uuid);
drop function private.friendship_state(uuid, uuid);
drop function private.are_friends(uuid, uuid);

drop table public.friendships;
drop table public.saved_parties;

create or replace function public.block_user(p_user_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Nicht angemeldet.' using errcode = '42501';
  end if;

  if p_user_id = v_uid then
    raise exception 'Du kannst dich nicht selbst blockieren.' using errcode = '22023';
  end if;

  if p_user_id = private.agent_system_account() then
    raise exception 'areuout kannst du nicht blockieren.' using errcode = '22023';
  end if;

  if not exists (select 1 from public.profiles p where p.id = p_user_id) then
    raise exception 'Diese Person gibt es nicht mehr.' using errcode = 'P0002';
  end if;

  perform pg_advisory_xact_lock(hashtext('join_requests:' || least(v_uid, p_user_id)::text));
  perform pg_advisory_xact_lock(hashtext('join_requests:' || greatest(v_uid, p_user_id)::text));

  insert into public.blocks (blocker_id, blocked_id)
  values (v_uid, p_user_id)
  on conflict (blocker_id, blocked_id) do nothing;

  delete from public.join_requests jr
  using public.events e
  where e.id = jr.event_id
    and ((jr.user_id = p_user_id and e.host_id = v_uid)
      or (jr.user_id = v_uid and e.host_id = p_user_id));

  delete from public.rsvps r
  using public.events e
  where e.id = r.event_id
    and ((r.user_id = p_user_id and e.host_id = v_uid)
      or (r.user_id = v_uid and e.host_id = p_user_id))
    and private.party_visible_until(e.event_date, e.ends_at) > now();

  delete from private.invite_opens io
  using public.events e
  where e.id = io.event_id
    and ((io.user_id = p_user_id and e.host_id = v_uid)
      or (io.user_id = v_uid and e.host_id = p_user_id))
    and private.party_visible_until(e.event_date, e.ends_at) > now();
end;
$$;
