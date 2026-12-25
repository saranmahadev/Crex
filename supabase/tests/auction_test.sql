-- A whole auction, played through the functions as each role.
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
-- Signs the session in as user 1 (auctioneer), 2..4 (owners), 5 (watcher), 9 (stranger).
create function pg_temp.act(n int) returns void language sql as $$
  select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a' || n, false)
$$;
create function pg_temp.snap(room uuid) returns jsonb language sql as $$ select public.room_snapshot(room) $$;
create function pg_temp.player(room uuid, who text) returns jsonb language sql as $$
  select p from jsonb_array_elements(public.room_snapshot(room) -> 'players') p where p ->> 'name' = who
$$;
create function pg_temp.team(room uuid, who text) returns jsonb language sql as $$
  select t from jsonb_array_elements(public.room_snapshot(room) -> 'teams') t where t ->> 'name' = who
$$;

insert into auth.users
select ('00000000-0000-0000-0000-0000000000a' || n)::uuid, 'u' || n || '@example.com',
       jsonb_build_object('full_name', (array['Host','Vikram','Anita','Priya','Dev','x','x','x','Sam'])[n])
  from generate_series(1, 9) n;

set role authenticated;

-- ROOM-1: a room starts from the custom template.
select pg_temp.act(1);
select public.create_room('Friday Night League', now() + interval '1 day') as room \gset
select pg_temp.ok((pg_temp.snap(:'room') -> 'rules' ->> 'purse')::bigint = 1200000000, 'ROOM-1 purse');
select pg_temp.ok(pg_temp.snap(:'room') -> 'rules' -> 'base_prices'
  = '[3000000,4000000,5000000,7500000,10000000,12500000,15000000,20000000]'::jsonb, 'RULE-3 defaults');
select pg_temp.ok((pg_temp.snap(:'room') -> 'rules' ->> 'open_seconds')::int = 30
  and (pg_temp.snap(:'room') -> 'rules' ->> 'bid_seconds')::int = 15, 'RULE-5 defaults');
select pg_temp.ok(pg_temp.snap(:'room') -> 'rules' ->> 'speaker_only' = 'false', 'FX-5 off to start');
select public.save_rules(:'room', '{"speaker_only":true}');
select pg_temp.ok(pg_temp.snap(:'room') -> 'rules' ->> 'speaker_only' = 'true', 'FX-5 saved');
select public.save_rules(:'room', '{"speaker_only":false}');
select pg_temp.snap(:'room') -> 'room' ->> 'code' as code \gset
select pg_temp.ok(:'code' ~ '^CRX[A-Z0-9]{5}$', 'ROOM-1 code');

-- Tables are closed to the app.
select pg_temp.fails('select * from public.rooms', '42501', 'RLS rooms');
select pg_temp.fails('select * from public.players', '42501', 'RLS players');
select pg_temp.fails('select * from public.point_entries', '42501', 'RLS points');
select pg_temp.fails('select * from public.plans', '42501', 'RLS plans');
select pg_temp.fails('update public.room_pulse set version = 0', '42501', 'RLS pulse');
select pg_temp.fails(format('select app.sell(%L, %L, %L, 1, %L)', :'room', :'room', :'room', 'bought'), '42501', 'helpers private');

-- ROOM-2 and joining.
select pg_temp.act(9);
select pg_temp.fails(format('select public.room_snapshot(%L)', :'room'), '42501', 'ROOM-3 stranger');
select pg_temp.ok((select count(*) = 0 from public.room_pulse), 'RLS pulse hidden from strangers');
select pg_temp.ok(public.join_room('CRXNOPE1', 'owner', 'a', 'a') ->> 'error' = 'bad_code', 'ROOM-2 bad code');

select pg_temp.act(2);
select public.join_room(lower(:'code'), 'owner', 'Sethi Strikers', 'sst', '#3B82C4');
select pg_temp.act(3);
select pg_temp.fails(format($q$select public.join_room(%L, 'owner', 'sethi strikers', 'x')$q$, :'code'), 'name_taken', 'TEAM-1 name');
select public.join_room(:'code', 'owner', 'Rao Royals', 'RR');
select pg_temp.act(4);
select public.join_room(:'code', 'owner', 'Nair Knights', 'NK');

