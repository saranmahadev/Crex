-- Calls: who may join, what the auctioneer controls, who hears a signal.
create function pg_temp.ok(cond boolean, label text) returns void language plpgsql as $$
begin
  if cond is not true then raise exception '% failed', label; end if;
end $$;
create function pg_temp.fails(q text, code text, label text) returns void language plpgsql as $$
begin
  begin
    execute q;
  exception when others then
    if sqlerrm = code or sqlstate = code then return; end if;
    raise exception '%: expected %, got % %', label, code, sqlstate, sqlerrm;
  end;
  raise exception '%: allowed: %', label, q;
end $$;
create function pg_temp.id(n int) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-000000000' || (200 + n))::uuid
$$;
create function pg_temp.act(n int) returns void language sql as $$
  select set_config('request.jwt.claim.sub', pg_temp.id(n)::text, false)
$$;
create function pg_temp.state() returns jsonb language sql as $$
  select public.call_state(current_setting('crex.room')::uuid)
$$;
create function pg_temp.person(n int) returns jsonb language sql as $$
  select x from jsonb_array_elements(pg_temp.state() -> 'people') x
   where x ->> 'user' = pg_temp.id(n)::text
$$;
create function pg_temp.hears(topic text) returns bigint language sql as $$
  select set_config('realtime.topic', topic, false);
  select count(*) from realtime.messages m where m.topic = hears.topic
$$;

-- 1 is the auctioneer, 2 to 11 own teams, 12 watches, 13 is a stranger.
insert into auth.users
select pg_temp.id(n), 'c' || n || '@example.com', jsonb_build_object('full_name', 'Caller ' || n)
  from generate_series(1, 13) n;

set role authenticated;
select pg_temp.act(1);
select public.create_room('Call Night', null, '{"max_teams":12,"min_teams":1}') as room \gset
select set_config('crex.room', :'room', false);
select public.room_snapshot(:'room') -> 'room' ->> 'code' as code \gset
do $do$
declare n int; code text; room uuid := current_setting('crex.room')::uuid;
begin
  code := public.room_snapshot(room) -> 'room' ->> 'code';
  for n in 2..11 loop
    perform pg_temp.act(n);
    perform public.join_room(code, 'owner', 'Team ' || n, 'T' || n);
  end loop;
  perform pg_temp.act(1);
  perform public.enable_member(room, (m ->> 'id')::uuid)
    from jsonb_array_elements(public.room_snapshot(room) -> 'members') m;
  perform pg_temp.act(12);
  perform public.join_room(code, 'watcher', team =>
    (select (t ->> 'id')::uuid from jsonb_array_elements(public.teams_for_code(code)) t limit 1));
  perform pg_temp.act(1);
  perform public.enable_member(room, (m ->> 'id')::uuid)
    from jsonb_array_elements(public.room_snapshot(room) -> 'members') m
   where m ->> 'status' = 'waiting';
end $do$;

select pg_temp.ok(pg_temp.state() ->> 'on' = 'false', 'CALL-1 off to start');
select pg_temp.act(2);
select pg_temp.fails(format('select public.call_start(%L)', :'room'), '42501', 'CALL-1 host only');
select pg_temp.fails(format('select public.call_join(%L)', :'room'), 'call_over', 'CALL-1 nothing to join');
select pg_temp.act(13);
select pg_temp.fails(format('select public.call_state(%L)', :'room'), '42501', 'CALL-3 stranger');
select pg_temp.fails('select * from public.call_people', '42501', 'CALL-3 rows closed');

select pg_temp.act(1);
select public.call_start(:'room');
select pg_temp.ok(pg_temp.state() ->> 'mode' = 'voice'
  and pg_temp.state() ->> 'muted_on_join' = 'true'
  and pg_temp.state() ->> 'watchers_allowed' = 'false', 'CALL-2 defaults');
select pg_temp.act(13);
select pg_temp.fails(format('select public.call_join(%L)', :'room'), '42501', 'CALL-3 stranger join');
select pg_temp.act(12);
select pg_temp.fails(format('select public.call_join(%L)', :'room'), 'call_watchers', 'CALL-3 watchers off');
select pg_temp.act(1);
select public.call_end(:'room');
select public.call_start(:'room', 'voice', true, true, true);

select pg_temp.act(1); select public.call_join(:'room', true, true);
select pg_temp.act(12); select public.call_join(:'room');
do $do$
begin
  for n in 2..9 loop
    perform pg_temp.act(n);
    perform public.call_join(current_setting('crex.room')::uuid);
  end loop;
end $do$;
select pg_temp.ok(jsonb_array_length(pg_temp.state() -> 'people') = 10, 'CALL-4 ten');
select pg_temp.act(10);
select public.call_join(:'room');
select pg_temp.ok(jsonb_array_length(pg_temp.state() -> 'people') = 10
  and pg_temp.person(12) is null and pg_temp.person(10) is not null, 'CALL-4 team takes the watcher place');
select pg_temp.act(11);
select pg_temp.fails(format('select public.call_join(%L)', :'room'), 'call_full', 'CALL-4 full');
select pg_temp.ok(pg_temp.state() -> 'away' @> '["Team 11"]', 'CALL-4 not on the call');

