-- Running order, boost, private plans, report and reactions.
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
-- 1 is the auctioneer, 2 and 3 own teams, 5 watches, 9 is a stranger.
create function pg_temp.act(n int) returns void language sql as $$
  select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b' || n, false)
$$;
create function pg_temp.snap(room uuid) returns jsonb language sql as $$ select public.room_snapshot(room) $$;

insert into auth.users
select ('00000000-0000-0000-0000-0000000000b' || n)::uuid, 'v' || n || '@example.com',
       jsonb_build_object('full_name', 'Person ' || n)
from unnest(array[1, 2, 3, 5, 9]) n;

set role authenticated;
select pg_temp.act(1);
select public.create_room('Version one') as room \gset
select public.save_rules(:'room', '{"min_teams":2,"squad_min":1,"upcoming":"all"}');
select pg_temp.snap(:'room') -> 'room' ->> 'code' as code \gset
select pg_temp.act(2);
select public.join_room(:'code', 'owner', 'Sethi Strikers', 'SST');
select pg_temp.act(3);
select public.join_room(:'code', 'owner', 'Rao Royals', 'RR');
select pg_temp.act(1);
select public.enable_member(:'room', (x ->> 'id')::uuid, 1200000000)
  from jsonb_array_elements(pg_temp.snap(:'room') -> 'members') x;
select t ->> 'id' as sst from jsonb_array_elements(pg_temp.snap(:'room') -> 'teams') t where t ->> 'name' = 'Sethi Strikers' \gset
select t ->> 'id' as rr from jsonb_array_elements(pg_temp.snap(:'room') -> 'teams') t where t ->> 'name' = 'Rao Royals' \gset
select public.save_player(:'room', null, '{"name":"Zed Last","role":"batter","base_price":2000000}') as zed \gset
select public.save_player(:'room', null, '{"name":"Arjun Verma","role":"batter","base_price":2000000}') as arjun \gset
select public.build_sets(:'room');
select public.order_players(:'room', array[:'zed', :'arjun']::uuid[]);
select public.start_auction(:'room');

-- ORDER-1 ORDER-2: only the auctioneer learns who is next, even with old settings.
select pg_temp.ok(pg_temp.snap(:'room') #>> '{players,0,position}' is not null, 'ORDER-2 host');
select pg_temp.act(2);
select pg_temp.ok(pg_temp.snap(:'room') #>> '{players,0,name}' = 'Arjun Verma'
  and not exists (select 1 from jsonb_array_elements(pg_temp.snap(:'room') -> 'players') p
                   where p -> 'position' is not null), 'ORDER-1');

-- BOOST-1..4
select pg_temp.act(1);
select public.open_lot(:'room') as lot \gset
select pg_temp.act(2);
select pg_temp.fails(format('select public.place_bid(%L, %L, 1000000)', :'room', :'lot'), 'stale_price', 'BOOST-2 small');
select pg_temp.fails(format('select public.place_bid(%L, %L, 2100000)', :'room', :'lot'), 'bad_step', 'BOOST-3 step');
select pg_temp.fails(format('select public.place_bid(%L, %L, 2000000000)', :'room', :'lot'), 'over_purse', 'BOOST-4 purse');
select public.place_bid(:'room', :'lot', 4000000);
select pg_temp.ok((pg_temp.snap(:'room') #>> '{lot,boosted}')::boolean
  and (pg_temp.snap(:'room') #>> '{lot,bids,0,boost}')::boolean, 'BOOST-1 BOOST-5');
select pg_temp.ok((pg_temp.snap(:'room') #>> '{lot,step}')::int > 0, 'BOOST-3 step shown');
select pg_temp.act(3);
select public.place_bid(:'room', :'lot', (pg_temp.snap(:'room') #>> '{lot,next_amount}')::bigint);
select pg_temp.ok(not (pg_temp.snap(:'room') #>> '{lot,boosted}')::boolean, 'BOOST-5 plain bid');

-- PLAN-1..3: private to the team.
select pg_temp.act(2);
select public.set_plan(:'room', :'arjun', false, 7000000, 'Opener', 'must', :'zed');
select public.set_role_targets(:'room', 6, 6, 4, 2);
select pg_temp.fails(format($q$select public.set_plan(%L, %L, false, null, null, 'must', %L)$q$, :'room', :'arjun', :'arjun'), 'bad_request', 'PLAN-2 self backup');
select pg_temp.ok(pg_temp.snap(:'room') #>> '{plans,0,priority}' = 'must'
  and pg_temp.snap(:'room') #>> '{role_targets,batter}' = '6', 'PLAN-1 PLAN-3');
select pg_temp.act(3);
select pg_temp.ok(pg_temp.snap(:'room') -> 'plans' = '[]'::jsonb
  and pg_temp.snap(:'room') ->> 'role_targets' is null, 'PLAN-4 rivals');
select pg_temp.act(1);
select pg_temp.ok(pg_temp.snap(:'room') -> 'plans' = '[]'::jsonb, 'PLAN-4 auctioneer');
select pg_temp.fails(format('select public.set_role_targets(%L, 1, 1, 1, 1)', :'room'), '42501', 'PLAN-4 host write');

-- XLSX-5: the report follows what the reader may see.
select public.confirm_sold(:'room', :'lot');
select pg_temp.ok(jsonb_array_length(public.auction_report(:'room') -> 'points') = 3
  and public.auction_report(:'room') -> 'order' ->> 0 = pg_temp.snap(:'room') #>> '{lot,player}', 'XLSX-5 host');
select pg_temp.act(2);
select pg_temp.ok(jsonb_array_length(public.auction_report(:'room') -> 'points') = 1, 'XLSX-5 own points only');
select pg_temp.act(9);
select pg_temp.fails(format('select public.auction_report(%L)', :'room'), '42501', 'XLSX-5 stranger');
select pg_temp.fails(format($q$select public.react(%L, 'fire')$q$, :'room'), '42501', 'EMOJI-4 stranger');

-- EMOJI-2..5
select pg_temp.act(2);
select public.react(:'room', 'out');
select pg_temp.fails(format($q$select public.react(%L, 'fire')$q$, :'room'), 'too_fast', 'EMOJI-3');
select pg_temp.fails(format($q$select public.react(%L, 'nope')$q$, :'room'), '42501', 'EMOJI-2');
select pg_temp.fails(format('select public.set_reactions(%L, true, true, true)', :'room'), '42501', 'EMOJI-5 host only');
select pg_temp.ok(public.can_hear_reactions('react:' || :'room'), 'EMOJI-4 member hears');
select pg_temp.act(9);
select pg_temp.ok(not public.can_hear_reactions('react:' || :'room'), 'EMOJI-4 outsider');
select pg_temp.act(1);
select public.quiet_team(:'room', :'rr', true);
select pg_temp.act(3);
select pg_temp.fails(format($q$select public.react(%L, 'fire')$q$, :'room'), 'reactions_paused', 'EMOJI-5 paused team');
select pg_temp.act(1);
select public.set_reactions(:'room', false, false, false);
select pg_temp.fails(format($q$select public.react(%L, 'fire')$q$, :'room'), 'reactions_off', 'EMOJI-5 off');
reset role;
select pg_temp.ok((select count(*) = 1 from realtime.messages where topic = 'react:' || :'room'
  and private and payload ->> 'name' = 'Sethi Strikers'), 'EMOJI-1 delivered');
delete from public.rooms;
delete from auth.users;