-- ROOM-3: nothing is visible before being enabled.
select pg_temp.ok(pg_temp.snap(:'room') -> 'players' is null and pg_temp.snap(:'room') -> 'rules' is null
  and pg_temp.snap(:'room') -> 'me' ->> 'status' = 'waiting', 'ROOM-3');
select pg_temp.fails(format($q$select public.save_rules(%L, '{}')$q$, :'room'), '42501', 'ROOM-4 owner is not host');

-- ROOM-4, TEAM-2: enable with a purse each.
select pg_temp.act(1);
select (pg_temp.snap(:'room') -> 'members' -> 0 ->> 'id') as m2,
       (pg_temp.snap(:'room') -> 'members' -> 1 ->> 'id') as m3 \gset
select public.enable_member(:'room', :'m2', 100000000);
select public.enable_member(:'room', :'m3');
select public.enable_all(:'room');
select pg_temp.ok((pg_temp.team(:'room', 'Sethi Strikers') ->> 'purse')::bigint = 100000000, 'TEAM-2 own amount');
select pg_temp.ok((pg_temp.team(:'room', 'Rao Royals') ->> 'purse')::bigint = 1200000000, 'TEAM-2 default');
select pg_temp.ok(jsonb_array_length(pg_temp.snap(:'room') -> 'teams') = 3, 'ROOM-5 lobby');
select pg_temp.team(:'room', 'Sethi Strikers') ->> 'id' as sst,
       pg_temp.team(:'room', 'Rao Royals') ->> 'id' as rr,
       pg_temp.team(:'room', 'Nair Knights') ->> 'id' as nk \gset

-- TEAM-3: adjustments need a reason and are a ledger.
select pg_temp.fails(format($q$select public.adjust_points(%L, %L, 5, '')$q$, :'room', :'sst'), 'reason_required', 'TEAM-3 reason');
select public.adjust_points(:'room', :'sst', 1100000000, 'Top up');
select pg_temp.ok((pg_temp.team(:'room', 'Sethi Strikers') ->> 'purse')::bigint = 1200000000, 'TEAM-3 balance');

-- ROOM-8, BID-22: watchers follow and cannot bid.
select pg_temp.act(5);
select pg_temp.ok(jsonb_array_length(public.teams_for_code(:'code')) = 3, 'BID-22 teams for code');
select public.join_room(:'code', 'watcher', team => :'sst');
select pg_temp.act(1);
select public.enable_all(:'room');

-- RULE-1..7: bad rules are refused.
select pg_temp.fails(format($q$select public.save_rules(%L, '{"nonsense":1}')$q$, :'room'), 'bad_rules', 'RULE unknown key');
select pg_temp.fails(format($q$select public.save_rules(%L, '{"squad_min":30}')$q$, :'room'), 'bad_rules', 'RULE-1 min over max');
select pg_temp.fails(format($q$select public.save_rules(%L, '{"ladder":[{"below":5,"step":1}]}')$q$, :'room'), 'bad_rules', 'RULE-4 open end');
select pg_temp.fails(format($q$select public.save_rules(%L, '{"purse":"lots"}')$q$, :'room'), 'bad_rules', 'RULE type');
select public.save_rules(:'room', '{"squad_min":1,"squad_max":3,"foreign_max":1,"min_teams":2}');

-- RULE-9
select public.save_template('Club night', '{"purse":500}');
select pg_temp.ok(public.my_templates() -> 0 -> 'rules' ->> 'purse' = '500', 'RULE-9');

-- POOL-1, POOL-2, POOL-11
select public.save_player(:'room', null, '{"name":"Arjun Verma","role":"batter","base_price":20000000,"marquee":true,"capped":true,"previous_team":"Rao Royals","matches":64,"strike_rate":141.6}') as arjun \gset
select public.save_player(:'room', null, '{"name":"Liam Hart","role":"bowler","base_price":15000000,"overseas":true,"capped":true}') as liam \gset
select pg_temp.fails(format($q$select public.save_player(%L, null, '{"name":"No price","role":"batter"}')$q$, :'room'), 'player_incomplete', 'POOL-1 required');

