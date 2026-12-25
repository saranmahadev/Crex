-- The live auction: the block, bidding, the clock, sales and overrides.
-- The server's clock decides every deadline.

create function app.step(rules jsonb, price bigint) returns bigint language sql immutable as $$
  select (e.value ->> 'step')::bigint
    from jsonb_array_elements(rules -> 'ladder') with ordinality e(value, i)
   where e.value ->> 'below' is null or price < (e.value ->> 'below')::bigint
   order by e.i limit 1
$$;

create function app.next_amount(r public.rooms, l public.lots) returns bigint language sql immutable as $$
  select case when l.price is null then l.base_price
              else l.price + app.step(r.rules, l.price) end
$$;

-- Points held back so the team can still fill its minimum squad.
create function app.reserve(r public.rooms, team uuid) returns bigint language sql stable
security definer set search_path = public, pg_temp as $$
  select case when not (r.rules ->> 'reserve_on')::boolean then 0 else
    greatest(0, (r.rules ->> 'squad_min')::int
      - (select count(*) from players where team_id = team and status = 'sold')::int - 1)
    * (select min(x::bigint) from jsonb_array_elements_text(r.rules -> 'base_prices') x) end
$$;

create function app.max_bid(r public.rooms, team uuid) returns bigint language sql stable
security definer set search_path = public, pg_temp as $$
  select greatest(0, least(
    app.purse(team) - app.reserve(r, team),
    case when (r.rules ->> 'price_cap_on')::boolean then (r.rules ->> 'price_cap')::bigint end))
$$;

-- Why this team may not take this player at this price, or null if it may.
create function app.squad_block(r public.rooms, team uuid, p public.players, amount bigint)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if (select count(*) from players where team_id = team and status = 'sold')
       >= (r.rules ->> 'squad_max')::int then return 'squad_full'; end if;
  if p.overseas and (r.rules ->> 'foreign_on')::boolean and
     (select count(*) from players where team_id = team and status = 'sold' and overseas)
       >= (r.rules ->> 'foreign_max')::int then return 'foreign_limit'; end if;
  if p.u19 and (r.rules ->> 'u19_on')::boolean and
     (select count(*) from players where team_id = team and status = 'sold' and u19)
       >= (r.rules ->> 'u19_max')::int then return 'u19_limit'; end if;
  if (r.rules ->> 'price_cap_on')::boolean and amount > (r.rules ->> 'price_cap')::bigint then
    return 'over_cap'; end if;
  if amount > app.purse(team) then return 'over_purse'; end if;
  if amount > app.purse(team) - app.reserve(r, team) then return 'reserve'; end if;
  return null;
end $$;

create function app.current_lot(r public.rooms) returns public.lots language plpgsql
security definer set search_path = public, pg_temp as $$
declare l lots;
begin
  select * into l from lots where id = r.current_lot;
  if l.id is null or l.status in ('sold', 'unsold', 'held', 'withdrawn') then
    perform app.fail('no_player_up');
  end if;
  return l;
end $$;

-- Locks the room for its auctioneer and returns the lot on the block.
create function app.host_lot(room uuid, lot uuid) returns public.lots language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); l lots := app.current_lot(r);
begin
  if l.id <> lot then perform app.fail('stale_lot'); end if;
  return l;
end $$;

create function app.time_up(l public.lots) returns boolean language sql stable as $$
  select l.closed or (l.ends_at is not null and l.ends_at <= clock_timestamp())
$$;

-- Starts the clock for a lot, or leaves it stopped in hammer mode or while paused.
create function app.start_clock(r public.rooms, lot uuid, seconds int) returns void
language sql security definer set search_path = public, pg_temp as $$
  update lots set
    closed = false,
    hammer_call = 0,
    ends_at = case when r.rules ->> 'timer_mode' = 'clock' and not r.paused
                   then clock_timestamp() + make_interval(secs => seconds) end,
    remaining_ms = case when r.rules ->> 'timer_mode' = 'clock' and r.paused
                        then seconds * 1000 end
   where id = lot
$$;

create function app.seconds(r public.rooms, opening boolean) returns int language sql immutable as $$
  select (r.rules ->> case
    when r.accelerated then case when opening then 'accel_open' else 'accel_bid' end
    else case when opening then 'open_seconds' else 'bid_seconds' end end)::int
