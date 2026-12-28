-- Crex 1.0: the running order stays with the auctioneer, boost bids, richer
-- private plans, a full report and reactions.

alter table public.bids add column boost boolean not null default false;
alter table public.rooms
  add column reactions_on boolean not null default true,
  add column reaction_watchers boolean not null default false,
  add column reaction_sounds boolean not null default false;
alter table public.teams add column quiet boolean not null default false;
alter table public.plans
  add column priority text check (priority in ('must', 'want', 'cheap')),
  add column backup uuid references public.players (id) on delete set null;

-- How many of each role a team is aiming for.
create table public.role_targets (
  team_id uuid primary key references public.teams (id) on delete cascade,
  batter int not null default 0 check (batter between 0 and 100),
  bowler int not null default 0 check (bowler between 0 and 100),
  allrounder int not null default 0 check (allrounder between 0 and 100),
  keeper int not null default 0 check (keeper between 0 and 100)
);

-- When each person last reacted, to slow floods down.
create table public.reaction_marks (
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  at timestamptz not null,
  primary key (room_id, user_id)
);

alter table public.role_targets enable row level security;
alter table public.reaction_marks enable row level security;
revoke all on public.role_targets, public.reaction_marks from anon, authenticated;

create or replace function public.room_snapshot(room uuid) returns jsonb language plpgsql
security definer set search_path = public, pg_temp as $$
declare
  r rooms;
  m members;
  host boolean;
  mine uuid;
  purses boolean;
  leader boolean;
  history boolean;
  l lots;
  open_lot boolean;
  lot jsonb;
  result jsonb;