-- IMP-3..5, IMP-8
select pg_temp.fails(format($q$select public.import_players(%L, '[{"name":"Ok","role":"batter","base_price":3000000},{"name":"Bad","role":"spiner","base_price":3000000}]')$q$, :'room'), 'bad_row_2', 'IMP-5 all or none');
select pg_temp.ok(pg_temp.player(:'room', 'Ok') is null, 'IMP-5 nothing saved');
select pg_temp.fails(format($q$select public.import_players(%L, (select jsonb_agg('{}'::jsonb) from generate_series(1,1001)))$q$, :'room'), 'too_many_rows', 'IMP-8');
select public.import_players(:'room', format(
  '[{"name":"Rohan Kulkarni","role":"allrounder","base_price":10000000,"set":"Stars"},
    {"name":"Kabir Shah","role":"batter","base_price":3000000,"overseas":true},
    {"name":"Parth Menon","role":"keeper","base_price":3000000,"capped":true},
    {"id":%s,"runs":1842}]', to_json(:'arjun'::text))::jsonb) as batch \gset
select pg_temp.ok((pg_temp.player(:'room', 'Arjun Verma') ->> 'runs')::int = 1842, 'IMP-4 update by id');
select pg_temp.ok(pg_temp.player(:'room', 'Rohan Kulkarni') ->> 'set' is not null, 'IMP set column');
-- IMP-7
select public.undo_import(:'room', :'batch');
select pg_temp.ok(pg_temp.player(:'room', 'Kabir Shah') is null and pg_temp.player(:'room', 'Arjun Verma') ->> 'runs' is null, 'IMP-7');
select public.import_players(:'room', '[
  {"name":"Rohan Kulkarni","role":"allrounder","base_price":10000000},
  {"name":"Kabir Shah","role":"batter","base_price":3000000,"overseas":true},
  {"name":"Parth Menon","role":"keeper","base_price":3000000,"capped":true},
  {"name":"Sameer Bose","role":"bowler","base_price":3000000,"bowling":"Leg spin"}]');
select pg_temp.player(:'room', 'Rohan Kulkarni') ->> 'id' as rohan,
       pg_temp.player(:'room', 'Kabir Shah') ->> 'id' as kabir,
       pg_temp.player(:'room', 'Parth Menon') ->> 'id' as parth,
       pg_temp.player(:'room', 'Sameer Bose') ->> 'id' as sameer \gset

-- POOL-4..7, POOL-12..14
select public.build_sets(:'room');
select pg_temp.ok((select string_agg(s ->> 'name', ',' order by (s ->> 'position')::int) from jsonb_array_elements(pg_temp.snap(:'room') -> 'sets') s)
  = 'Marquee,Wicketkeepers,Uncapped all-rounders,Uncapped spinners,Foreign', 'POOL-4 sets');
select public.save_set(:'room', null, 'Late') as late \gset
select public.order_players(:'room', array[:'sameer']::uuid[], :'late');
select pg_temp.ok(pg_temp.player(:'room', 'Sameer Bose') ->> 'set' = :'late', 'POOL-5 move');
select public.delete_set(:'room', :'late');
select pg_temp.ok(pg_temp.player(:'room', 'Sameer Bose') ->> 'set' is null, 'POOL-5 delete set');
select public.shuffle(:'room', 'within');
select public.shuffle(:'room', 'sets');
select public.lock_order(:'room', true);
select pg_temp.fails(format($q$select public.shuffle(%L, 'within')$q$, :'room'), 'order_locked', 'POOL-7');
select pg_temp.fails(format($q$select public.build_sets(%L)$q$, :'room'), 'order_locked', 'POOL-7 build');
select public.lock_order(:'room', false);
select public.shuffle(:'room', 'all');
select pg_temp.ok(jsonb_array_length(pg_temp.snap(:'room') -> 'sets') = 1, 'POOL-6 whole table');
-- A known order for the rest of the test.
select public.order_players(:'room', array[:'arjun', :'liam', :'rohan', :'kabir', :'parth', :'sameer']::uuid[]);
select public.bulk_edit_players(:'room', array[:'parth', :'sameer']::uuid[], '{"base_price":4000000}');
select pg_temp.ok((pg_temp.player(:'room', 'Parth Menon') ->> 'base_price')::int = 4000000, 'POOL-14');
select pg_temp.fails(format($q$select public.bulk_edit_players(%L, array[%L]::uuid[], '{"name":"x"}')$q$, :'room', :'parth'), 'bad_request', 'POOL-14 fields');

-- RTM-1: retention comes out of the purse and the card limit.
select public.retain_player(:'room', :'sameer', :'nk', 40000000);
select pg_temp.ok((pg_temp.team(:'room', 'Nair Knights') ->> 'purse')::bigint = 1160000000
  and (pg_temp.team(:'room', 'Nair Knights') ->> 'rtm_left')::int = 5, 'RTM-1 RTM-2');

-- POOL-8, TEAM-5: what a team sees follows the rules.
select public.save_rules(:'room', '{"upcoming":"none","show_purses":false}');
select pg_temp.act(2);
select pg_temp.ok(pg_temp.player(:'room', 'Arjun Verma') -> 'position' is null, 'POOL-8 order hidden');
select pg_temp.ok(pg_temp.team(:'room', 'Rao Royals') ->> 'purse' is null
  and pg_temp.team(:'room', 'Sethi Strikers') ->> 'purse' is not null, 'TEAM-5 purses');
select pg_temp.ok(pg_temp.snap(:'room') -> 'members' = '[]'::jsonb, 'members are for the auctioneer');

-- BID-13..16, private to the team.
select public.set_plan(:'room', :'arjun', true, 70000000, 'Opener');
select pg_temp.ok(jsonb_array_length(pg_temp.snap(:'room') -> 'plans') = 1, 'BID-14 own plan');
select pg_temp.act(1);
select pg_temp.ok(pg_temp.snap(:'room') -> 'plans' = '[]'::jsonb, 'BID-15 host cannot read plans');
select public.save_rules(:'room', '{"upcoming":"set","show_purses":true}');
select pg_temp.act(3);
select pg_temp.ok(pg_temp.snap(:'room') -> 'plans' = '[]'::jsonb, 'BID-16 rivals cannot read plans');
select pg_temp.act(5);
select pg_temp.ok(jsonb_array_length(pg_temp.snap(:'room') -> 'plans') = 1, 'BID-22 watcher sees the team plan');
select pg_temp.fails(format($q$select public.set_plan(%L, %L, true)$q$, :'room', :'liam'), '42501', 'BID-22 watcher cannot write');

-- CTRL-17: practice leaves no trace.
select pg_temp.act(1);
select public.start_practice(:'room');
select public.open_lot(:'room') as lot \gset
select public.place_bid(:'room', :'lot', 20000000, :'sst');
select public.confirm_sold(:'room', :'lot');
select pg_temp.fails(format('select public.end_auction(%L)', :'room'), 'practising', 'CTRL-17 no finish');
select public.end_practice(:'room');
select pg_temp.ok(pg_temp.snap(:'room') -> 'room' ->> 'status' = 'lobby'
  and pg_temp.player(:'room', 'Arjun Verma') ->> 'status' = 'waiting'
  and (pg_temp.team(:'room', 'Sethi Strikers') ->> 'purse')::bigint = 1200000000
  and pg_temp.snap(:'room') -> 'lot' = 'null'::jsonb, 'CTRL-17 restored');

-- SALE-1
select public.start_auction(:'room');
select pg_temp.fails(format('select public.start_auction(%L)', :'room'), 'already_started', 'SALE-1 twice');
select public.open_lot(:'room') as lot \gset
select pg_temp.ok(pg_temp.snap(:'room') -> 'lot' ->> 'player' = :'arjun', 'SALE-1 next in order');
select pg_temp.fails(format('select public.open_lot(%L)', :'room'), 'player_up', 'SALE-1 one at a time');
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'ends_at')::timestamptz > clock_timestamp() + interval '28 seconds', 'SALE-7 opening clock');