$$;

create function app.open(room uuid, player uuid) returns uuid language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms; p players; lot uuid;
begin
  select * into r from rooms where id = room;
  p := app.player_of(room, player);
  if r.status <> 'live' then perform app.fail('not_live'); end if;
  if exists (select 1 from lots where id = r.current_lot
               and status not in ('sold', 'unsold', 'held', 'withdrawn')) then
    perform app.fail('player_up');
  end if;
  if p.status not in ('waiting', 'held', 'unsold', 'withdrawn') then perform app.fail('player_sold'); end if;
  insert into lots (room_id, player_id, base_price) values (room, p.id, p.base_price) returning id into lot;
  update players set status = 'on_block' where id = p.id;
  update rooms set current_lot = lot, break_ends_at = null where id = room;
  perform app.start_clock(r, lot, app.seconds(r, true));
  return lot;
end $$;

create function app.next_player(room uuid) returns uuid language sql stable
security definer set search_path = public, pg_temp as $$
  select p.id from players p left join sets s on s.id = p.set_id
   where p.room_id = room and p.status = 'waiting'
   order by s.position nulls last, p.position, p.created_at limit 1
$$;

create function public.start_auction(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.status <> 'lobby' then perform app.fail('already_started'); end if;
  if (select count(*) from members where room_id = room and role = 'owner' and status = 'enabled')
       < (r.rules ->> 'min_teams')::int then perform app.fail('not_enough_teams'); end if;
  if app.next_player(room) is null then perform app.fail('no_players'); end if;
  update rooms set status = 'live' where id = room;
  perform app.log(room, 'auction', 'The auction started');
  perform app.bump(room);
end $$;

create function public.open_lot(room uuid, player uuid default null) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare id uuid; chosen uuid;
begin
  perform app.host(room);
  chosen := coalesce(player, app.next_player(room));
  if chosen is null then perform app.fail('no_players'); end if;
  id := app.open(room, chosen);
  perform app.bump(room);
  return id;
end $$;

-- amount is what the bidder saw. If the price has moved on, the bid is refused.
-- The auctioneer passes team to bid for a team whose phone has failed.
create function public.place_bid(room uuid, lot uuid, amount bigint, team uuid default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r rooms := app.lock_room(room);
  l lots;
  t teams;
  p players;
  asked bigint;
  blocked text;
  for_host boolean := r.auctioneer = auth.uid();
begin
  if for_host then
    select * into t from teams x where x.id = place_bid.team and x.room_id = room;
  else
    if team is not null then perform app.deny(); end if;
    select * into t from teams x where x.id = app.my_team(room);
  end if;
  if t.id is null or not exists (select 1 from members where team_id = t.id
       and role = 'owner' and status = 'enabled') then
    perform app.fail('bad_team');
  end if;
  if r.status <> 'live' then perform app.fail('not_live'); end if;
  if r.paused then perform app.fail('paused'); end if;
  l := app.current_lot(r);
  if l.id <> place_bid.lot then perform app.fail('stale_lot'); end if;
  if l.status <> 'open' then perform app.fail('time_up'); end if;
  if app.time_up(l) then perform app.fail('time_up'); end if;
  if t.frozen then perform app.fail('frozen'); end if;
  if l.leader = t.id then perform app.fail('leading'); end if;
  asked := app.next_amount(r, l);
  if amount is null or amount < asked then perform app.fail('stale_price'); end if;
  if amount > asked and not (r.rules ->> 'jump_bids')::boolean then
    perform app.fail('stale_price');
  end if;
  p := app.player_of(room, l.player_id);
  blocked := app.squad_block(r, t.id, p, amount);
  if blocked is not null then perform app.fail(blocked); end if;
  insert into bids (room_id, lot_id, team_id, amount, by_auctioneer)
  values (room, l.id, t.id, amount, for_host);
  update lots set price = amount, leader = t.id where id = l.id;
  perform app.start_clock(r, l.id, app.seconds(r, false));
  if for_host then
    perform app.log(room, 'bid', 'Auctioneer bid ' || app.money(amount) || ' for ' || t.name, true);
  end if;
  perform app.bump(room);
end $$;

create function app.pause(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
begin
  update lots l set
      remaining_ms = greatest(0, (extract(epoch from l.ends_at - clock_timestamp()) * 1000)::int),
      ends_at = null
    from rooms r where r.id = room and r.current_lot = l.id and l.ends_at is not null
     and l.status in ('open', 'rtm', 'rtm_raise', 'rtm_match');
  update rooms set paused = true where id = room;
end $$;

create function public.pause_auction(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.status <> 'live' then perform app.fail('not_live'); end if;
  if not r.paused then
    perform app.pause(room);
    perform app.log(room, 'auction', 'Auction paused');
    perform app.bump(room);
  end if;
end $$;

create function public.resume_auction(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.paused then
    update lots l set ends_at = clock_timestamp() + l.remaining_ms * interval '1 millisecond',
        remaining_ms = null
     where l.id = r.current_lot and l.remaining_ms is not null;
    update rooms set paused = false, break_ends_at = null where id = room;
    perform app.log(room, 'auction', 'Auction resumed');
    perform app.bump(room);
  end if;
end $$;

-- A break is a pause with a countdown that everyone sees.
create function public.start_break(room uuid, minutes int) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.status <> 'live' then perform app.fail('not_live'); end if;
  if coalesce(minutes, 0) not between 1 and 180 then perform app.fail('bad_request'); end if;
  if not r.paused then perform app.pause(room); end if;
  update rooms set break_ends_at = now() + make_interval(mins => minutes) where id = room;
  perform app.log(room, 'auction', 'Break for ' || minutes || ' minutes');
  perform app.bump(room);
end $$;

-- Adds or removes seconds. After time is up this reopens bidding.
create function public.add_time(room uuid, lot uuid, seconds int) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot); r rooms; left_ms int;
begin
  select * into r from rooms where id = room;
  if l.status <> 'open' then perform app.fail('bad_request'); end if;
  if coalesce(seconds, 0) = 0 or abs(seconds) > 600 then perform app.fail('bad_request'); end if;
  left_ms := case
    when l.closed then 0
    when l.ends_at is not null then greatest(0, (extract(epoch from l.ends_at - clock_timestamp()) * 1000)::int)
    else coalesce(l.remaining_ms, 0) end;
  left_ms := greatest(0, left_ms + seconds * 1000);
  if r.rules ->> 'timer_mode' = 'hammer' then
    update lots set closed = false, hammer_call = 0 where id = l.id;
  else
    update lots set closed = false,
      ends_at = case when not r.paused then clock_timestamp() + left_ms * interval '1 millisecond' end,
      remaining_ms = case when r.paused then left_ms end
     where id = l.id;
  end if;
  perform app.bump(room);
end $$;

-- Gives the player a full clock again.
create function public.reset_clock(room uuid, lot uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot); r rooms;
begin
  select * into r from rooms where id = room;
  if l.status <> 'open' then perform app.fail('bad_request'); end if;
  perform app.start_clock(r, l.id, app.seconds(r, l.price is null));
  perform app.bump(room);
end $$;

create function public.close_bidding(room uuid, lot uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot);
begin
  update lots set closed = true, ends_at = null, remaining_ms = null where id = l.id;
  perform app.bump(room);
end $$;

-- Going once, going twice. Any bid cancels the call.
create function public.hammer_call(room uuid, lot uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot);
begin
  update lots set hammer_call = least(2, hammer_call + 1) where id = l.id;
  perform app.bump(room);
end $$;

create function public.undo_bid(room uuid, lot uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot); r rooms; last bids;
begin
  select * into r from rooms where id = room;
  if l.status <> 'open' then perform app.fail('bad_request'); end if;
  select * into last from bids where lot_id = l.id order by id desc limit 1;
  if last.id is null then perform app.fail('no_bids'); end if;
  delete from bids where id = last.id;
  update lots set
      price = (select amount from bids where lot_id = l.id order by id desc limit 1),
      leader = (select team_id from bids where lot_id = l.id order by id desc limit 1)
   where id = l.id;
  perform app.start_clock(r, l.id, app.seconds(r, false));
  perform app.log(room, 'undo', 'Bid undone: ' || app.money(last.amount) || ', ' ||
    (select name from teams where id = last.team_id), true);
  perform app.bump(room);
end $$;

-- Records a sale. The only place a player and a purse change together.
create function app.sell(room uuid, player uuid, team uuid, price bigint, how text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare p players := app.player_of(room, player); t teams;
begin
  select * into t from teams where id = team and room_id = room;
  if t.id is null then perform app.fail('bad_team'); end if;
  update players set status = 'sold', team_id = team, price = sell.price, acquired = how where id = p.id;
  insert into point_entries (room_id, team_id, amount, kind, reason, player_id)
  values (room, team, -sell.price, 'sale', p.name, p.id);
  delete from shortlists where player_id = p.id;
  perform app.log(room, 'sold', p.name || ' sold to ' || t.name || ' for ' || app.money(price)
    || case how when 'rtm' then ' (Right to Match)' when 'assigned' then ' (assigned)' else '' end,
    how = 'assigned');
end $$;

create function app.after_result(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms; next uuid;
begin
  select * into r from rooms where id = room;
  if (r.rules ->> 'auto_next')::boolean and not r.paused then
    next := app.next_player(room);
    if next is not null then perform app.open(room, next); end if;
  end if;
end $$;

-- The team that may match this sale, if any.
create function app.rtm_candidate(r public.rooms, l public.lots) returns uuid
language sql stable security definer set search_path = public, pg_temp as $$
  select t.id from players p
    join teams t on t.room_id = r.id
     and (lower(t.name) = lower(p.previous_team) or lower(t.short_code) = lower(p.previous_team))
   where p.id = l.player_id and t.id <> l.leader and not t.frozen
     and exists (select 1 from members m where m.team_id = t.id and m.role = 'owner' and m.status = 'enabled')
     and app.rtm_left(r, t.id) > 0
     and app.squad_block(r, t.id, p, l.price) is null
   limit 1
$$;

create function app.finish_lot(room uuid, l public.lots, how text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update lots set status = 'sold', ends_at = null, remaining_ms = null, closed = true where id = l.id;
  perform app.sell(room, l.player_id, l.leader, l.price, how);
  perform app.after_result(room);
end $$;

-- Confirms the sale. If a team may use Right to Match, that runs first and the
-- auctioneer confirms again when it is over.
create function public.confirm_sold(room uuid, lot uuid) returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot); r rooms; p players; matcher uuid; blocked text;
begin
  select * into r from rooms where id = room;
  if l.leader is null then perform app.fail('no_bids'); end if;
  p := app.player_of(room, l.player_id);
  blocked := app.squad_block(r, l.leader, p, l.price);
  if blocked is not null then perform app.fail(blocked); end if;
  if l.status = 'open' then
    matcher := app.rtm_candidate(r, l);
    if matcher is not null then
      update lots set status = 'rtm', rtm_team = matcher where id = l.id;
      perform app.start_clock(r, l.id, (r.rules ->> 'rtm_seconds')::int);
      perform app.bump(room);
      return 'rtm';
    end if;
    perform app.finish_lot(room, l, 'bought');
  elsif l.status = 'rtm_done' then
    perform app.finish_lot(room, l, case when l.leader = l.rtm_team then 'rtm' else 'bought' end);
  else
    -- Waiting on a team: the auctioneer may move on once its time has run out.
    if not app.time_up(l) then perform app.fail('rtm_pending'); end if;
    perform app.finish_lot(room, l, 'bought');
  end if;
  perform app.bump(room);
  return 'sold';
end $$;

create function app.rtm_lot(room uuid, lot uuid, state text) returns public.lots
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.lock_room(room); l lots := app.current_lot(r);
begin
  if l.id <> lot then perform app.fail('stale_lot'); end if;
  if l.status <> state then perform app.fail('bad_request'); end if;
  if r.paused then perform app.fail('paused'); end if;
  if app.time_up(l) then perform app.fail('time_up'); end if;
  return l;
end $$;

-- The previous team says whether to use a card.
create function public.rtm_decide(room uuid, lot uuid, use_card boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.rtm_lot(room, lot, 'rtm'); r rooms;
begin
  if app.my_team(room) <> l.rtm_team then perform app.deny(); end if;
  select * into r from rooms where id = room;
  if not use_card then
    update lots set status = 'rtm_done', ends_at = null, remaining_ms = null, closed = true where id = l.id;
  else
    update teams set rtm_used = rtm_used + 1 where id = l.rtm_team;
    perform app.log(room, 'rtm', (select name from teams where id = l.rtm_team) || ' used Right to Match');
    update lots set status = case when (r.rules ->> 'rtm_raise')::boolean then 'rtm_raise' else 'rtm_match' end
     where id = l.id;
    perform app.start_clock(r, l.id, (r.rules ->> 'rtm_seconds')::int);
  end if;
  perform app.bump(room);
end $$;

-- The highest bidder may raise once. null keeps the price.
create function public.rtm_raise(room uuid, lot uuid, amount bigint default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.rtm_lot(room, lot, 'rtm_raise'); r rooms; blocked text;
begin
  if app.my_team(room) <> l.leader then perform app.deny(); end if;
  select * into r from rooms where id = room;
  if amount is not null then
    if amount <= l.price then perform app.fail('stale_price'); end if;
    blocked := app.squad_block(r, l.leader, app.player_of(room, l.player_id), amount);
    if blocked is not null then perform app.fail(blocked); end if;
    insert into bids (room_id, lot_id, team_id, amount) values (room, l.id, l.leader, amount);
    update lots set price = amount where id = l.id;
  end if;
  update lots set status = 'rtm_match' where id = l.id;
  perform app.start_clock(r, l.id, (r.rules ->> 'rtm_seconds')::int);
  perform app.bump(room);
end $$;

-- The previous team takes the player at the price, or lets them go.
create function public.rtm_match(room uuid, lot uuid, take boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.rtm_lot(room, lot, 'rtm_match'); r rooms; blocked text;
begin
  if app.my_team(room) <> l.rtm_team then perform app.deny(); end if;
  select * into r from rooms where id = room;
  if take then
    blocked := app.squad_block(r, l.rtm_team, app.player_of(room, l.player_id), l.price);
    if blocked is not null then perform app.fail(blocked); end if;
    update lots set leader = l.rtm_team where id = l.id;
  end if;
  update lots set status = 'rtm_done', ends_at = null, remaining_ms = null, closed = true where id = l.id;
  perform app.bump(room);
end $$;

-- Takes back a card used by mistake, and the raise that followed it.
create function public.cancel_rtm(room uuid, lot uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot); last bids;
begin
  if l.status not in ('rtm', 'rtm_raise', 'rtm_match', 'rtm_done') then perform app.fail('bad_request'); end if;
  -- A card was spent if the lot moved past the question and someone used it.
  if l.status in ('rtm_raise', 'rtm_match') or (l.status = 'rtm_done' and exists (
       select 1 from events where room_id = room and kind = 'rtm' and created_at > l.opened_at)) then
    update teams set rtm_used = greatest(0, rtm_used - 1) where id = l.rtm_team;
  end if;
  select * into last from bids where lot_id = l.id order by id desc limit 1;
  if exists (select 1 from events where room_id = room and kind = 'rtm' and created_at > l.opened_at
               and created_at < last.created_at) then
    delete from bids where id = last.id;
  end if;
  update lots set status = 'open', rtm_team = null, closed = true, ends_at = null, remaining_ms = null,
      price = (select amount from bids where lot_id = l.id order by id desc limit 1),
      leader = (select team_id from bids where lot_id = l.id order by id desc limit 1)
   where id = l.id;
  perform app.log(room, 'undo', 'Right to Match cancelled by the auctioneer', true);
  perform app.bump(room);
end $$;

create function app.drop_lot(room uuid, l public.lots, outcome text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare p players := app.player_of(room, l.player_id);
begin
  update lots set status = outcome, ends_at = null, closed = true,
    remaining_ms = null where id = l.id;
  update players set status = outcome where id = p.id;
  perform app.log(room, outcome, p.name || case outcome
      when 'unsold' then ' went unsold'
      when 'held' then ' was held' || coalesce(' at ' || app.money(l.price), '')
      else ' was withdrawn' end,
    outcome <> 'unsold' or l.price is not null);
end $$;

create function public.mark_unsold(room uuid, lot uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot);
begin
  perform app.drop_lot(room, l, 'unsold');
  perform app.after_result(room);
  perform app.bump(room);
end $$;

create function public.hold_lot(room uuid, lot uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare l lots := app.host_lot(room, lot);
begin
  perform app.drop_lot(room, l, 'held');
  perform app.bump(room);
end $$;

create function public.withdraw_player(room uuid, player uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); p players := app.player_of(room, player); l lots;
begin
  if p.status = 'sold' then perform app.fail('player_sold'); end if;
  if p.status = 'on_block' then
    l := app.current_lot(r);
    perform app.drop_lot(room, l, 'withdrawn');
  else
    update players set status = 'withdrawn' where id = p.id;
    perform app.log(room, 'withdrawn', p.name || ' was withdrawn', true);
  end if;
  perform app.bump(room);
end $$;

-- Undoes a sale or retention: the player is free and the points go back.
create function app.unsell(room uuid, player uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare p players := app.player_of(room, player);
begin
  if p.status <> 'sold' then perform app.fail('bad_request'); end if;
  insert into point_entries (room_id, team_id, amount, kind, reason, player_id)
  values (room, p.team_id, p.price, 'refund', p.name, p.id);
  if p.acquired = 'rtm' then
    update teams set rtm_used = greatest(0, rtm_used - 1) where id = p.team_id;
  end if;
  perform app.log(room, 'reversed', 'Sale reversed: ' || p.name || ', ' || app.money(p.price)
    || ' returned to ' || (select name from teams where id = p.team_id), true);
  update players set status = 'unsold', team_id = null, price = null, acquired = null where id = p.id;
end $$;

create function public.reverse_sale(room uuid, player uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  perform app.unsell(room, player);
  perform app.bump(room);
end $$;

-- Puts a held, unsold, sold or withdrawn player back on the block.
create function public.recall_player(room uuid, player uuid, from_last boolean) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); p players := app.player_of(room, player); old lots; lot uuid;
begin
  if p.status in ('waiting', 'on_block') then perform app.fail('bad_request'); end if;
  if p.status = 'sold' then perform app.unsell(room, player); end if;
  select * into old from lots where player_id = player order by opened_at desc limit 1;
  lot := app.open(room, player);
  -- The old leader keeps the lead only if it can still pay.
  if from_last and old.price is not null and old.leader is not null
     and app.squad_block(r, old.leader, p, old.price) is null then
    update lots set price = old.price, leader = old.leader where id = lot;
    insert into bids (room_id, lot_id, team_id, amount, by_auctioneer)
    values (room, lot, old.leader, old.price, true);
  end if;
  perform app.log(room, 'recalled', p.name || ' is back on the block', true);
  perform app.bump(room);
  return lot;
end $$;

create function public.assign_player(room uuid, player uuid, team uuid, price bigint)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); p players := app.player_of(room, player); blocked text;
begin
  if p.status = 'sold' then perform app.fail('player_sold'); end if;
  if p.status = 'on_block' then perform app.fail('player_on_block'); end if;
  if coalesce(price, -1) < 0 then perform app.fail('bad_amount'); end if;
  if not exists (select 1 from teams t where t.id = assign_player.team and t.room_id = room) then
    perform app.fail('bad_team');
  end if;
  blocked := app.squad_block(r, team, p, price);
  if blocked is not null and blocked <> 'reserve' then perform app.fail(blocked); end if;
  perform app.sell(room, player, team, price, 'assigned');
  perform app.bump(room);
end $$;

-- Changes who bought a player, or for how much.
create function public.correct_sale(room uuid, player uuid, team uuid, price bigint)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); p players; blocked text; how text;
begin
  p := app.player_of(room, player);
  if p.status <> 'sold' then perform app.fail('bad_request'); end if;
  if coalesce(price, -1) < 0 then perform app.fail('bad_amount'); end if;
  if not exists (select 1 from teams t where t.id = correct_sale.team and t.room_id = room) then
    perform app.fail('bad_team');
  end if;
  how := case when team = p.team_id then p.acquired else 'assigned' end;
  perform app.unsell(room, player);
  p := app.player_of(room, player);
  blocked := app.squad_block(r, team, p, price);
  if blocked is not null and blocked <> 'reserve' then perform app.fail(blocked); end if;
  perform app.sell(room, player, team, price, how);
  if how = 'rtm' then update teams set rtm_used = rtm_used + 1 where id = team; end if;
  perform app.bump(room);
end $$;

create function public.freeze_team(room uuid, team uuid, frozen boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare t teams;
begin
  perform app.host(room);
  update teams x set frozen = freeze_team.frozen
   where x.id = freeze_team.team and x.room_id = room returning * into t;
  if t.id is null then perform app.deny(); end if;
  perform app.log(room, 'freeze', t.name || case when frozen then ' was frozen' else ' can bid again' end, true);
  perform app.bump(room);
end $$;

create function public.announce(room uuid, message text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  if char_length(btrim(coalesce(message, ''))) not between 1 and 200 then perform app.fail('bad_request'); end if;
  perform app.log(room, 'announce', btrim(message));
  perform app.bump(room);
end $$;

-- Brings unsold players back as one last set with shorter clocks.
create function public.start_accelerated(room uuid, players uuid[]) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r rooms := app.host(room);
  s uuid;
  lowest bigint;
begin
  if not (r.rules ->> 'accel_on')::boolean then perform app.fail('accel_off'); end if;
  if r.status <> 'live' then perform app.fail('not_live'); end if;
  if not exists (select 1 from public.players p where p.room_id = room and p.status = 'unsold'
                   and p.id = any (start_accelerated.players)) then
    perform app.fail('no_players');
  end if;
  s := app.set_named(room, 'Accelerated');
  update sets set position = (select max(position) + 1 from sets where room_id = room) where id = s;
  select min(x::bigint) into lowest from jsonb_array_elements_text(r.rules -> 'base_prices') x;
  update public.players p set status = 'waiting', set_id = s, position = x.i,
      base_price = case when (r.rules ->> 'accel_lower_base')::boolean then lowest else p.base_price end
    from unnest(start_accelerated.players) with ordinality x(id, i)
   where p.id = x.id and p.room_id = room and p.status = 'unsold';
  update rooms set accelerated = true where id = room;
  perform app.log(room, 'auction', 'Accelerated round started');
  perform app.bump(room);
end $$;

create function public.end_auction(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); l lots;
begin
  if r.status <> 'live' then perform app.fail('not_live'); end if;
  if r.practice is not null then perform app.fail('practising'); end if;
  select * into l from lots where id = r.current_lot
     and status not in ('sold', 'unsold', 'held', 'withdrawn');
  if l.id is not null then perform app.drop_lot(room, l, 'unsold'); end if;
  update rooms set status = 'finished', paused = false, break_ends_at = null where id = room;
  perform app.log(room, 'auction', 'The auction finished');
  perform app.bump(room);
end $$;

create function public.reopen_auction(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.status <> 'finished' then perform app.fail('bad_request'); end if;
  update rooms set status = 'live' where id = room;
  perform app.log(room, 'auction', 'The auction was reopened', true);
  perform app.bump(room);
end $$;

-- Practice runs the real auction, then puts everything back as it was.
create function public.start_practice(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.status <> 'lobby' then perform app.fail('already_started'); end if;
  if app.next_player(room) is null then perform app.fail('no_players'); end if;
  update rooms set status = 'live', practice = jsonb_build_object(
    'entry', (select coalesce(max(id), 0) from point_entries),
    'event', (select coalesce(max(id), 0) from events),
    'rtm', (select coalesce(jsonb_object_agg(id, rtm_used), '{}') from teams where room_id = room),
    'players', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'status', status,
        'team_id', team_id, 'price', price, 'acquired', acquired)), '[]')
      from players where room_id = room))
   where id = room;
  perform app.bump(room);
end $$;

create function public.end_practice(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.practice is null then perform app.fail('bad_request'); end if;
  delete from lots where room_id = room;
  delete from point_entries where room_id = room and id > (r.practice ->> 'entry')::bigint;
  delete from events where room_id = room and id > (r.practice ->> 'event')::bigint;
  update players p set status = x.status, team_id = x.team_id, price = x.price, acquired = x.acquired
    from jsonb_to_recordset(r.practice -> 'players')
      x(id uuid, status text, team_id uuid, price bigint, acquired text)
   where p.id = x.id;
  update teams t set rtm_used = coalesce((r.practice -> 'rtm' ->> t.id::text)::int, 0), frozen = false
   where t.room_id = room;
  update rooms set status = 'lobby', practice = null, current_lot = null, paused = false,
    break_ends_at = null, accelerated = false where id = room;
  perform app.bump(room);
end $$;
