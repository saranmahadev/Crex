-- Voice and video calls. Media goes phone to phone; this decides who is on a
-- call, what the auctioneer allows, and carries the signalling.

create table public.calls (
  room_id uuid primary key references public.rooms (id) on delete cascade,
  id uuid not null default gen_random_uuid(),
  mode text not null default 'voice' check (mode in ('voice', 'balanced', 'all')),
  muted_on_join boolean not null default true,
  cameras_allowed boolean not null default true,
  watchers_allowed boolean not null default false,
  speaker uuid,
  started_at timestamptz not null default now(),
  ended_at timestamptz
);

create sequence public.call_sessions;

create table public.call_people (
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  -- A new number at every join, so old signals cannot reach a new connection.
  session bigint not null default 0,
  joined_at timestamptz not null default clock_timestamp(),
  last_seen timestamptz not null default now(),
  gone boolean not null default false,
  mic boolean not null default false,
  cam boolean not null default false,
  hand boolean not null default false,
  save_data boolean not null default false,
  mic_blocked boolean not null default false,
  cam_blocked boolean not null default false,
  removed boolean not null default false,
  -- Counters the auctioneer raises; the phone acts when one changes.
  mutes int not null default 0,
  cam_offs int not null default 0,
  asks int not null default 0,
  primary key (room_id, user_id)
);

alter table public.calls enable row level security;
alter table public.call_people enable row level security;
revoke all on public.calls, public.call_people from anon, authenticated;
revoke all on sequence public.call_sessions from anon, authenticated;

-- 'host', 'owner' or 'watcher' for someone allowed in the room, else null.
create function app.call_role(room uuid, who uuid) returns text language sql stable
security definer set search_path = public, pg_temp as $$
  select case
    when (select auctioneer from rooms where id = room) = who then 'host'
    else (select role from members
           where room_id = room and user_id = who and status = 'enabled')
  end
$$;

-- People on the call now. A phone that stops checking in drops out.
create function app.call_live(room uuid) returns setof public.call_people
language sql stable security definer set search_path = public, pg_temp as $$
  select p.* from call_people p join calls c on c.room_id = p.room_id
   where p.room_id = room and c.ended_at is null and not p.gone and not p.removed
     and p.last_seen > now() - interval '30 seconds'
     and app.call_role(room, p.user_id) is not null
     and (app.call_role(room, p.user_id) <> 'watcher' or c.watchers_allowed)
$$;

create function app.call_changed(room uuid) returns void language plpgsql
security definer set search_path = public, pg_temp as $$
begin
  perform realtime.send('{}'::jsonb, 'changed', 'call:' || room, true);
end $$;

create function app.call_on(room uuid) returns public.calls language plpgsql
security definer set search_path = public, pg_temp as $$
declare c calls;
begin
  select * into c from calls where room_id = room and ended_at is null;
  if c.room_id is null then perform app.fail('call_over'); end if;
  return c;
end $$;

-- The phone that picks the speaker: the auctioneer's, else the earliest.
create function app.call_leader(room uuid) returns uuid language sql stable
security definer set search_path = public, pg_temp as $$
  select p.user_id from app.call_live(room) p
   order by (app.call_role(room, p.user_id) = 'host') desc, p.joined_at limit 1
$$;

create function public.call_start(room uuid, mode text default 'voice',
  muted_on_join boolean default true, cameras_allowed boolean default true,
  watchers_allowed boolean default false) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms := app.host(room);
begin
  if r.status not in ('lobby', 'live') then perform app.fail('room_closed'); end if;
  if exists (select 1 from calls c where c.room_id = room and c.ended_at is null) then
    return;
  end if;
  delete from calls c where c.room_id = room;
  delete from call_people p where p.room_id = room;
  insert into calls (room_id, mode, muted_on_join, cameras_allowed, watchers_allowed)
    values (room, mode, muted_on_join, cameras_allowed, watchers_allowed);
  perform app.call_changed(room);
end $$;

