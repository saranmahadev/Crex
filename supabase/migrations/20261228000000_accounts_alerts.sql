-- Account deletion, name changes and in-app alerts.

-- A finished auction outlives its auctioneer. The id becomes all zeroes, which
-- matches nobody, so no access check has to deal with a missing auctioneer.
alter table public.rooms drop constraint rooms_auctioneer_fkey;

create table public.alerts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  room_id uuid references public.rooms (id) on delete cascade,
  kind text not null check (kind in
    ('request', 'enabled', 'declined', 'removed', 'started', 'finished', 'cancelled')),
  title text not null,
  body text not null,
  created_at timestamptz not null default clock_timestamp(),
  read_at timestamptz
);
create index alerts_user on public.alerts (user_id, id desc);

alter table public.alerts enable row level security;
revoke all on public.alerts from anon, authenticated;
grant select on public.alerts to authenticated;
create policy "read own alerts" on public.alerts
  for select to authenticated using (user_id = (select auth.uid()));
alter publication supabase_realtime add table public.alerts;

-- Opens or keeps to the newest fifty, so the list cannot grow without end.
create function app.alert(person uuid, room uuid, kind text, title text, body text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not exists (select 1 from auth.users where id = person) then return; end if;
  insert into alerts (user_id, room_id, kind, title, body)
  values (person, room, kind, title, body);
  delete from alerts where user_id = person and id not in
    (select id from alerts where user_id = person order by id desc limit 50);
end $$;

create function app.member_alert() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare r rooms; team text;
begin
  if tg_op = 'UPDATE' and new.status = old.status then return new; end if;
  select * into r from rooms where id = new.room_id;
  select name into team from teams where id = new.team_id;
  if new.status = 'waiting' then
    perform app.alert(r.auctioneer, r.id, 'request',
      case when new.role = 'watcher' then new.display_name || ' asks to watch'
           else coalesce(team, new.display_name) || ' asks to join' end, r.name);
  elsif new.status = 'enabled' and tg_op = 'UPDATE' then
    perform app.alert(new.user_id, r.id, 'enabled', 'You have been enabled', r.name);
  elsif new.status = 'declined' then
    perform app.alert(new.user_id, r.id, 'declined', 'Request declined', r.name);
  elsif new.status = 'removed' then
    perform app.alert(new.user_id, r.id, 'removed', 'You were removed', r.name);
  end if;
  return new;
end $$;

create trigger members_alert after insert or update of status on public.members
  for each row execute function app.member_alert();

create function app.room_alert() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare m record;
begin
  -- A practice is not news.
  if new.status = old.status or new.practice is not null or old.practice is not null then
    return new;
  end if;
  if new.status not in ('live', 'finished', 'cancelled')
     or (new.status = 'live' and old.status <> 'lobby') then
    return new;
  end if;
  for m in select user_id from members where room_id = new.id and status = 'enabled' loop
    perform app.alert(m.user_id, new.id,
      case new.status when 'live' then 'started' else new.status end,
      case new.status
        when 'live' then 'The auction has started'
        when 'finished' then 'The auction is over'
        else 'Auction cancelled' end, new.name);
  end loop;
  return new;
end $$;

create trigger rooms_alert after update of status on public.rooms
  for each row execute function app.room_alert();

create function public.my_alerts() returns jsonb language sql stable
security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'room', room_id, 'kind', kind,
    'title', title, 'body', body, 'at', created_at, 'read', read_at is not null)
    order by id desc), '[]')
  from alerts where user_id = auth.uid()
$$;

create function public.mark_alerts_read(upto bigint) returns void language sql
security definer set search_path = public, pg_temp as $$
  update alerts set read_at = now()
   where user_id = auth.uid() and id <= upto and read_at is null
$$;

-- The app saves a new name on the account; the profile follows it.
create function public.handle_user_renamed() returns trigger
language plpgsql security definer set search_path = '' as $$
declare wanted text := btrim(left(btrim(new.raw_user_meta_data ->> 'full_name'), 80));
begin
  if wanted <> '' then
    update public.profiles set full_name = wanted where id = new.id and full_name <> wanted;
  end if;
  return new;
