-- The player pool: add, edit, delete, import, sets, shuffle, retention, plans.

create function app.player_of(room uuid, player uuid) returns public.players
language plpgsql security definer set search_path = public, pg_temp as $$
declare p players;
begin
  select * into p from players where id = player and room_id = room;
  if p.id is null then perform app.deny(); end if;
  return p;
end $$;

create function app.has_bids(player uuid) returns boolean language sql stable
security definer set search_path = public, pg_temp as $$
  select exists (select 1 from lots l join rooms r on r.current_lot = l.id
                  where l.player_id = player and l.price is not null
                    and l.status not in ('sold', 'unsold', 'held', 'withdrawn'))
$$;

-- Writes only the fields present in the change. Returns the player's id.
create function app.write_player(room uuid, player uuid, j jsonb) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare p players;
begin
  if player is null then
    if btrim(coalesce(j ->> 'name', '')) = '' or j ->> 'role' is null or j ->> 'base_price' is null then
      perform app.fail('player_incomplete');
    end if;
    insert into players (room_id, name, role, base_price, position)
    values (room, btrim(j ->> 'name'), j ->> 'role', (j ->> 'base_price')::bigint,
            (select coalesce(max(position), 0) + 1 from players where room_id = room))
    returning id into player;
  end if;
  p := app.player_of(room, player);
  if j ? 'base_price' and (j ->> 'base_price')::bigint <> p.base_price and app.has_bids(player) then
    perform app.fail('price_locked');
  end if;
  update players set
    name = case when j ? 'name' then btrim(j ->> 'name') else name end,
    role = case when j ? 'role' then j ->> 'role' else role end,
    base_price = case when j ? 'base_price' then (j ->> 'base_price')::bigint else base_price end,
    batting = case when j ? 'batting' then nullif(btrim(j ->> 'batting'), '') else batting end,
    bowling = case when j ? 'bowling' then nullif(btrim(j ->> 'bowling'), '') else bowling end,
    marquee = case when j ? 'marquee' then (j ->> 'marquee')::boolean else marquee end,
    capped = case when j ? 'capped' then (j ->> 'capped')::boolean else capped end,
    u19 = case when j ? 'u19' then (j ->> 'u19')::boolean else u19 end,
    overseas = case when j ? 'overseas' then (j ->> 'overseas')::boolean else overseas end,
    flags = case when j ? 'flags' then array(select jsonb_array_elements_text(j -> 'flags')) else flags end,
    previous_team = case when j ? 'previous_team' then nullif(btrim(j ->> 'previous_team'), '') else previous_team end,
    matches = case when j ? 'matches' then (j ->> 'matches')::int else matches end,
    runs = case when j ? 'runs' then (j ->> 'runs')::int else runs end,
    strike_rate = case when j ? 'strike_rate' then (j ->> 'strike_rate')::numeric else strike_rate end,
    wickets = case when j ? 'wickets' then (j ->> 'wickets')::int else wickets end,
    economy = case when j ? 'economy' then (j ->> 'economy')::numeric else economy end,
    photo_url = case when j ? 'photo_url' then nullif(j ->> 'photo_url', '') else photo_url end
   where id = player;
  -- A new base price applies to a lot nobody has bid on.
  update lots set base_price = (select base_price from players where id = player)
   where player_id = player and price is null and status = 'open';
  return player;
end $$;

create function public.save_player(room uuid, player uuid, data jsonb) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); id uuid;
begin
  id := app.write_player(room, player, data);
  if r.status = 'live' and player is not null then
    perform app.log(room, 'player',
      (select name from players where players.id = save_player.player) || ' was edited', true);
  end if;
  perform app.bump(room);
  return id;
end $$;

create function public.delete_players(room uuid, players uuid[]) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); p public.players; id uuid;
begin
  foreach id in array players loop
    p := app.player_of(room, id);
    if p.status = 'sold' then perform app.fail('player_sold'); end if;
    if p.status = 'on_block' then perform app.fail('player_on_block'); end if;
    delete from public.players x where x.id = p.id;
    if r.status = 'live' then
      perform app.log(room, 'player', p.name || ' was removed from the pool', true);
    end if;
  end loop;
  perform app.bump(room);
end $$;

create function public.bulk_edit_players(room uuid, players uuid[], change jsonb)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare id uuid;
begin
  perform app.host(room);
  if change - array['base_price', 'marquee', 'capped', 'u19', 'overseas'] <> '{}'::jsonb then
    perform app.fail('bad_request');
  end if;
  foreach id in array players loop
    perform app.write_player(room, id, change);
  end loop;
  perform app.bump(room);
end $$;

create function app.set_named(room uuid, label text) returns uuid language plpgsql
security definer set search_path = public, pg_temp as $$
declare s uuid;
begin
  select id into s from sets where room_id = room and lower(name) = lower(btrim(label));
  if s is null then
    insert into sets (room_id, name, position)
    values (room, btrim(label), (select coalesce(max(position), 0) + 1 from sets where room_id = room))
    returning id into s;
  end if;
  return s;