-- SALE-3..6
select pg_temp.act(2);
select pg_temp.fails(format('select public.place_bid(%L, %L, 1, null)', :'room', :'lot'), 'stale_price', 'SALE-4 low');
select pg_temp.fails(format('select public.place_bid(%L, %L, 30000000)', :'room', :'lot'), 'stale_price', 'SALE-11 jump off');
select pg_temp.fails(format('select public.place_bid(%L, %L, 20000000, %L)', :'room', :'lot', :'rr'), '42501', 'bids only for own team');
select public.place_bid(:'room', :'lot', 20000000);
select pg_temp.fails(format('select public.place_bid(%L, %L, 22000000)', :'room', :'lot'), 'leading', 'SALE-5');
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'ends_at')::timestamptz < clock_timestamp() + interval '16 seconds', 'SALE-7 bid clock');
select pg_temp.act(3);
select pg_temp.fails(format('select public.place_bid(%L, %L, 20000000)', :'room', :'lot'), 'stale_price', 'SALE-4 second at same price');
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'next_amount')::bigint = 22000000, 'RULE-4 ladder');
select public.place_bid(:'room', :'lot', 22000000);
select pg_temp.act(5);
select pg_temp.fails(format('select public.place_bid(%L, %L, 24000000)', :'room', :'lot'), '42501', 'BID-22 watcher cannot bid');

