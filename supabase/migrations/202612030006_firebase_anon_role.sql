-- Firebase ID tokens without a custom "role" claim are mapped to Postgres anon.
-- The app sends Firebase ID tokens directly and does not provision custom claims.
-- Grant anon execution, while every SECURITY DEFINER game RPC verifies the
-- trusted Firebase issuer, audience and subject before doing any work.

grant execute on function public.egymt_create_game_room(text,text,text,integer,text,integer,text,text) to anon, authenticated;
grant execute on function public.egymt_join_game_room(text,text,integer,text,text) to anon, authenticated;
grant execute on function public.egymt_leave_game_room(text) to anon, authenticated;
grant execute on function public.egymt_uno_action(text,text,text,text) to anon, authenticated;
grant execute on function public.is_egymt_firebase_user() to anon, authenticated;
grant execute on function public.is_egymt_room_player(text) to anon, authenticated;

grant select on public.uno_matches, public.uno_player_hands, public.uno_match_events to anon, authenticated;

drop policy if exists "UNO participants read public match state" on public.uno_matches;
create policy "UNO participants read public match state"
on public.uno_matches for select to anon, authenticated
using (public.is_egymt_firebase_user() and public.is_egymt_room_player(room_code));

drop policy if exists "UNO player reads own hand" on public.uno_player_hands;
create policy "UNO player reads own hand"
on public.uno_player_hands for select to anon, authenticated
using (
  public.is_egymt_firebase_user()
  and player_uid = (auth.jwt() ->> 'sub')
  and public.is_egymt_room_player(room_code)
);

drop policy if exists "UNO participants read public events" on public.uno_match_events;
create policy "UNO participants read public events"
on public.uno_match_events for select to anon, authenticated
using (public.is_egymt_firebase_user() and public.is_egymt_room_player(room_code));