end $$;

-- All rows are saved, or none are. Each row may carry id (to update) and set.
create function public.import_players(room uuid, rows jsonb) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  batch uuid;
  j jsonb;
  target uuid;
  saved uuid;
  before jsonb := '[]';
  fields constant text[] := array['id', 'set'];
  i int := 0;
begin
  perform app.host(room);
  if jsonb_typeof(rows) <> 'array' or jsonb_array_length(rows) > 1000 then
    perform app.fail('too_many_rows');
  end if;
  insert into import_batches (room_id) values (room) returning id into batch;
  for j in select * from jsonb_array_elements(rows) loop
    i := i + 1;
    target := nullif(j ->> 'id', '')::uuid;
    begin
      if target is not null then
        before := before || to_jsonb(app.player_of(room, target));
      end if;
      saved := app.write_player(room, target, j - fields);
      if target is null then update players set import_batch = batch where id = saved; end if;
      if coalesce(btrim(j ->> 'set'), '') <> '' then
        update players set set_id = app.set_named(room, j ->> 'set') where id = saved;
      end if;
    exception
      when check_violation or invalid_text_representation or numeric_value_out_of_range then
        perform app.fail('bad_row_' || i);
    end;
  end loop;
  update import_batches set replaced = before where id = batch;
  perform app.bump(room);
  return batch;
end $$;

create function public.undo_import(room uuid, batch uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); b import_batches; old jsonb;
begin
  if r.status <> 'lobby' then perform app.fail('already_started'); end if;
  select * into b from import_batches where id = batch and room_id = room;
  if b.id is null then perform app.deny(); end if;
  delete from players where import_batch = batch and status <> 'sold';
  for old in select * from jsonb_array_elements(b.replaced) loop
    perform app.write_player(room, (old ->> 'id')::uuid,
      old - array['id', 'room_id', 'set_id', 'position', 'status', 'team_id', 'price',
                  'acquired', 'import_batch', 'created_at']);
  end loop;
  delete from import_batches where id = batch;
  perform app.bump(room);
end $$;

create function app.auto_set(p public.players) returns text language sql immutable as $$
  select case
    when p.marquee then 'Marquee'
    when p.u19 then 'U19'
    when p.overseas then 'Foreign'
    else case when p.capped then '' else 'Uncapped ' end ||
      case
        when p.role = 'batter' then case when p.capped then 'Batters' else 'batters' end
        when p.role = 'allrounder' then case when p.capped then 'All-rounders' else 'all-rounders' end
        when p.role = 'keeper' then case when p.capped then 'Wicketkeepers' else 'wicketkeepers' end
        when coalesce(p.bowling, '') ilike '%spin%' then case when p.capped then 'Spinners' else 'spinners' end
        else case when p.capped then 'Fast bowlers' else 'fast bowlers' end
      end
  end
$$;