-- SALE-12: blind bidding hides the leader.
select pg_temp.act(1);
select pg_temp.fails(format($q$select public.save_rules(%L, '{"show_leader":false}')$q$, :'room'), 'between_players', 'RULE-8 not mid player');
reset role;
update public.rooms set rules = rules || '{"show_leader":false}' where id = :'room';
set role authenticated;
select pg_temp.act(1);
select pg_temp.act(2);
select pg_temp.ok(pg_temp.snap(:'room') -> 'lot' ->> 'leader' is null
  and (pg_temp.snap(:'room') -> 'lot' ->> 'has_leader')::boolean, 'SALE-12');
select pg_temp.act(1);
reset role;
update public.rooms set rules = rules || '{"show_leader":true}' where id = :'room';
set role authenticated;
select pg_temp.act(1);

-- TEAM-4: cannot take points committed to the leading bid.
select pg_temp.fails(format($q$select public.adjust_points(%L, %L, -1190000000, 'x')$q$, :'room', :'rr'), 'below_commitment', 'TEAM-4');

-- CTRL-1..4
select public.pause_auction(:'room');
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'remaining_ms')::int > 0 and pg_temp.snap(:'room') -> 'lot' ->> 'ends_at' is null, 'CTRL-1 pause');
select pg_temp.act(2);
select pg_temp.fails(format('select public.place_bid(%L, %L, 24000000)', :'room', :'lot'), 'paused', 'CTRL-1 no bids');
select pg_temp.act(1);
select public.add_time(:'room', :'lot', 10);
select public.reset_clock(:'room', :'lot');
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'remaining_ms')::int = 15000, 'CTRL-2 reset');
select public.resume_auction(:'room');
select pg_temp.ok(pg_temp.snap(:'room') -> 'lot' ->> 'ends_at' is not null, 'CTRL-1 resume');
select public.close_bidding(:'room', :'lot');
select pg_temp.act(2);
select pg_temp.fails(format('select public.place_bid(%L, %L, 24000000)', :'room', :'lot'), 'time_up', 'CTRL-3');
select pg_temp.act(1);
select public.add_time(:'room', :'lot', 15);
select pg_temp.act(2);
select public.place_bid(:'room', :'lot', 24000000);
select pg_temp.act(1);
select public.undo_bid(:'room', :'lot');
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'price')::bigint = 22000000
  and pg_temp.snap(:'room') -> 'lot' ->> 'leader' = :'rr', 'CTRL-4');

-- POOL-12: base price is locked while there are bids, other fields are not.
select pg_temp.fails(format($q$select public.save_player(%L, %L, '{"base_price":1}')$q$, :'room', :'arjun'), 'price_locked', 'POOL-12 locked');
select public.save_player(:'room', :'arjun', '{"batting":"Right hand"}');
select pg_temp.fails(format($q$select public.delete_players(%L, array[%L]::uuid[])$q$, :'room', :'arjun'), 'player_on_block', 'POOL-13 on block');