create function public.call_end(room uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  update calls c set ended_at = now() where c.room_id = room and c.ended_at is null;
  perform app.call_changed(room);
end $$;

create function public.call_mode(room uuid, mode text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  perform app.call_on(room);
  update calls c set mode = call_mode.mode where c.room_id = room;
  perform app.call_changed(room);
end $$;

create function public.call_join(room uuid, mic boolean default false,
  cam boolean default false) returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  c calls;
  role text := app.call_role(room, auth.uid());
  mine call_people;
  bumped uuid;
  fresh bigint := nextval('call_sessions');
begin
  -- Joins queue up, so the last place cannot be taken twice.
  perform app.lock_room(room);
  if role is null then perform app.deny(); end if;
  c := app.call_on(room);
  if role = 'watcher' and not c.watchers_allowed then perform app.fail('call_watchers'); end if;
  select * into mine from call_people p where p.room_id = room and p.user_id = auth.uid();
  if mine.removed then perform app.fail('call_removed'); end if;
  if (select count(*) from app.call_live(room) p where p.user_id <> auth.uid()) >= 10 then
    if role <> 'watcher' then
      select p.user_id into bumped from app.call_live(room) p
       where app.call_role(room, p.user_id) = 'watcher' order by p.joined_at desc limit 1;
    end if;
    if bumped is null then perform app.fail('call_full'); end if;
    update call_people p set gone = true where p.room_id = room and p.user_id = bumped;
  end if;
  insert into call_people (room_id, user_id) values (room, auth.uid())
    on conflict (room_id, user_id) do nothing;
  update call_people p set
      session = fresh, gone = false, last_seen = now(), joined_at = clock_timestamp(),
      hand = false,
      mic = call_join.mic and not p.mic_blocked,
      cam = call_join.cam and not p.cam_blocked and c.cameras_allowed
   where p.room_id = room and p.user_id = auth.uid();
  perform app.call_changed(room);
  return fresh;
end $$;

create function public.call_leave(room uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update call_people p set gone = true
   where p.room_id = room and p.user_id = auth.uid() and not p.gone;
  if found then perform app.call_changed(room); end if;
end $$;

-- A phone on the call reports its own switches every few seconds.
create function public.call_beat(room uuid, mic boolean, cam boolean,
  hand boolean, save_data boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  c calls := app.call_on(room);
  old call_people;
  new_mic boolean;
  new_cam boolean;
begin
  select * into old from call_people p where p.room_id = room and p.user_id = auth.uid();
  if old.user_id is null or old.gone or old.removed
     or app.call_role(room, auth.uid()) is null then
    perform app.fail('call_over');
  end if;
  new_mic := call_beat.mic and not old.mic_blocked;
  new_cam := call_beat.cam and not old.cam_blocked and c.cameras_allowed;
  update call_people p set last_seen = now(), mic = new_mic, cam = new_cam,
      hand = call_beat.hand, save_data = call_beat.save_data
   where p.room_id = room and p.user_id = auth.uid();
  if (old.mic, old.cam, old.hand, old.save_data)
       is distinct from (new_mic, new_cam, call_beat.hand, call_beat.save_data) then
    perform app.call_changed(room);
  end if;
end $$;

create function public.call_speaker(room uuid, who uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.call_on(room);
  if app.call_leader(room) is distinct from auth.uid() then perform app.deny(); end if;
  update calls c set speaker = who
   where c.room_id = room and c.speaker is distinct from who
     and who in (select p.user_id from app.call_live(room) p);
  if found then perform app.call_changed(room); end if;
end $$;

create function public.call_moderate(room uuid, who uuid, action text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform app.host(room);
  perform app.call_on(room);
  if action = 'mute_all' then
    update call_people p set mic = false, mutes = mutes + 1
     where p.room_id = room and p.user_id <> auth.uid();
  else
    if who = auth.uid() or action not in ('mute', 'camera_off', 'block_mic',
        'allow_mic', 'block_cam', 'allow_cam', 'ask', 'remove', 'readmit', 'lower_hand') then
      perform app.deny();
    end if;
    update call_people p set
        mic = p.mic and action not in ('mute', 'block_mic'),
        cam = p.cam and action not in ('camera_off', 'block_cam'),
        mutes = p.mutes + (action in ('mute', 'block_mic'))::int,
        cam_offs = p.cam_offs + (action in ('camera_off', 'block_cam'))::int,
        asks = p.asks + (action = 'ask')::int,
        mic_blocked = case action when 'block_mic' then true
          when 'allow_mic' then false when 'ask' then false else p.mic_blocked end,
        cam_blocked = case action when 'block_cam' then true
          when 'allow_cam' then false else p.cam_blocked end,
        removed = case action when 'remove' then true
          when 'readmit' then false else p.removed end,
        hand = p.hand and action not in ('ask', 'lower_hand', 'allow_mic', 'remove')
     where p.room_id = room and p.user_id = who;
  end if;
  perform app.call_changed(room);
end $$;

-- The call as the caller may see it.
create function public.call_state(room uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  c calls;
  role text := app.call_role(room, auth.uid());
  mine call_people;
begin
  if role is null then perform app.deny(); end if;
  select * into c from calls k where k.room_id = room and k.ended_at is null;
  if c.room_id is null then return jsonb_build_object('on', false); end if;
  select * into mine from call_people p where p.room_id = room and p.user_id = auth.uid();
  return jsonb_build_object(
    'on', true, 'id', c.id, 'mode', c.mode, 'speaker', c.speaker,
    'muted_on_join', c.muted_on_join, 'cameras_allowed', c.cameras_allowed,
    'watchers_allowed', c.watchers_allowed, 'started_at', c.started_at,
    'leader', app.call_leader(room), 'me', auth.uid(), 'role', role,
    'removed', coalesce(mine.removed, false),
    'host_name', (select f.full_name from profiles f join rooms r on r.auctioneer = f.id
                   where r.id = room),
    'people', coalesce((select jsonb_agg(jsonb_build_object(
        'user', p.user_id,
        'name', coalesce(t.name, m.display_name, f.full_name, 'Someone'),
        'role', app.call_role(room, p.user_id),
        'session', p.session, 'mic', p.mic, 'cam', p.cam, 'hand', p.hand,
        'save_data', p.save_data, 'mic_blocked', p.mic_blocked,
        'cam_blocked', p.cam_blocked, 'mutes', p.mutes, 'cam_offs', p.cam_offs,
        'asks', p.asks) order by p.joined_at)
      from app.call_live(room) p
      left join members m on m.room_id = room and m.user_id = p.user_id and m.role = 'owner'
      left join teams t on t.id = m.team_id
      left join profiles f on f.id = p.user_id), '[]'),
    'removed_people', case when role = 'host' then coalesce((select jsonb_agg(
        jsonb_build_object('user', p.user_id, 'name', coalesce(m.display_name, 'Someone')))
      from call_people p
      left join members m on m.room_id = room and m.user_id = p.user_id
      where p.room_id = room and p.removed), '[]') else '[]'::jsonb end,
    'away', coalesce((select jsonb_agg(t.name order by t.name) from members m
      join teams t on t.id = m.team_id
      where m.room_id = room and m.status = 'enabled' and m.role = 'owner'
        and m.user_id not in (select p.user_id from app.call_live(room) p)), '[]'));
end $$;

-- One offer, answer or candidate, delivered to one person.
create function public.call_signal(room uuid, recipient uuid, kind text, data jsonb)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare c calls := app.call_on(room);
begin
  if kind not in ('offer', 'answer', 'ice', 'restart')
     or octet_length(data::text) > 100000 then
    perform app.deny();
  end if;
  if (select count(*) from app.call_live(room) p
       where p.user_id in (auth.uid(), recipient)) <> 2 then
    perform app.fail('call_over');
  end if;
  perform realtime.send(
    jsonb_build_object('call', c.id, 'from', auth.uid(), 'kind', kind, 'data', data),
    'signal', 'signal:' || room || ':' || recipient, true);
end $$;

-- Who may listen to a private topic.
create function public.can_hear_topic(topic text) returns boolean language sql stable
security definer set search_path = public, pg_temp as $$
  select case
    when topic ~ '^call:[0-9a-f-]{36}$'
      then app.call_role(substr(topic, 6)::uuid, auth.uid()) is not null
    when topic ~ '^signal:[0-9a-f-]{36}:[0-9a-f-]{36}$'
      then split_part(topic, ':', 3) = auth.uid()::text
        and app.call_role(split_part(topic, ':', 2)::uuid, auth.uid()) is not null
    else false
  end
$$;

create policy "hear own call topics" on realtime.messages for select to authenticated
  using (public.can_hear_topic((select realtime.topic())));

create function app.close_call() returns trigger language plpgsql
security definer set search_path = public, pg_temp as $$
begin
  update calls set ended_at = now() where room_id = new.id and ended_at is null;
  if found then perform app.call_changed(new.id); end if;
  return new;
end $$;
create trigger rooms_close_call after update of status on public.rooms
  for each row when (new.status in ('finished', 'cancelled'))
  execute function app.close_call();

revoke execute on function app.call_role, app.call_live, app.call_changed, app.call_on,
  app.call_leader, app.close_call from public, anon, authenticated;
revoke execute on function public.call_start, public.call_end, public.call_mode,
  public.call_join, public.call_leave, public.call_beat, public.call_speaker,
  public.call_moderate, public.call_state, public.call_signal,
  public.can_hear_topic from public, anon;
grant execute on function public.call_start, public.call_end, public.call_mode,
  public.call_join, public.call_leave, public.call_beat, public.call_speaker,
  public.call_moderate, public.call_state, public.call_signal,
  public.can_hear_topic to authenticated;
