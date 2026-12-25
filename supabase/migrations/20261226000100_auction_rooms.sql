-- Rules, rooms, joining, teams and points.

create function app.fail(code text) returns void language plpgsql as $$
begin
  raise exception '%', code using errcode = 'P0001';
end $$;

create function app.deny() returns void language plpgsql as $$
begin
  raise exception 'not_allowed' using errcode = '42501';
end $$;

-- Every new auction starts from this "Custom template".
create function app.default_rules() returns jsonb language sql immutable as $$
  select jsonb_build_object(
    'purse', 1200000000,
    'max_teams', 10, 'min_teams', 2, 'late_join', true, 'watchers', true,
    'squad_min', 18, 'squad_max', 25,
    'foreign_on', true, 'foreign_max', 8,
    'u19_on', false, 'u19_min', 0, 'u19_max', 25,
    'role_min_on', false, 'min_batter', 0, 'min_bowler', 0,
    'min_allrounder', 0, 'min_keeper', 0,
    'price_cap_on', false, 'price_cap', 300000000,
    'reserve_on', true,
    'ladder', '[{"below":10000000,"step":500000},{"below":20000000,"step":1000000},{"below":50000000,"step":2000000},{"below":null,"step":2500000}]'::jsonb,
    'base_prices', '[3000000,4000000,5000000,7500000,10000000,12500000,15000000,20000000]'::jsonb,
    'jump_bids', false, 'confirm_bid', false,
    'timer_mode', 'clock', 'open_seconds', 30, 'bid_seconds', 15,
    'alert', true, 'auto_next', false,
    'rtm_on', true, 'rtm_limit', 6, 'rtm_seconds', 20, 'rtm_raise', true,
    'retention_on', true,
    'retention_costs', '[180000000,140000000,110000000,180000000,140000000]'::jsonb,
    'retention_uncapped', 40000000,
    'accel_on', true, 'accel_picker', 'teams',
    'accel_open', 15, 'accel_bid', 10, 'accel_lower_base', false,
    'flags', '[]'::jsonb,
    'show_purses', true, 'show_leader', true, 'show_history', true,
    'upcoming', 'set')
$$;

-- Merges a change into the rules and rejects anything that could not be played.
create function app.merge_rules(base jsonb, change jsonb) returns jsonb
language plpgsql immutable as $$
declare
  r jsonb := base;
  k text;
  v jsonb;
  previous bigint := 0;
  step jsonb;
  steps int;
  i int := 0;