-- A deadline that has passed refuses the bid (SALE-4, server clock).
reset role;
update public.lots set ends_at = clock_timestamp() - interval '1 second' where id = :'lot';
set role authenticated;
select pg_temp.act(2);
select pg_temp.fails(format('select public.place_bid(%L, %L, 24000000)', :'room', :'lot'), 'time_up', 'SALE-7 late bid');
select pg_temp.fails(format('select public.confirm_sold(%L, %L)', :'room', :'lot'), '42501', 'SALE-8 only the auctioneer');

-- RTM-3..6: Sethi leads Arjun, whose previous team is Rao Royals.
select pg_temp.act(1);
select public.add_time(:'room', :'lot', 20);
select pg_temp.act(2);
select public.place_bid(:'room', :'lot', 24000000);
select pg_temp.act(1);
select pg_temp.ok(public.confirm_sold(:'room', :'lot') = 'rtm', 'RTM-3 asked');
select pg_temp.fails(format('select public.confirm_sold(%L, %L)', :'room', :'lot'), 'rtm_pending', 'RTM-6 waits');
select pg_temp.act(4);
select pg_temp.fails(format('select public.rtm_decide(%L, %L, true)', :'room', :'lot'), '42501', 'RTM-3 only that team');
select pg_temp.act(3);
select public.rtm_decide(:'room', :'lot', true);
select pg_temp.act(2);
select public.rtm_raise(:'room', :'lot', 50000000);
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'price')::bigint = 50000000, 'RTM-4 raised');
select pg_temp.fails(format('select public.rtm_raise(%L, %L, 60000000)', :'room', :'lot'), 'bad_request', 'RTM-4 only once');
select pg_temp.act(3);
select public.rtm_match(:'room', :'lot', true);
select pg_temp.act(1);
select pg_temp.ok(public.confirm_sold(:'room', :'lot') = 'sold', 'RTM-5');
select pg_temp.ok(pg_temp.player(:'room', 'Arjun Verma') ->> 'team' = :'rr'
  and pg_temp.player(:'room', 'Arjun Verma') ->> 'acquired' = 'rtm'
  and (pg_temp.team(:'room', 'Rao Royals') ->> 'purse')::bigint = 1150000000
  and (pg_temp.team(:'room', 'Rao Royals') ->> 'rtm_left')::int = 5, 'RTM-5 SALE-9 balances');

-- CTRL-7, CTRL-8: reverse, correct and assign keep the ledger right.
select public.reverse_sale(:'room', :'arjun');
select pg_temp.ok((pg_temp.team(:'room', 'Rao Royals') ->> 'purse')::bigint = 1200000000
  and (pg_temp.team(:'room', 'Rao Royals') ->> 'rtm_left')::int = 6, 'CTRL-7 refund');
select public.assign_player(:'room', :'arjun', :'sst', 30000000);
select public.correct_sale(:'room', :'arjun', :'rr', 25000000);
select pg_temp.ok((pg_temp.team(:'room', 'Sethi Strikers') ->> 'purse')::bigint = 1200000000
  and (pg_temp.team(:'room', 'Rao Royals') ->> 'purse')::bigint = 1175000000, 'CTRL-8 CTRL-16');
select pg_temp.fails(format($q$select public.delete_players(%L, array[%L]::uuid[])$q$, :'room', :'arjun'), 'player_sold', 'POOL-13 sold');

-- CTRL-5, CTRL-6, CTRL-9, CTRL-10
select public.open_lot(:'room', :'liam') as lot \gset
select public.place_bid(:'room', :'lot', 15000000, :'sst');
select public.hold_lot(:'room', :'lot');
select pg_temp.ok(pg_temp.player(:'room', 'Liam Hart') ->> 'status' = 'held', 'CTRL-5');
select public.recall_player(:'room', :'liam', true) as lot \gset
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'price')::bigint = 15000000
  and pg_temp.snap(:'room') -> 'lot' ->> 'leader' = :'sst', 'CTRL-6 from last bid');
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' -> 'bids' -> 0 ->> 'by_auctioneer')::boolean, 'CTRL-10 marked');
select public.confirm_sold(:'room', :'lot');

