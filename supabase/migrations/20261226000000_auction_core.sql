-- Auction data. No table here is readable or writable by the app: every write
-- goes through a function that checks who is asking, and every read goes
-- through room_snapshot. The one exception is room_pulse, a change counter.

create schema app;
revoke all on schema app from public;

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  scheduled_at timestamptz,
  auctioneer uuid not null references auth.users (id) on delete cascade,
  status text not null default 'lobby'
    check (status in ('lobby', 'live', 'finished', 'cancelled')),
  paused boolean not null default false,
  break_ends_at timestamptz,
  locked boolean not null default false,
  order_locked boolean not null default false,
  accelerated boolean not null default false,
  rules jsonb not null,
  current_lot uuid,
  practice jsonb,
  created_at timestamptz not null default now()
);

create table public.teams (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  short_code text not null check (char_length(btrim(short_code)) between 1 and 4),
  colour text not null default '#B7F34A' check (colour ~ '^#[0-9A-Fa-f]{6}$'),
  frozen boolean not null default false,
  rtm_used int not null default 0,
  created_at timestamptz not null default clock_timestamp()
);
create unique index teams_name on public.teams (room_id, lower(name));

create table public.members (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  team_id uuid references public.teams (id) on delete set null,
  display_name text not null,
  role text not null check (role in ('owner', 'watcher')),
  status text not null default 'waiting'
    check (status in ('waiting', 'enabled', 'suspended', 'declined', 'removed')),
  last_seen timestamptz not null default now(),
  created_at timestamptz not null default clock_timestamp(),
  unique (room_id, user_id)
);

-- Money is never edited, only added to. A team's purse is the sum.
create table public.point_entries (
  id bigint generated always as identity primary key,
  room_id uuid not null references public.rooms (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  amount bigint not null,
  kind text not null
    check (kind in ('grant', 'adjust', 'sale', 'refund', 'retention')),
  reason text,
  player_id uuid,
  created_at timestamptz not null default now()
);
create index point_entries_team on public.point_entries (team_id);

create table public.sets (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  position int not null
);

create table public.players (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  role text not null check (role in ('batter', 'bowler', 'allrounder', 'keeper')),
  base_price bigint not null check (base_price > 0),
  batting text,
  bowling text,
  marquee boolean not null default false,
  capped boolean not null default false,
  u19 boolean not null default false,
  overseas boolean not null default false,
  flags text[] not null default '{}',
  previous_team text,
  matches int check (matches >= 0),
  runs int check (runs >= 0),
  strike_rate numeric(6, 2) check (strike_rate >= 0),
  wickets int check (wickets >= 0),
  economy numeric(5, 2) check (economy >= 0),
  photo_url text,
  set_id uuid references public.sets (id) on delete set null,
  position int not null default 0,
  status text not null default 'waiting' check (status in
    ('waiting', 'on_block', 'held', 'sold', 'unsold', 'withdrawn')),
  team_id uuid references public.teams (id) on delete set null,
  price bigint,
  acquired text check (acquired in ('bought', 'retained', 'rtm', 'assigned')),
  import_batch uuid,
  created_at timestamptz not null default clock_timestamp()
);
create index players_room on public.players (room_id);

create table public.lots (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete cascade,
  status text not null default 'open' check (status in
    ('open', 'rtm', 'rtm_raise', 'rtm_match', 'rtm_done',
     'sold', 'unsold', 'held', 'withdrawn')),
  base_price bigint not null,
  price bigint,
  leader uuid references public.teams (id) on delete set null,
  ends_at timestamptz,
  remaining_ms int,
  closed boolean not null default false,
  hammer_call int not null default 0 check (hammer_call between 0 and 2),
  rtm_team uuid references public.teams (id) on delete set null,
  opened_at timestamptz not null default clock_timestamp()
);
create index lots_player on public.lots (player_id);

create table public.bids (
  id bigint generated always as identity primary key,
  room_id uuid not null references public.rooms (id) on delete cascade,
  lot_id uuid not null references public.lots (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  amount bigint not null,
  by_auctioneer boolean not null default false,
  created_at timestamptz not null default clock_timestamp()
);
create index bids_lot on public.bids (lot_id);

create table public.events (
  id bigint generated always as identity primary key,
  room_id uuid not null references public.rooms (id) on delete cascade,
  kind text not null,
  message text not null,
  override boolean not null default false,
  -- Set when only this team and the auctioneer may read it.
  private_team uuid references public.teams (id) on delete cascade,
  created_at timestamptz not null default clock_timestamp()
);
create index events_room on public.events (room_id, id desc);

-- One team's private plan for one player.
create table public.plans (
  team_id uuid not null references public.teams (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete cascade,
  starred boolean not null default false,
  target bigint check (target > 0),
  note text check (char_length(note) <= 500),
  primary key (team_id, player_id)
);

-- Players a team wants back in the accelerated round.
create table public.shortlists (
  team_id uuid not null references public.teams (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete cascade,
  primary key (team_id, player_id)
);

create table public.import_batches (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  replaced jsonb not null default '[]',
  created_at timestamptz not null default clock_timestamp()
);

create table public.templates (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  rules jsonb not null,
  unique (owner, name)
);

create table public.join_failures (
  user_id uuid not null references auth.users (id) on delete cascade,
  at timestamptz not null default now()
);

create table public.room_pulse (
  room_id uuid primary key references public.rooms (id) on delete cascade,
  version bigint not null default 0
);

alter table public.rooms enable row level security;
alter table public.teams enable row level security;
alter table public.members enable row level security;
alter table public.point_entries enable row level security;
alter table public.sets enable row level security;
alter table public.players enable row level security;
alter table public.lots enable row level security;
alter table public.bids enable row level security;
alter table public.events enable row level security;
alter table public.plans enable row level security;
alter table public.shortlists enable row level security;
alter table public.import_batches enable row level security;
alter table public.templates enable row level security;
alter table public.join_failures enable row level security;
alter table public.room_pulse enable row level security;

revoke all on public.rooms, public.teams, public.members, public.point_entries,
  public.sets, public.players, public.lots, public.bids, public.events,
  public.plans, public.shortlists, public.import_batches, public.templates,
  public.join_failures, public.room_pulse from anon, authenticated;

grant select on public.room_pulse to authenticated;

create function app.can_watch(room uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from rooms where id = room and auctioneer = auth.uid())
      or exists (select 1 from members where room_id = room
                   and user_id = auth.uid() and status <> 'removed')
$$;

grant usage on schema app to authenticated;
revoke execute on function app.can_watch(uuid) from public;
grant execute on function app.can_watch(uuid) to authenticated;

create policy "members follow changes" on public.room_pulse
  for select to authenticated using (app.can_watch(room_id));

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.room_pulse;
  end if;
end $$;
