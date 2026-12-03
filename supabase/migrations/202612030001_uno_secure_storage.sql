-- EGYMT UNO secure match storage foundation.
-- Public state contains no draw-pile cards or opponents' hands.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists public.uno_matches (
  room_code text primary key references public.game_rooms(room_code) on delete cascade,
  status text not null default 'playing' check (status in ('playing','finished')),
  current_turn_uid text not null,
  direction smallint not null default 1 check (direction in (-1,1)),
  active_color text not null check (active_color in ('red','yellow','green','blue')),
  top_card jsonb not null,
  card_counts jsonb not null default '{}'::jsonb,
  winner_uid text,
  revision bigint not null default 1,
  updated_at timestamptz not null default now()
);
alter table public.uno_matches enable row level security;
drop policy if exists "UNO participants read public match state" on public.uno_matches;
create policy "UNO participants read public match state"
on public.uno_matches for select to authenticated
using (public.is_egymt_firebase_user() and public.is_egymt_room_player(room_code));
revoke insert, update, delete on public.uno_matches from anon, authenticated;
grant select on public.uno_matches to authenticated;

create table if not exists public.uno_player_hands (
  room_code text not null references public.game_rooms(room_code) on delete cascade,
  player_uid text not null,
  cards jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (room_code, player_uid)
);
alter table public.uno_player_hands enable row level security;
drop policy if exists "UNO player reads own hand" on public.uno_player_hands;
create policy "UNO player reads own hand"
on public.uno_player_hands for select to authenticated
using (
  public.is_egymt_firebase_user()
  and player_uid = (auth.jwt()->>'sub')
  and public.is_egymt_room_player(room_code)
);
revoke insert, update, delete on public.uno_player_hands from anon, authenticated;
grant select on public.uno_player_hands to authenticated;

create table if not exists public.uno_match_events (
  id bigint generated always as identity primary key,
  room_code text not null references public.game_rooms(room_code) on delete cascade,
  revision bigint not null,
  actor_uid text not null,
  event_type text not null,
  public_payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique(room_code, revision)
);
alter table public.uno_match_events enable row level security;
drop policy if exists "UNO participants read public events" on public.uno_match_events;
create policy "UNO participants read public events"
on public.uno_match_events for select to authenticated
using (public.is_egymt_firebase_user() and public.is_egymt_room_player(room_code));
revoke insert, update, delete on public.uno_match_events from anon, authenticated;
grant select on public.uno_match_events to authenticated;

create table if not exists private.uno_match_secrets (
  room_code text primary key references public.game_rooms(room_code) on delete cascade,
  draw_pile jsonb not null,
  discard_pile jsonb not null
);
revoke all on private.uno_match_secrets from public, anon, authenticated;

-- Clients cannot create game state directly. Server-side RPCs will own dealing
-- and every move; this prevents a player from writing arbitrary hands or turns.