-- SALE-6: foreign limit, then squad and purse limits.
select public.open_lot(:'room', :'kabir') as lot \gset
select pg_temp.act(2);
select pg_temp.ok(pg_temp.snap(:'room') -> 'lot' ->> 'blocked' = 'foreign_limit', 'BID-4 reason');
select pg_temp.fails(format('select public.place_bid(%L, %L, 3000000)', :'room', :'lot'), 'foreign_limit', 'SALE-6 foreign');
-- CTRL-13
select pg_temp.act(1);
select public.freeze_team(:'room', :'rr', true);
select pg_temp.act(3);
select pg_temp.fails(format('select public.place_bid(%L, %L, 3000000)', :'room', :'lot'), 'frozen', 'CTRL-13');
select pg_temp.act(1);
select public.freeze_team(:'room', :'rr', false);
reset role;
update public.rooms set rules = rules || '{"price_cap_on":true,"price_cap":2000000}' where id = :'room';
set role authenticated;
select pg_temp.act(1);
select pg_temp.act(3);
select pg_temp.fails(format('select public.place_bid(%L, %L, 3000000)', :'room', :'lot'), 'over_cap', 'RULE-7');
select pg_temp.act(1);
reset role;
update public.rooms set rules = rules || '{"price_cap_on":false,"squad_min":3}' where id = :'room';
set role authenticated;
select pg_temp.act(1);
select public.adjust_points(:'room', :'nk', -1154000000, 'Penalty');
select pg_temp.act(4);
-- Nair has 6,000,000: one retained player, so 1 more is held back at the lowest base price.
select pg_temp.ok((pg_temp.team(:'room', 'Nair Knights') ->> 'max_bid')::bigint = 3000000, 'RULE-6 reserve');
select public.place_bid(:'room', :'lot', 3000000);
select pg_temp.act(1);
select public.hammer_call(:'room', :'lot');
select pg_temp.ok(pg_temp.snap(:'room') -> 'lot' ->> 'hammer_call' = '1', 'SALE-7 going once');
select public.mark_unsold(:'room', :'lot');

-- POOL-10: a late player joins the running auction.
select public.save_player(:'room', null, '{"name":"Late Entry","role":"bowler","base_price":3000000}') as late_player \gset
select pg_temp.ok(pg_temp.player(:'room', 'Late Entry') ->> 'status' = 'waiting', 'POOL-10');
select public.delete_players(:'room', array[:'late_player']::uuid[]);

-- CTRL-9, CTRL-15
select public.save_rules(:'room', '{"squad_max":4}');
select pg_temp.fails(format($q$select public.save_rules(%L, '{"rtm_limit":2}')$q$, :'room'), 'before_start_only', 'RULE-8 before start only');
select public.withdraw_player(:'room', :'parth');
select pg_temp.ok(pg_temp.player(:'room', 'Parth Menon') ->> 'status' = 'withdrawn', 'CTRL-9');
-- SALE-10
select public.start_break(:'room', 5);
select pg_temp.ok(pg_temp.snap(:'room') -> 'room' ->> 'break_ends_at' is not null, 'SALE-10');
select public.resume_auction(:'room');
-- CTRL-14, CTRL-12, BID-11
select public.announce(:'room', 'Ten minutes left');
select pg_temp.act(2);
select pg_temp.ok((pg_temp.snap(:'room') -> 'events' -> 0 ->> 'message') = 'Ten minutes left', 'CTRL-14');
select pg_temp.ok(exists (select 1 from jsonb_array_elements(pg_temp.snap(:'room') -> 'events') e
  where e ->> 'kind' = 'reversed' and (e ->> 'override')::boolean), 'CTRL-12 overrides visible');
select pg_temp.ok((select bool_and(p ->> 'team' = :'sst') from jsonb_array_elements(pg_temp.snap(:'room') -> 'points') p), 'TEAM-6 own history only');

-- BID-19, CTRL-11
select public.set_shortlist(:'room', array[:'kabir']::uuid[]);
select pg_temp.act(1);
select pg_temp.ok(pg_temp.snap(:'room') -> 'shortlist' -> 0 ->> 'player' = :'kabir', 'BID-19');
select public.start_accelerated(:'room', array[:'kabir']::uuid[]);
select public.open_lot(:'room', :'kabir') as lot \gset
select pg_temp.ok((pg_temp.snap(:'room') -> 'lot' ->> 'ends_at')::timestamptz < clock_timestamp() + interval '16 seconds', 'CTRL-11 short clock');
select public.mark_unsold(:'room', :'lot');