end;
$$;
revoke execute on function public.handle_user_renamed() from public, anon, authenticated;

create trigger on_auth_user_renamed after update of raw_user_meta_data on auth.users
  for each row execute function public.handle_user_renamed();

-- A new name shows in every auction that is not over.
create function app.name_changed() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare room uuid;
begin
  if new.full_name is distinct from old.full_name then
    for room in update members m set display_name = new.full_name from rooms r
        where m.user_id = new.id and r.id = m.room_id and r.status in ('lobby', 'live')
        returning m.room_id loop
      perform app.bump(room);
    end loop;
  end if;
  return new;
end $$;

create trigger profiles_name after update of full_name on public.profiles
  for each row execute function app.name_changed();

-- Runs however an account is deleted: from the app or from the dashboard.
create function app.before_account_delete() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare room record; m record;
begin
  for room in select id, name from rooms
      where auctioneer = old.id and status <> 'finished' loop
    for m in select user_id from members
        where room_id = room.id and status in ('waiting', 'enabled', 'suspended')
          and user_id <> old.id loop
      perform app.alert(m.user_id, null, 'cancelled', 'Auction cancelled', room.name);
    end loop;
    delete from rooms where id = room.id;
  end loop;
  update rooms set auctioneer = '00000000-0000-0000-0000-000000000000'
   where auctioneer = old.id;

  -- Private notes go with the person; the team and its squad stay.
  delete from plans where team_id in
    (select team_id from members where user_id = old.id and role = 'owner');
  delete from shortlists where team_id in
    (select team_id from members where user_id = old.id and role = 'owner');
  for room in select room_id as id from members where user_id = old.id loop
    delete from members where user_id = old.id and room_id = room.id;
    perform app.bump(room.id);
  end loop;
  return old;
end $$;

create trigger on_auth_user_deleted before delete on auth.users
  for each row execute function app.before_account_delete();

-- The caller must have typed their password in the last five minutes, which
-- the token records. A stolen or forgotten session cannot delete the account.
create function public.delete_account() returns void language plpgsql
security definer set search_path = public, pg_temp as $$
declare me uuid := auth.uid();
begin
  if me is null then perform app.deny(); end if;
  if not exists (
    select 1 from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]')) a
     where a ->> 'method' = 'password'
       and (a ->> 'timestamp')::bigint > extract(epoch from now()) - 300
  ) then perform app.fail('reauth'); end if;
  if exists (select 1 from rooms
       where auctioneer = me and status = 'live' and practice is null) then
    perform app.fail('live_auction');
  end if;
  delete from auth.users where id = me;
end $$;

create or replace function public.my_rooms() returns jsonb language sql stable
security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(x.room order by x.at desc), '[]') from (
    select r.created_at as at, jsonb_build_object(
      'id', r.id, 'name', r.name, 'status', r.status, 'auctioneer', r.auctioneer = auth.uid(),
      'scheduled_at', r.scheduled_at, 'practice', r.practice is not null,
      'orphaned', r.auctioneer = '00000000-0000-0000-0000-000000000000',
      'member_status', m.status, 'role', m.role, 'team', t.name,
      'teams', (select count(*) from members o where o.room_id = r.id
                  and o.role = 'owner' and o.status = 'enabled')) as room
    from rooms r
    left join members m on m.room_id = r.id and m.user_id = auth.uid()
    left join teams t on t.id = m.team_id
    where r.status <> 'cancelled'
      and (r.auctioneer = auth.uid() or (m.id is not null and m.status <> 'removed'))) x
$$;

revoke execute on all functions in schema app from public;
revoke execute on function public.my_alerts(), public.mark_alerts_read(bigint),
  public.delete_account() from public, anon;
grant execute on function public.my_alerts(), public.mark_alerts_read(bigint),
  public.delete_account() to authenticated;
