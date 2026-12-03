-- Restrict privileged game RPCs to authenticated Firebase-backed Supabase sessions.
-- The functions still validate the Firebase issuer/audience/subject in their bodies.
revoke all on function public.egymt_create_game_room(text,text,text,integer,text,integer,text,text)
  from public, anon;
grant execute on function public.egymt_create_game_room(text,text,text,integer,text,integer,text,text)
  to authenticated;

revoke all on function public.egymt_join_game_room(text,text,integer,text,text)
  from public, anon;
grant execute on function public.egymt_join_game_room(text,text,integer,text,text)
  to authenticated;

revoke all on function public.egymt_leave_game_room(text)
  from public, anon;
grant execute on function public.egymt_leave_game_room(text)
  to authenticated;

-- Helpers are only called from RLS policies and trusted authenticated RPCs.
revoke all on function public.is_egymt_firebase_user()
  from public, anon;
grant execute on function public.is_egymt_firebase_user()
  to authenticated;

revoke all on function public.is_egymt_room_player(text)
  from public, anon;
grant execute on function public.is_egymt_room_player(text)
  to authenticated;
