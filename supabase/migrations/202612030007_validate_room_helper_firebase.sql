create or replace function public.is_egymt_room_player(p_room_code text)
returns boolean
language sql
stable
security definer
set search_path to ''
set row_security to 'off'
as $function$
  select public.is_egymt_firebase_user() and exists (
    select 1
    from public.game_room_players p
    where p.room_code = p_room_code
      and p.player_uid = (auth.jwt()->>'sub')
  );
$function$;
