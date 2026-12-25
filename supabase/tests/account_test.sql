-- Alerts, name changes and account deletion.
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
-- Signs in as user n, having typed the password `ago` seconds ago.
create function pg_temp.act(n int, ago int default 0) returns void language sql as $$
  select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b' || n, false);
  select set_config('request.jwt.claims', json_build_object('amr', json_build_array(
    json_build_object('method', 'password', 'timestamp', extract(epoch from now())::bigint - ago)))::text, false);
$$;
create function pg_temp.alerts(kind text) returns bigint language sql as $$
  select count(*) from jsonb_array_elements(public.my_alerts()) a where a ->> 'kind' = kind
$$;
create function pg_temp.id(n int) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-0000000000b' || n)::uuid
$$;

insert into auth.users
select pg_temp.id(n), 'b' || n || '@example.com',
       jsonb_build_object('full_name', (array['Host','Vikram','Anita'])[n])
  from generate_series(1, 3) n;

set role authenticated;
select pg_temp.act(1);
select public.create_room('Sunday Smash', null, '{"min_teams":1,"squad_min":1}') as room \gset
select public.create_room('Old Cup', null, '{"min_teams":1,"squad_min":1}') as old \gset
select public.room_snapshot(:'room') -> 'room' ->> 'code' as code \gset
select public.room_snapshot(:'old') -> 'room' ->> 'code' as oldcode \gset
select pg_temp.act(2);
select public.join_room(:'code', 'owner', 'Strikers', 'STR');
select public.join_room(:'oldcode', 'owner', 'Strikers', 'STR');
select pg_temp.act(3);
select public.join_room(:'code', 'owner', 'Royals', 'ROY');

select pg_temp.act(1);
select pg_temp.ok(pg_temp.alerts('request') = 3, 'NOTE-2 requests');
select public.enable_member(:'room', (select (m ->> 'id')::uuid from jsonb_array_elements(
  public.room_snapshot(:'room') -> 'members') m where m ->> 'name' = 'Vikram'));
select public.set_member_status(:'room', (select (m ->> 'id')::uuid from jsonb_array_elements(
  public.room_snapshot(:'room') -> 'members') m where m ->> 'name' = 'Anita'), 'declined');
select public.enable_member(:'old', (select (m ->> 'id')::uuid from jsonb_array_elements(
  public.room_snapshot(:'old') -> 'members') m where m ->> 'name' = 'Vikram'));

select pg_temp.act(3);
select pg_temp.ok(pg_temp.alerts('declined') = 1 and pg_temp.alerts('request') = 0, 'NOTE-2 declined, own only');
select pg_temp.act(2);
select pg_temp.ok(pg_temp.alerts('enabled') = 2, 'NOTE-2 enabled');
select pg_temp.ok((select count(*) = 2 from public.alerts), 'NOTE-7 row security');
select pg_temp.fails('insert into public.alerts (user_id, kind, title, body) values (pg_temp.id(1), ''enabled'', ''x'', ''x'')', '42501', 'NOTE-7 no writes');
select public.mark_alerts_read((select max(id) from public.alerts));
select pg_temp.ok((select count(*) = 0 from public.alerts where read_at is null), 'NOTE-3 read');

-- PROF-1: a new name follows into unfinished auctions.
reset role;
update auth.users set raw_user_meta_data = '{"full_name":"Vikram S"}' where id = pg_temp.id(2);
set role authenticated;
select pg_temp.act(1);
select pg_temp.ok((public.room_snapshot(:'room') -> 'teams' -> 0 ->> 'owner') = 'Vikram S', 'PROF-1 name');

select public.save_player(:'room', null, '{"name":"A","role":"batter","base_price":3000000}');
select public.start_auction(:'room');
select pg_temp.act(2);
select pg_temp.ok(pg_temp.alerts('started') = 1, 'NOTE-2 started');

-- PROF-7: deleting needs a fresh password and no live auction.
select pg_temp.act(1, 3600);
select pg_temp.fails('select public.delete_account()', 'reauth', 'PROF-7 stale sign-in');
select pg_temp.act(1);
select pg_temp.fails('select public.delete_account()', 'live_auction', 'PROF-8 live');

-- Old Cup finishes and is kept; a new unstarted auction is removed.
reset role;
update public.rooms set status = 'finished' where id = :'old';
set role authenticated;
select pg_temp.act(1);
select public.end_auction(:'room');
select public.create_room('Never Started') as fresh \gset
select public.room_snapshot(:'fresh') -> 'room' ->> 'code' as freshcode \gset
select pg_temp.act(3);
select public.join_room(:'freshcode', 'owner', 'Royals', 'ROY');
select pg_temp.act(1);
select public.delete_account();

reset role;
select pg_temp.ok(not exists (select 1 from auth.users where id = pg_temp.id(1)), 'PROF-7 account gone');
select pg_temp.ok(not exists (select 1 from public.profiles where id = pg_temp.id(1)), 'PROF-7 profile gone');
select pg_temp.ok((select count(*) = 2 from public.rooms) and not exists
  (select 1 from public.rooms where id = :'fresh'), 'PROF-8 finished kept, unstarted gone');
set role authenticated;
select pg_temp.act(3);
select pg_temp.ok(pg_temp.alerts('cancelled') = 1, 'PROF-8 told');
select pg_temp.act(2);
select pg_temp.ok(jsonb_array_length(public.my_rooms()) = 2
  and public.my_rooms() -> 0 ->> 'orphaned' = 'true', 'PROF-8 history readable');
select pg_temp.ok(public.room_snapshot(:'old') -> 'me' ->> 'auctioneer' = 'false', 'PROF-8 no auctioneer');

-- A team owner who leaves takes their notes; the team stays.
select public.delete_account();
reset role;
select pg_temp.ok((select count(*) = 0 from public.members where user_id = pg_temp.id(2))
  and exists (select 1 from public.teams where name = 'Strikers'), 'PROF-7 team stays');
set role anon;
reset request.jwt.claim.sub;
select pg_temp.fails('select public.delete_account()', '42501', 'anon delete');
select pg_temp.fails('select public.my_alerts()', '42501', 'anon alerts');
reset role;
delete from auth.users;
delete from public.rooms;