begin
  select * into r from rooms where id = room;
  select * into m from members where room_id = room and user_id = auth.uid();
  host := r.auctioneer = auth.uid();
  if r.id is null or (not coalesce(host, false) and m.id is null) then perform app.deny(); end if;

  if m.id is not null and m.last_seen < now() - interval '20 seconds' then
    update members set last_seen = now() where id = m.id;
  end if;
  if m.role = 'watcher' and m.status = 'enabled' and not (r.rules ->> 'watchers')::boolean then
    m.status := 'suspended';
  end if;

  result := jsonb_build_object(
    'server_now', clock_timestamp(),
    'room', jsonb_build_object('id', r.id, 'name', r.name, 'status', r.status,
      'scheduled_at', r.scheduled_at),
    'me', jsonb_build_object('auctioneer', host, 'member', m.id, 'role', m.role,
      'status', m.status, 'team', m.team_id,
      'team_name', (select name from teams where id = m.team_id)));

  -- Nothing about the auction until the auctioneer lets the person in.
  if not host and m.status <> 'enabled' then return result; end if;

  mine := case when m.status = 'enabled' then m.team_id end;
  purses := host or (r.rules ->> 'show_purses')::boolean;
  leader := host or (r.rules ->> 'show_leader')::boolean;
  history := host or (r.rules ->> 'show_history')::boolean;

  select * into l from lots where id = r.current_lot;
  open_lot := l.id is not null and l.status not in ('sold', 'unsold', 'held', 'withdrawn');
  if l.id is not null then
    lot := jsonb_build_object(
      'id', l.id, 'player', l.player_id, 'status', l.status, 'base_price', l.base_price,
      'price', l.price, 'closed', l.closed, 'ends_at', l.ends_at, 'remaining_ms', l.remaining_ms,
      'hammer_call', l.hammer_call,
      'next_amount', app.next_amount(r, l),
      'step', app.step(r.rules, coalesce(l.price, l.base_price)),
      'boosted', coalesce((select x.boost from bids x where x.lot_id = l.id order by x.id desc limit 1), false),
      'leader', case when leader or not open_lot or l.leader = mine then l.leader end,
      'has_leader', l.leader is not null,
      'rtm_team', l.rtm_team,
      'blocked', case when open_lot and mine is not null then coalesce(
          case when (select frozen from teams where id = mine) then 'frozen' end,
          (select app.squad_block(r, mine, p, app.next_amount(r, l)) from players p where p.id = l.player_id)) end,
      'bids', case when history then (
          select coalesce(jsonb_agg(jsonb_build_object(
              'team', case when leader or not open_lot or b.team_id = mine then b.team_id end,
              'amount', b.amount, 'boost', b.boost, 'at', b.created_at, 'by_auctioneer', b.by_auctioneer)
            order by b.id desc), '[]')
          from (select * from bids where lot_id = l.id order by id desc limit 30) b)
        else '[]'::jsonb end);
  end if;

  result := jsonb_set(result, '{room}', result -> 'room' || jsonb_build_object(
    'code', case when host or r.status = 'lobby' then r.code end,
    'paused', r.paused, 'break_ends_at', r.break_ends_at, 'locked', r.locked,
    'order_locked', r.order_locked, 'accelerated', r.accelerated,
    'practice', r.practice is not null,
    'reactions', r.reactions_on, 'reaction_watchers', r.reaction_watchers,
    'reaction_sounds', r.reaction_sounds));

  return result || jsonb_build_object(
    'rules', r.rules,
    'teams', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', t.id, 'name', t.name, 'short_code', t.short_code, 'colour', t.colour,
        'frozen', t.frozen, 'quiet', t.quiet,
        'owner', o.display_name, 'owner_member', o.id, 'status', o.status,
        'online', o.last_seen > now() - interval '45 seconds',
        'purse', case when purses or t.id = mine then app.purse(t.id) end,
        'max_bid', case when host or t.id = mine then app.max_bid(r, t.id) end,
        'rtm_left', case when purses or t.id = mine then app.rtm_left(r, t.id) end)
      order by t.created_at), '[]')
      from teams t left join lateral (select * from members x where x.team_id = t.id and x.role = 'owner'
          and x.status <> 'removed' order by (x.status = 'enabled') desc, x.created_at desc limit 1) o on true
      where t.room_id = room
        and (o.status in ('enabled', 'suspended') or exists (select 1 from point_entries e where e.team_id = t.id))),
    'members', case when host then (
        select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.display_name, 'role', x.role,
            'status', x.status, 'team', x.team_id, 'team_name', t.name, 'short_code', t.short_code,
            'online', x.last_seen > now() - interval '45 seconds') order by x.created_at), '[]')
        from members x left join teams t on t.id = x.team_id where x.room_id = room and x.status <> 'removed')
      else '[]'::jsonb end,
    'sets', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'position', s.position)
        order by s.position), '[]') from sets s where s.room_id = room),
    'players', (select coalesce(jsonb_agg(
        jsonb_strip_nulls(jsonb_build_object(
          'id', p.id, 'name', p.name, 'role', p.role, 'base_price', p.base_price,
          'batting', p.batting, 'bowling', p.bowling, 'marquee', p.marquee, 'capped', p.capped,
          'u19', p.u19, 'overseas', p.overseas, 'flags', to_jsonb(p.flags),
          'previous_team', p.previous_team, 'matches', p.matches, 'runs', p.runs,
          'strike_rate', p.strike_rate, 'wickets', p.wickets, 'economy', p.economy,
          'photo_url', p.photo_url, 'set', p.set_id, 'status', p.status,
          'position', case when host then p.position end,
          'team', case when purses or p.team_id = mine then p.team_id end,
          'price', p.price, 'acquired', p.acquired))
        -- By name for everyone else, so the list says nothing about the order.
        order by case when host then p.position end, lower(p.name)), '[]')
      from players p where p.room_id = room),
    'lot', lot,
    'events', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind,
          'message', e.message, 'override', e.override, 'at', e.created_at) order by e.id desc), '[]')
        from (select * from events x where x.room_id = room
                and (host or x.private_team is null or x.private_team = mine)
              order by x.id desc limit 200) e),
    'points', (select coalesce(jsonb_agg(jsonb_build_object('team', e.team_id, 'amount', e.amount,
          'kind', e.kind, 'reason', e.reason, 'at', e.created_at) order by e.id desc), '[]')
        from point_entries e where e.room_id = room and (host or e.team_id = mine)),
    'plans', (select coalesce(jsonb_agg(jsonb_build_object('player', p.player_id, 'starred', p.starred,
          'target', p.target, 'note', p.note, 'priority', p.priority, 'backup', p.backup)), '[]')
        from plans p where p.team_id = mine),
    'role_targets', (select jsonb_build_object('batter', g.batter, 'bowler', g.bowler,
          'allrounder', g.allrounder, 'keeper', g.keeper) from role_targets g where g.team_id = mine),
    'shortlist', (select coalesce(jsonb_agg(jsonb_build_object('player', s.player_id, 'teams', s.n)), '[]')
        from (select x.player_id, count(*) n from shortlists x join teams t on t.id = x.team_id
               where t.room_id = room and (host or x.team_id = mine) group by x.player_id) s),
    'imports', case when host and r.status = 'lobby' then (
        select coalesce(jsonb_agg(id order by created_at desc), '[]') from import_batches where room_id = room)
      else '[]'::jsonb end);