-- Signals reach one person.
select pg_temp.act(2);
select public.call_signal(:'room', pg_temp.id(3), 'offer', '{"sdp":"x"}');
select pg_temp.fails(format('select public.call_signal(%L, %L, %L, %L)', :'room', pg_temp.id(11), 'offer', '{}'), 'call_over', 'CALL-19 not on the call');
select pg_temp.fails(format('select public.call_signal(%L, %L, %L, %L)', :'room', pg_temp.id(3), 'shout', '{}'), '42501', 'CALL-19 kind');
select pg_temp.fails(format('select realtime.send(%L, %L, %L, true)', '{}', 'signal', 'x'), '42501', 'CALL-19 no direct send');
select pg_temp.ok(pg_temp.hears('signal:' || :'room' || ':' || pg_temp.id(3)) = 0, 'CALL-19 others hear nothing');
select pg_temp.act(3);
select pg_temp.ok(pg_temp.hears('signal:' || :'room' || ':' || pg_temp.id(3)) = 1, 'CALL-19 recipient');
reset role;
select pg_temp.ok((select payload ->> 'from' = pg_temp.id(2)::text from realtime.messages
  where event = 'signal'), 'CALL-19 sender from the server');
set role authenticated;
select pg_temp.act(13);
select pg_temp.ok(pg_temp.hears('call:' || :'room') = 0, 'CALL-19 stranger');

-- Only one phone picks the speaker.
select pg_temp.act(2);
select pg_temp.fails(format('select public.call_speaker(%L, %L)', :'room', pg_temp.id(2)), '42501', 'CALL-10 not the leader');
select pg_temp.act(1);
select public.call_speaker(:'room', pg_temp.id(2));
select pg_temp.ok(pg_temp.state() ->> 'speaker' = pg_temp.id(2)::text, 'CALL-10 speaker');

-- The auctioneer's controls.
select pg_temp.act(2);
select public.call_beat(:'room', true, true, true, true);
select pg_temp.ok(pg_temp.person(2) ->> 'hand' = 'true' and pg_temp.person(2) ->> 'save_data' = 'true', 'CALL-18 hand');
select pg_temp.fails(format('select public.call_moderate(%L, %L, %L)', :'room', pg_temp.id(3), 'mute'), '42501', 'CALL-15 host only');
select pg_temp.act(1);
select public.call_moderate(:'room', pg_temp.id(2), 'lower_hand');
select public.call_moderate(:'room', pg_temp.id(2), 'block_mic');
select public.call_moderate(:'room', pg_temp.id(2), 'camera_off');
select pg_temp.ok(pg_temp.person(2) ->> 'hand' = 'false' and pg_temp.person(2) ->> 'mic' = 'false'
  and pg_temp.person(2) ->> 'cam' = 'false' and pg_temp.person(2) ->> 'mutes' = '1', 'CALL-15 block');
select pg_temp.act(2);
select public.call_beat(:'room', true, false, false, false);
select pg_temp.ok(pg_temp.person(2) ->> 'mic' = 'false', 'CALL-15 stays blocked');
select pg_temp.act(1);
select public.call_moderate(:'room', pg_temp.id(2), 'ask');
select pg_temp.ok(pg_temp.person(2) ->> 'asks' = '1' and pg_temp.person(2) ->> 'mic_blocked' = 'false'
  and pg_temp.person(2) ->> 'mic' = 'false', 'CALL-16 asked, still muted');
select public.call_moderate(:'room', null, 'mute_all');
select pg_temp.ok(pg_temp.person(1) ->> 'mic' = 'true' and pg_temp.person(3) ->> 'mutes' = '1', 'CALL-15 mute all');
select public.call_moderate(:'room', pg_temp.id(3), 'remove');
select pg_temp.ok(pg_temp.person(3) is null
  and jsonb_array_length(pg_temp.state() -> 'removed_people') = 1, 'CALL-17 removed');
select pg_temp.act(3);
select pg_temp.ok(pg_temp.state() ->> 'removed' = 'true', 'CALL-17 told');
select pg_temp.fails(format('select public.call_join(%L)', :'room'), 'call_removed', 'CALL-17 stays out');
select pg_temp.act(1);
select public.call_moderate(:'room', pg_temp.id(3), 'readmit');
select pg_temp.act(3);
select public.call_join(:'room');

-- A rejoin gets a new session; leaving drops out.
select (pg_temp.person(3) ->> 'session')::bigint as first \gset
select pg_temp.ok(public.call_join(:'room') > :first, 'CALL-21 new session');
select public.call_leave(:'room');
select pg_temp.ok(pg_temp.person(3) is null, 'CALL-14 left');

select pg_temp.act(1);
select public.call_mode(:'room', 'all');
select pg_temp.ok(pg_temp.state() ->> 'mode' = 'all', 'CALL-2 mode');
select public.cancel_room(:'room');
reset role;
select pg_temp.ok((select ended_at is not null from public.calls), 'CALL-1 ends with the auction');
delete from public.rooms;
delete from auth.users;
delete from realtime.messages;