-- Rebuilds the standard sets. Only before the auction starts.
create function public.build_sets(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare
  r rooms := app.host(room);
  label text;
begin
  if r.status <> 'lobby' then perform app.fail('already_started'); end if;
  if r.order_locked then perform app.fail('order_locked'); end if;
  delete from sets where room_id = room;
  foreach label in array array['Marquee', 'Batters', 'All-rounders', 'Wicketkeepers',
    'Fast bowlers', 'Spinners', 'Uncapped batters', 'Uncapped all-rounders',
    'Uncapped wicketkeepers', 'Uncapped fast bowlers', 'Uncapped spinners', 'U19', 'Foreign'] loop
    if exists (select 1 from players p where p.room_id = room and app.auto_set(p) = label) then
      update players p set set_id = app.set_named(room, label)
       where p.room_id = room and app.auto_set(p) = label;
    end if;
  end loop;
  perform app.bump(room);
end $$;

create function public.save_set(room uuid, set_id uuid, name text) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare id uuid;
begin
  perform app.host(room);
  if set_id is null then
    id := app.set_named(room, name);
  else
    update sets s set name = btrim(save_set.name)
     where s.id = save_set.set_id and s.room_id = room returning s.id into id;
    if id is null then perform app.deny(); end if;
  end if;
  perform app.bump(room);
  return id;
end $$;

-- Its players keep their order and become unassigned.
create function public.delete_set(room uuid, set_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  delete from sets s where s.id = delete_set.set_id and s.room_id = room;
  perform app.bump(room);
end $$;

create function public.order_sets(room uuid, sets uuid[]) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.order_locked then perform app.fail('order_locked'); end if;
  update public.sets s set position = x.i
    from unnest(order_sets.sets) with ordinality x(id, i)
   where s.id = x.id and s.room_id = room;
  perform app.bump(room);
end $$;

-- Gives the listed players these places, and optionally moves them to a set.
create function public.order_players(room uuid, players uuid[], set_id uuid default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if set_id is not null and not exists
      (select 1 from sets s where s.id = order_players.set_id and s.room_id = room) then
    perform app.deny();
  end if;
  update public.players p set position = x.i,
      set_id = coalesce(order_players.set_id, p.set_id)
    from unnest(order_players.players) with ordinality x(id, i)
   where p.id = x.id and p.room_id = room;
  perform app.bump(room);
end $$;

-- mode: 'within' (one set or every set), 'sets' (the order of sets) or 'all'.
create function public.shuffle(room uuid, mode text, set_id uuid default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.order_locked then perform app.fail('order_locked'); end if;
  if mode = 'within' then
    update players p set position = x.i from (
      select id, row_number() over (order by random()) i from players
       where room_id = room and status = 'waiting'
         and (shuffle.set_id is null or players.set_id = shuffle.set_id)) x
     where p.id = x.id;
  elsif mode = 'sets' then
    if r.status <> 'lobby' then perform app.fail('already_started'); end if;
    update sets s set position = x.i from (
      select id, row_number() over (order by random()) i from sets where room_id = room) x
     where s.id = x.id;
  elsif mode = 'all' then
    if r.status <> 'lobby' then perform app.fail('already_started'); end if;
    delete from sets where room_id = room;
    update players set set_id = app.set_named(room, 'Mixed pool') where room_id = room;
    update players p set position = x.i from (
      select id, row_number() over (order by random()) i from players where room_id = room) x
     where p.id = x.id;
  else
    perform app.fail('bad_request');
  end if;
  perform app.bump(room);
end $$;

create function public.lock_order(room uuid, locked boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  update rooms set order_locked = lock_order.locked where id = room;
  perform app.bump(room);
end $$;

-- Cards a team may still use. Retentions come out of the same limit.
create function app.rtm_left(r public.rooms, team uuid) returns int language sql stable
security definer set search_path = public, pg_temp as $$
  select case when not (r.rules ->> 'rtm_on')::boolean then 0 else greatest(0,
    (r.rules ->> 'rtm_limit')::int
    - (select count(*) from players where team_id = team and acquired = 'retained')::int
    - (select rtm_used from teams where id = team)) end
$$;

create function public.retain_player(room uuid, player uuid, team uuid, cost bigint)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room); p players; t teams;
begin
  if r.status <> 'lobby' then perform app.fail('already_started'); end if;
  if not (r.rules ->> 'retention_on')::boolean then perform app.fail('retention_off'); end if;
  p := app.player_of(room, player);
  select * into t from teams x where x.id = retain_player.team and x.room_id = room;
  if t.id is null or not exists (select 1 from point_entries where team_id = t.id) then
    perform app.fail('bad_team');
  end if;
  if p.status <> 'waiting' then perform app.fail('player_sold'); end if;
  if coalesce(cost, -1) < 0 or cost > app.purse(t.id) then perform app.fail('over_purse'); end if;
  if (select count(*) from players where team_id = t.id and acquired = 'retained')
       >= (r.rules ->> 'rtm_limit')::int then
    perform app.fail('retention_limit');
  end if;
  update players set status = 'sold', team_id = t.id, price = cost, acquired = 'retained' where id = p.id;
  insert into point_entries (room_id, team_id, amount, kind, reason, player_id)
  values (room, t.id, -cost, 'retention', 'Retained ' || p.name, p.id);
  perform app.log(room, 'retention', t.name || ' retained ' || p.name || ' for ' || app.money(cost));
  perform app.bump(room);
end $$;

-- A team's own notes on a player. Nobody else can read them.
create function public.set_plan(room uuid, player uuid, starred boolean,
  target bigint default null, note text default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare t uuid := app.my_team(room);
begin
  perform app.player_of(room, player);
  if not starred and target is null and coalesce(btrim(note), '') = '' then
    delete from plans where team_id = t and player_id = player;
  else
    insert into plans (team_id, player_id, starred, target, note)
    values (t, player, starred, target, nullif(btrim(note), ''))
    on conflict (team_id, player_id) do update
      set starred = excluded.starred, target = excluded.target, note = excluded.note;
  end if;
  perform app.bump(room);
end $$;

create function public.set_shortlist(room uuid, players uuid[]) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.lock_room(room); t uuid := app.my_team(room);
begin
  if not (r.rules ->> 'accel_on')::boolean or r.rules ->> 'accel_picker' <> 'teams' then
    perform app.fail('accel_off');
  end if;
  delete from shortlists where team_id = t;
  insert into shortlists (team_id, player_id)
  select t, p.id from public.players p
   where p.room_id = room and p.status = 'unsold' and p.id = any (set_shortlist.players);
  perform app.bump(room);
end $$;