end $$;

create or replace function public.place_bid(room uuid, lot uuid, amount bigint, team uuid default null)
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
  -- A boost is any higher amount that is a whole number of steps up.
  if (amount - asked) % app.step(r.rules, coalesce(l.price, l.base_price)) <> 0 then
    perform app.fail('bad_step');
  end if;
  p := app.player_of(room, l.player_id);
  blocked := app.squad_block(r, t.id, p, amount);
  if blocked is not null then perform app.fail(blocked); end if;
  insert into bids (room_id, lot_id, team_id, amount, by_auctioneer, boost)
  values (room, l.id, t.id, amount, for_host, amount > asked);
  update lots set price = amount, leader = t.id where id = l.id;
  perform app.start_clock(r, l.id, app.seconds(r, false));
  if for_host then
    perform app.log(room, 'bid', 'Auctioneer bid ' || app.money(amount) || ' for ' || t.name, true);
  end if;
  if amount > asked then
    perform app.log(room, 'boost', case when (r.rules ->> 'show_leader')::boolean
      then t.name || ' boosted to ' else 'A boost to ' end || app.money(amount));
  end if;
  perform app.bump(room);
end $$;

drop function public.set_plan(uuid, uuid, boolean, bigint, text);

-- A team's own plan for a player. Nobody else can read it.
create function public.set_plan(room uuid, player uuid, starred boolean,
  target bigint default null, note text default null, priority text default null,
  backup uuid default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare t uuid := app.my_team(room);
begin
  perform app.player_of(room, player);
  if backup is not null then
    if backup = player then perform app.fail('bad_request'); end if;
    perform app.player_of(room, backup);
  end if;
  if not starred and target is null and coalesce(btrim(note), '') = ''
     and priority is null and backup is null then
    delete from plans p where p.team_id = t and p.player_id = player;
  else
    insert into plans (team_id, player_id, starred, target, note, priority, backup)
    values (t, player, starred, target, nullif(btrim(note), ''), priority, backup)
    on conflict (team_id, player_id) do update
      set starred = excluded.starred, target = excluded.target, note = excluded.note,
          priority = excluded.priority, backup = excluded.backup;
  end if;
  perform app.bump(room);
end $$;

create function public.set_role_targets(room uuid, batter int, bowler int,
  allrounder int, keeper int) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare t uuid := app.my_team(room);
begin
  insert into role_targets values (t, batter, bowler, allrounder, keeper)
  on conflict (team_id) do update set batter = excluded.batter, bowler = excluded.bowler,
    allrounder = excluded.allrounder, keeper = excluded.keeper;
  perform app.bump(room);
end $$;

-- What the report needs beyond the snapshot: the whole log, the points and the
-- order players came up. Each reader gets only what they may already see.
create function public.auction_report(room uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  host boolean;
  m members;
begin
  select r.auctioneer = auth.uid() into host from rooms r where r.id = room;
  select * into m from members x where x.room_id = room and x.user_id = auth.uid();
  if not coalesce(host, false) and coalesce(m.status, '') <> 'enabled' then
    perform app.deny();
  end if;
  return jsonb_build_object(
    'events', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind,
          'message', e.message, 'override', e.override, 'at', e.created_at) order by e.id), '[]')
        from events e where e.room_id = room
          and (host or e.private_team is null or e.private_team = m.team_id)),
    'points', (select coalesce(jsonb_agg(jsonb_build_object('team', e.team_id, 'amount', e.amount,
          'kind', e.kind, 'reason', e.reason, 'at', e.created_at) order by e.id), '[]')
        from point_entries e where e.room_id = room and (host or e.team_id = m.team_id)),
    'order', (select coalesce(jsonb_agg(x.player_id order by x.opened_at), '[]')
        from (select distinct on (l.player_id) l.player_id, l.opened_at from lots l
               where l.room_id = room and l.status in ('sold', 'unsold')
               order by l.player_id, l.opened_at desc) x));