-- ROOM-6: suspend and replace an owner; the squad and purse stay with the team.
select public.set_member_status(:'room', :'m2', 'suspended');
select pg_temp.act(2);
select pg_temp.ok(pg_temp.snap(:'room') -> 'players' is null, 'ROOM-6 suspended sees nothing');
select pg_temp.fails(format($q$select public.set_plan(%L, %L, true)$q$, :'room', :'liam'), '42501', 'ROOM-6 suspended');
select pg_temp.act(1);
select public.set_member_status(:'room', :'m2', 'removed');
select pg_temp.act(2);
select pg_temp.ok(pg_temp.snap(:'room') -> 'me' ->> 'status' = 'removed' and pg_temp.snap(:'room') -> 'players' is null and pg_temp.snap(:'room') -> 'teams' is null, 'ROOM-6 removed sees only that');
select pg_temp.ok(not exists (select 1 from jsonb_array_elements(public.my_rooms()) r where r ->> 'id' = :'room'), 'ROOM-6 gone from home');
select pg_temp.act(9);
select public.join_room(:'code', 'owner', 'Sam XI', 'SAM');
select pg_temp.act(1);
select (select m ->> 'id' from jsonb_array_elements(pg_temp.snap(:'room') -> 'members') m where m ->> 'name' = 'Sam') as m9 \gset
select public.enable_member(:'room', :'m9', null, :'sst');
select pg_temp.act(9);
select pg_temp.ok(pg_temp.snap(:'room') -> 'me' ->> 'team' = :'sst'
  and (pg_temp.team(:'room', 'Sethi Strikers') ->> 'purse')::bigint = 1185000000
  and pg_temp.player(:'room', 'Liam Hart') ->> 'team' = :'sst', 'ROOM-6 takes over');

-- RESULT-6, ROOM-7
select pg_temp.act(1);
select public.end_auction(:'room');
select pg_temp.ok(pg_temp.snap(:'room') -> 'room' ->> 'status' = 'finished', 'ROOM-7 end');
select pg_temp.fails(format('select public.open_lot(%L)', :'room'), 'not_live', 'finished is final');
select public.reopen_auction(:'room');
select pg_temp.ok(pg_temp.snap(:'room') -> 'room' ->> 'status' = 'live', 'RESULT-6');
select pg_temp.fails(format('select public.cancel_room(%L)', :'room'), 'already_started', 'ROOM-7 cancel');
select public.create_room('Cancelled one') as other \gset
select public.set_room_access(:'other', true);
select pg_temp.snap(:'other') -> 'room' ->> 'code' as othercode \gset
select pg_temp.act(3);
select pg_temp.fails(format($q$select public.join_room(%L, 'owner', 'x', 'x')$q$, :'othercode'), 'room_locked', 'ROOM-2 lock');
select pg_temp.act(1);
select public.cancel_room(:'other');
select pg_temp.ok(jsonb_array_length(public.my_rooms()) = 1, 'RESULT-4 cancelled rooms are hidden');

-- Too many wrong codes are refused.
select pg_temp.act(5);
do $$ begin for i in 1..10 loop perform public.join_room('CRXWRONG', 'owner', 'x', 'x'); end loop; end $$;
select pg_temp.ok(public.join_room(:'code', 'owner', 'x', 'x') ->> 'error' = 'rate_limited', 'ROOM-2 rate limit');

-- Signed out, nothing works.
set role anon;
reset request.jwt.claim.sub;
select pg_temp.fails(format('select public.room_snapshot(%L)', :'room'), '42501', 'anon snapshot');
select pg_temp.fails($q$select public.create_room('x')$q$, '42501', 'anon create');
reset role;

-- Deleting from the dashboard cleans up too: only finished auctions remain.
delete from auth.users;
select pg_temp.ok((select count(*) = 0 from public.rooms where status <> 'finished')
  and (select count(*) = 0 from public.members) and (select count(*) = 0 from public.alerts)
  and not exists (select 1 from public.rooms
    where auctioneer <> '00000000-0000-0000-0000-000000000000'), 'ACCOUNT cleanup');
delete from public.rooms;
