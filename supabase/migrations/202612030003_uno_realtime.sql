-- Enable Supabase Realtime for the private UNO hand (RLS limits each user
-- to their own row) and public match/event streams.
alter publication supabase_realtime add table public.uno_matches;
alter publication supabase_realtime add table public.uno_player_hands;
alter publication supabase_realtime add table public.uno_match_events;