end $$;

create function public.react(room uuid, emoji text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r rooms;
  m members;
  host boolean;
  t teams;
begin
  select * into r from rooms where id = room;
  host := r.auctioneer = auth.uid();
  select * into m from members x where x.room_id = room and x.user_id = auth.uid();
  if r.id is null or (not host and coalesce(m.status, '') <> 'enabled') then
    perform app.deny();
  end if;
  if emoji is null or not emoji = any (array['laugh', 'cool', 'shock', 'cry', 'angry', 'think', 'smug', 'nervous', 'money', 'sleep', 'wink', 'dizzy', 'sold', 'paddle', 'rocket', 'fire', 'bag', 'broke', 'eyes', 'ice', 'six', 'four', 'howzat', 'bowled', 'swing', 'trophy', 'helmet', 'clap', 'out', 'takemoney', 'popcorn', 'facepalm', 'mindblown', 'clown', 'rip', 'duck', 'please', 'party', 'butterfingers', 'tea']) then perform app.deny(); end if;
  if not r.reactions_on or r.status = 'cancelled' then perform app.fail('reactions_off'); end if;
  if not host then
    if m.role = 'watcher' and not (r.reaction_watchers and (r.rules ->> 'watchers')::boolean) then
      perform app.fail('reactions_off');
    end if;
    select * into t from teams x where x.id = m.team_id;
    if m.role = 'owner' and t.quiet then perform app.fail('reactions_paused'); end if;
  end if;
  insert into reaction_marks as k (room_id, user_id, at) values (room, auth.uid(), clock_timestamp())
    on conflict (room_id, user_id) do update set at = excluded.at
    where k.at <= excluded.at - interval '3 seconds';
  if not found then perform app.fail('too_fast'); end if;
  perform realtime.send(jsonb_build_object('emoji', emoji, 'from', auth.uid(),
      'name', case when host then 'Auctioneer' when m.role = 'owner' then t.name
                   else m.display_name end),
    'react', 'react:' || room, true);
end $$;

create function public.set_reactions(room uuid, reactions boolean, watchers boolean,
  sounds boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  update rooms set reactions_on = reactions, reaction_watchers = watchers,
    reaction_sounds = sounds where id = room;
  perform app.bump(room);
end $$;

create function public.quiet_team(room uuid, team uuid, quiet boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  update teams t set quiet = quiet_team.quiet where t.id = team and t.room_id = room;
  perform app.bump(room);
end $$;

create function public.can_hear_reactions(topic text) returns boolean language sql stable
security definer set search_path = public, pg_temp as $$
  select case when topic ~ '^react:[0-9a-f-]{36}$' then exists (
      select 1 from rooms r where r.id = substr(topic, 7)::uuid and r.auctioneer = auth.uid()
      union all
      select 1 from members m where m.room_id = substr(topic, 7)::uuid
        and m.user_id = auth.uid() and m.status = 'enabled')
    else false end
$$;

create policy "hear the room's reactions" on realtime.messages for select to authenticated
  using (public.can_hear_reactions((select realtime.topic())));

do $$
declare f regprocedure;
begin
  foreach f in array array[
    'public.set_plan(uuid,uuid,boolean,bigint,text,text,uuid)',
    'public.set_role_targets(uuid,int,int,int,int)', 'public.auction_report(uuid)',
    'public.react(uuid,text)', 'public.set_reactions(uuid,boolean,boolean,boolean)',
    'public.quiet_team(uuid,uuid,boolean)', 'public.can_hear_reactions(text)']::regprocedure[] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