begin
  for k, v in select * from jsonb_each(coalesce(change, '{}')) loop
    if not app.default_rules() ? k then perform app.fail('bad_rules'); end if;
    if jsonb_typeof(v) <> jsonb_typeof(app.default_rules() -> k) then
      perform app.fail('bad_rules');
    end if;
    if jsonb_typeof(v) = 'number' and ((v #>> '{}')::numeric < 0
        or (v #>> '{}')::numeric <> trunc((v #>> '{}')::numeric)) then
      perform app.fail('bad_rules');
    end if;
    r := jsonb_set(r, array[k], v);
  end loop;
  if (r ->> 'purse')::bigint < 1
     or (r ->> 'squad_max')::int < 1
     or (r ->> 'squad_min')::int > (r ->> 'squad_max')::int
     or (r ->> 'max_teams')::int not between 1 and 30
     or (r ->> 'min_teams')::int not between 1 and (r ->> 'max_teams')::int
     or (r ->> 'open_seconds')::int not between 3 and 600
     or (r ->> 'bid_seconds')::int not between 3 and 600
     or (r ->> 'accel_open')::int not between 3 and 600
     or (r ->> 'accel_bid')::int not between 3 and 600
     or (r ->> 'rtm_seconds')::int not between 3 and 600
     or r ->> 'timer_mode' not in ('clock', 'hammer')
     or r ->> 'accel_picker' not in ('teams', 'auctioneer')
     or r ->> 'upcoming' not in ('all', 'set', 'none')
     or jsonb_array_length(r -> 'base_prices') = 0
     or jsonb_array_length(r -> 'ladder') = 0 then
    perform app.fail('bad_rules');
  end if;
  if exists (select 1 from jsonb_array_elements(r -> 'base_prices') x
             where jsonb_typeof(x) <> 'number' or (x #>> '{}')::bigint < 1) then
    perform app.fail('bad_rules');
  end if;
  steps := jsonb_array_length(r -> 'ladder');
  for step in select * from jsonb_array_elements(r -> 'ladder') loop
    i := i + 1;
    if coalesce((step ->> 'step')::bigint, 0) < 1 then perform app.fail('bad_rules'); end if;
    -- Bounds rise, and only the last step is open ended.
    if i < steps then
      if coalesce((step ->> 'below')::bigint, 0) <= previous then
        perform app.fail('bad_rules');
      end if;
      previous := (step ->> 'below')::bigint;
    elsif step ->> 'below' is not null then
      perform app.fail('bad_rules');
    end if;
  end loop;
  return r;
end $$;

create function app.money(v bigint) returns text language sql immutable as $$
  select case
    when abs(v) >= 10000000 then rtrim(rtrim(to_char(v / 10000000.0, 'FM999999990.99'), '0'), '.') || ' Cr'
    when abs(v) >= 100000 then rtrim(rtrim(to_char(v / 100000.0, 'FM999999990.99'), '0'), '.') || ' L'
    else v::text
  end
$$;

create function app.bump(room uuid) returns void language sql
security definer set search_path = public, pg_temp as $$
  insert into room_pulse (room_id, version) values (room, 1)
  on conflict (room_id) do update set version = room_pulse.version + 1
$$;

create function app.log(room uuid, kind text, message text,
  override boolean default false, private_team uuid default null)
returns void language sql security definer set search_path = public, pg_temp as $$
  insert into events (room_id, kind, message, override, private_team)
  values (room, kind, message, override, private_team)
$$;

-- Locks the room for the rest of the transaction, so actions cannot overlap.
create function app.lock_room(room uuid) returns public.rooms language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms;
begin
  select * into r from rooms where id = room for update;
  if r.id is null then perform app.deny(); end if;
  return r;
end $$;

create function app.host(room uuid) returns public.rooms language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.lock_room(room);
begin
  if r.auctioneer is distinct from auth.uid() then perform app.deny(); end if;
  if r.status = 'cancelled' then perform app.fail('room_closed'); end if;
  return r;
end $$;

-- The caller's enabled team in a room.
create function app.my_team(room uuid) returns uuid language plpgsql
security definer set search_path = public, pg_temp as $$
declare t uuid;
begin
  select team_id into t from members
   where room_id = room and user_id = auth.uid()
     and role = 'owner' and status = 'enabled';
  if t is null then perform app.deny(); end if;
  return t;
end $$;

create function app.purse(team uuid) returns bigint language sql stable
security definer set search_path = public, pg_temp as $$
  select coalesce(sum(amount), 0)::bigint from point_entries where team_id = team
$$;

-- What the team has committed to in a bid it currently leads.
create function app.committed(team uuid) returns bigint language sql stable
security definer set search_path = public, pg_temp as $$
  select coalesce(max(l.price), 0)::bigint from lots l
    join rooms r on r.current_lot = l.id
   where l.leader = team and l.status not in ('sold', 'unsold', 'held', 'withdrawn')
$$;

create function app.new_code() returns text language plpgsql
security definer set search_path = public, pg_temp as $$
declare
  letters constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  fresh text;
begin
  loop
    select 'CRX' || string_agg(substr(letters, 1 + floor(random() * length(letters))::int, 1), '')
      into fresh from generate_series(1, 5);
    exit when not exists (select 1 from rooms where code = fresh);
  end loop;
  return fresh;
end $$;

create function public.default_rules() returns jsonb language sql
security definer set search_path = public, pg_temp as $$ select app.default_rules() $$;

create function public.create_room(name text, scheduled_at timestamptz default null,
  rules jsonb default '{}') returns uuid language plpgsql
security definer set search_path = public, pg_temp as $$
declare room uuid;
begin
  if auth.uid() is null then perform app.deny(); end if;
  insert into rooms (code, name, scheduled_at, auctioneer, rules)
  values (app.new_code(), btrim(create_room.name), create_room.scheduled_at,
          auth.uid(), app.merge_rules(app.default_rules(), create_room.rules))
  returning id into room;
  perform app.bump(room);
  return room;
end $$;

create function public.save_rules(room uuid, change jsonb) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); merged jsonb; k text;
begin
  merged := app.merge_rules(r.rules, change);
  for k in select key from jsonb_each(merged) where value is distinct from r.rules -> key loop
    if r.status <> 'lobby' and k in ('min_teams', 'max_teams', 'rtm_limit', 'retention_on',
        'retention_costs', 'retention_uncapped', 'flags') then
      perform app.fail('before_start_only');
    end if;
    -- What decides a bid cannot move under a player who is up.
    if k not in ('purse', 'late_join', 'watchers', 'timer_mode', 'alert', 'auto_next',
          'show_history', 'upcoming')
       and exists (select 1 from lots where id = r.current_lot
                     and status not in ('sold', 'unsold', 'held', 'withdrawn')) then
      perform app.fail('between_players');
    end if;
  end loop;
  update rooms set rules = merged where id = room;
  if r.status = 'live' then
    perform app.log(room, 'rules', 'The auctioneer changed the rules');
  end if;
  perform app.bump(room);
end $$;

create function public.set_room_access(room uuid, locked boolean default null,
  new_code boolean default false) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  update rooms r set locked = coalesce(set_room_access.locked, r.locked),
    code = case when set_room_access.new_code then app.new_code() else r.code end
   where r.id = room;
  perform app.bump(room);
end $$;

create function public.cancel_room(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.status <> 'lobby' then perform app.fail('already_started'); end if;
  update rooms set status = 'cancelled' where id = room;
  perform app.bump(room);
end $$;

-- A wrong code is returned, not raised, so the attempt is remembered.
create function public.join_room(code text, as_role text, team_name text default null,
  short_code text default null, colour text default null, team uuid default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r rooms;
  m members;
  new_team uuid;
  who text;
  wanted text := upper(regexp_replace(coalesce(join_room.code, ''), '\s', '', 'g'));
begin
  if auth.uid() is null then perform app.deny(); end if;
  if as_role not in ('owner', 'watcher') then perform app.fail('bad_request'); end if;
  if (select count(*) from join_failures
       where user_id = auth.uid() and at > now() - interval '10 minutes') >= 10 then
    return jsonb_build_object('error', 'rate_limited');
  end if;
  select * into r from rooms where rooms.code = wanted and status <> 'cancelled' for update;
  if r.id is null then
    insert into join_failures (user_id) values (auth.uid());
    return jsonb_build_object('error', 'bad_code');
  end if;
  if r.auctioneer = auth.uid() then return jsonb_build_object('room', r.id); end if;

  select * into m from members where room_id = r.id and user_id = auth.uid();
  if m.id is not null and m.status in ('waiting', 'enabled', 'suspended') then
    return jsonb_build_object('room', r.id);
  end if;
  if m.status = 'removed' then perform app.fail('removed'); end if;
  if r.locked then perform app.fail('room_locked'); end if;
  if r.status = 'finished' then perform app.fail('room_closed'); end if;
  select p.full_name into who from profiles p where p.id = auth.uid();

  if as_role = 'watcher' then
    if not (r.rules ->> 'watchers')::boolean then perform app.fail('no_watchers'); end if;
    if not exists (select 1 from teams t where t.id = join_room.team and t.room_id = r.id) then
      perform app.fail('bad_team');
    end if;
    new_team := join_room.team;
  else
    if r.status = 'live' and not (r.rules ->> 'late_join')::boolean then
      perform app.fail('room_locked');
    end if;
    if (select count(*) from members where room_id = r.id and role = 'owner'
          and status in ('waiting', 'enabled', 'suspended')) >= (r.rules ->> 'max_teams')::int then
      perform app.fail('room_full');
    end if;
    if exists (select 1 from teams where room_id = r.id
                 and lower(name) = lower(btrim(coalesce(team_name, '')))) then
      -- A declined owner asking again keeps their own team name.
      if m.team_id is null or not exists (select 1 from teams where id = m.team_id
           and lower(name) = lower(btrim(team_name))) then
        perform app.fail('name_taken');
      end if;
      new_team := m.team_id;
    else
      insert into teams (room_id, name, short_code, colour)
      values (r.id, btrim(coalesce(team_name, '')), upper(btrim(coalesce(short_code, ''))),
              coalesce(join_room.colour, '#B7F34A'))
      returning id into new_team;
    end if;
  end if;

  insert into members (room_id, user_id, team_id, display_name, role)
  values (r.id, auth.uid(), new_team, coalesce(who, 'Player'), as_role)
  on conflict (room_id, user_id) do update
    set status = 'waiting', team_id = excluded.team_id, role = excluded.role;
  perform app.bump(r.id);
  return jsonb_build_object('room', r.id);
end $$;

create function app.enable(r public.rooms, m public.members, purse bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update members set status = 'enabled' where id = m.id;
  -- A team is funded once, however often its owner comes and goes.
  if m.role = 'owner' and not exists (select 1 from point_entries where team_id = m.team_id) then
    insert into point_entries (room_id, team_id, amount, kind, reason)
    values (r.id, m.team_id, coalesce(purse, (r.rules ->> 'purse')::bigint), 'grant', 'Opening purse');
  end if;
end $$;

-- take_over hands an existing team, with its squad and purse, to this owner.
create function public.enable_member(room uuid, member uuid, purse bigint default null,
  take_over uuid default null) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); m members; old uuid;
begin
  select * into m from members where id = member and room_id = room;
  if m.id is null then perform app.deny(); end if;
  if purse is not null and purse < 0 then perform app.fail('bad_amount'); end if;
  if take_over is not null then
    if m.role <> 'owner' or not exists (select 1 from teams where id = take_over and room_id = room) then
      perform app.fail('bad_team');
    end if;
    if exists (select 1 from members where team_id = take_over and role = 'owner'
                 and status in ('enabled', 'suspended')) then
      perform app.fail('team_has_owner');
    end if;
    old := m.team_id;
    update members set team_id = take_over where id = member;
    delete from teams t where t.id = old and t.id <> take_over
      and not exists (select 1 from point_entries p where p.team_id = t.id);
    m.team_id := take_over;
  end if;
  if m.role = 'watcher' and not (r.rules ->> 'watchers')::boolean then
    perform app.fail('no_watchers');
  end if;
  perform app.enable(r, m, purse);
  perform app.bump(room);
end $$;

create function public.enable_all(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); m members;
begin
  for m in select * from members where room_id = room and status = 'waiting'
             and (role = 'owner' or (r.rules ->> 'watchers')::boolean) loop
    perform app.enable(r, m, null);
  end loop;
  perform app.bump(room);
end $$;

create function public.set_member_status(room uuid, member uuid, status text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); m members;
begin
  select * into m from members x where x.id = member and x.room_id = room;
  if m.id is null then perform app.deny(); end if;
  if set_member_status.status not in ('suspended', 'declined', 'removed', 'enabled') then
    perform app.fail('bad_request');
  end if;
  if set_member_status.status = 'enabled' and m.status <> 'suspended' then
    perform app.fail('bad_request');
  end if;
  update members x set status = set_member_status.status where x.id = member;
  -- A leading team that is taken out stops the auction until the auctioneer decides.
  if set_member_status.status in ('suspended', 'removed') and m.role = 'owner'
     and app.committed(m.team_id) > 0 and not r.paused then
    perform app.pause(room);
  end if;
  perform app.bump(room);
end $$;

create function public.adjust_points(room uuid, team uuid, amount bigint, reason text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); t teams;
begin
  select * into t from teams x where x.id = adjust_points.team and x.room_id = room;
  if t.id is null then perform app.deny(); end if;
  if coalesce(amount, 0) = 0 then perform app.fail('bad_amount'); end if;
  if btrim(coalesce(reason, '')) = '' then perform app.fail('reason_required'); end if;
  if amount < 0 and app.purse(t.id) + amount < app.committed(t.id) then
    perform app.fail('below_commitment');
  end if;
  insert into point_entries (room_id, team_id, amount, kind, reason)
  values (room, t.id, amount, 'adjust', btrim(reason));
  perform app.log(room, 'points',
    t.name || case when amount > 0 then ' given ' else ' charged ' end
      || app.money(abs(amount)) || ': ' || btrim(reason),
    true, case when (r.rules ->> 'show_purses')::boolean then null else t.id end);
  perform app.bump(room);
end $$;

create function public.set_team(room uuid, team uuid, name text, short_code text, colour text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.lock_room(room);
begin
  if r.auctioneer is distinct from auth.uid() and app.my_team(room) <> team then
    perform app.deny();
  end if;
  update teams t set name = btrim(set_team.name), short_code = upper(btrim(set_team.short_code)),
    colour = set_team.colour
   where t.id = team and t.room_id = room;
  perform app.bump(room);
end $$;

create function public.save_template(name text, rules jsonb) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare id uuid;
begin
  if auth.uid() is null then perform app.deny(); end if;
  insert into templates (owner, name, rules)
  values (auth.uid(), btrim(save_template.name),
          app.merge_rules(app.default_rules(), save_template.rules))
  on conflict on constraint templates_owner_name_key do update set rules = excluded.rules
  returning templates.id into id;
  return id;
end $$;

create function public.my_templates() returns jsonb language sql stable
security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'rules', rules) order by name), '[]')
    from templates where owner = auth.uid()
$$;

create function public.delete_template(template uuid) returns void language sql
security definer set search_path = public, pg_temp as $$
  delete from templates where id = template and owner = auth.uid()
$$;
