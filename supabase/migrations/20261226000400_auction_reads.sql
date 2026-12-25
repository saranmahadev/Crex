-- What each person may see, and which functions the app may call.

create function public.my_rooms() returns jsonb language sql stable
security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(x.room order by x.at desc), '[]') from (
    select r.created_at as at, jsonb_build_object(
      'id', r.id, 'name', r.name, 'status', r.status, 'auctioneer', r.auctioneer = auth.uid(),
      'member_status', m.status, 'role', m.role, 'team', t.name,
      'teams', (select count(*) from members o where o.room_id = r.id
                  and o.role = 'owner' and o.status = 'enabled')) as room
    from rooms r
    left join members m on m.room_id = r.id and m.user_id = auth.uid()
    left join teams t on t.id = m.team_id
    where r.status <> 'cancelled'
      and (r.auctioneer = auth.uid() or (m.id is not null and m.status <> 'removed'))) x
$$;

-- The teams a watcher may choose from, given the code.
create function public.teams_for_code(code text) returns jsonb language sql stable
security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name,
    'short_code', t.short_code, 'owner', m.display_name) order by t.name), '[]')
  from rooms r
  join members m on m.room_id = r.id and m.role = 'owner' and m.status = 'enabled'
  join teams t on t.id = m.team_id
  where r.code = upper(regexp_replace(teams_for_code.code, '\s', '', 'g'))
    and r.status in ('lobby', 'live') and (r.rules ->> 'watchers')::boolean
    and not r.locked and auth.uid() is not null
$$;

create function public.room_snapshot(room uuid) returns jsonb language plpgsql
security definer set search_path = public, pg_temp as $$
declare
  r rooms;
  m members;
  host boolean;
  mine uuid;
  purses boolean;
  leader boolean;
  history boolean;
  upcoming text;
  l lots;
  open_lot boolean;
  lot jsonb;
  current_set uuid;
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
  upcoming := case when host then 'all' else r.rules ->> 'upcoming' end;

  select * into l from lots where id = r.current_lot;
  open_lot := l.id is not null and l.status not in ('sold', 'unsold', 'held', 'withdrawn');
  select set_id into current_set from players where id = l.player_id;
  if current_set is null then
    select set_id into current_set from players where id = app.next_player(room);
  end if;

  if l.id is not null then
    lot := jsonb_build_object(
      'id', l.id, 'player', l.player_id, 'status', l.status, 'base_price', l.base_price,
      'price', l.price, 'closed', l.closed, 'ends_at', l.ends_at, 'remaining_ms', l.remaining_ms,
      'hammer_call', l.hammer_call,
      'next_amount', app.next_amount(r, l),
      'leader', case when leader or not open_lot or l.leader = mine then l.leader end,
      'has_leader', l.leader is not null,
      'rtm_team', l.rtm_team,
      'blocked', case when open_lot and mine is not null then coalesce(
          case when (select frozen from teams where id = mine) then 'frozen' end,
          (select app.squad_block(r, mine, p, app.next_amount(r, l)) from players p where p.id = l.player_id)) end,
      'bids', case when history then (
          select coalesce(jsonb_agg(jsonb_build_object(
              'team', case when leader or not open_lot or b.team_id = mine then b.team_id end,
              'amount', b.amount, 'at', b.created_at, 'by_auctioneer', b.by_auctioneer)
            order by b.id desc), '[]')
          from (select * from bids where lot_id = l.id order by id desc limit 30) b)
        else '[]'::jsonb end);
  end if;

  result := jsonb_set(result, '{room}', result -> 'room' || jsonb_build_object(
    'code', case when host or r.status = 'lobby' then r.code end,
    'paused', r.paused, 'break_ends_at', r.break_ends_at, 'locked', r.locked,
    'order_locked', r.order_locked, 'accelerated', r.accelerated,
    'practice', r.practice is not null));

  return result || jsonb_build_object(
    'rules', r.rules,
    'teams', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', t.id, 'name', t.name, 'short_code', t.short_code, 'colour', t.colour,
        'frozen', t.frozen,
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
          'position', case when upcoming = 'all' or (upcoming = 'set' and p.set_id is not distinct from current_set)
                           then p.position end,
          'team', case when purses or p.team_id = mine then p.team_id end,
          'price', p.price, 'acquired', p.acquired))
        -- Without this, the order of the list would give the running order away.
        order by case when upcoming = 'all' then p.position end, lower(p.name)), '[]')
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
          'target', p.target, 'note', p.note)), '[]')
        from plans p where p.team_id = mine),
    'shortlist', (select coalesce(jsonb_agg(jsonb_build_object('player', s.player_id, 'teams', s.n)), '[]')
        from (select x.player_id, count(*) n from shortlists x join teams t on t.id = x.team_id
               where t.room_id = room and (host or x.team_id = mine) group by x.player_id) s),
    'imports', case when host and r.status = 'lobby' then (
        select coalesce(jsonb_agg(id order by created_at desc), '[]') from import_batches where room_id = room)
      else '[]'::jsonb end);
end $$;

-- Photos are stored in Supabase Storage, one folder per room.
create function public.hosts_folder(folder text) returns boolean language sql stable
security definer set search_path = public, pg_temp as $$
  select exists (select 1 from rooms where id::text = folder and auctioneer = auth.uid())
$$;

do $$ begin
  if to_regclass('storage.objects') is not null then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('player-photos', 'player-photos', true, 2097152, '{image/jpeg,image/png,image/webp}')
    on conflict (id) do nothing;
    execute $p$
      create policy "auctioneer manages player photos" on storage.objects for all to authenticated
      using (bucket_id = 'player-photos' and public.hosts_folder((storage.foldername(name))[1]))
      with check (bucket_id = 'player-photos' and public.hosts_folder((storage.foldername(name))[1]))
    $p$;
  end if;
end $$;

-- Helpers stay private. Signed-in users may call the public functions only.
revoke execute on all functions in schema app from public;
grant execute on function app.can_watch(uuid) to authenticated;

do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.prosecdef
      and p.proname <> 'handle_new_user' loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
