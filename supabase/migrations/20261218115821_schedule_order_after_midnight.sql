-- Nach Mitternacht duerfen nur noch fruehe Zeiten (vor 12:00) folgen.
do $migration$
declare
  v_fn text := pg_get_functiondef('private.set_party_extras(uuid, jsonb)'::regprocedure);
  v_old constant text := '      if v_last is not null and v_minutes + v_day < v_last then';
begin
  if position(v_old in v_fn) = 0 then raise exception 'set_party_extras: line not found'; end if;
  execute replace(v_fn, v_old, '      if v_day = 1440 and v_minutes >= 720 then
        raise exception ''Der Ablauf muss zeitlich der Reihe nach gehen.'' using errcode = ''check_violation'';
      end if;
' || v_old);
end;
$migration$;
revoke all on function private.set_party_extras(uuid, jsonb) from public, anon, authenticated;
