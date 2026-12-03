-- A player who has drawn may only play the card just drawn, not any card
-- already held in their hand.
-- Secure UNO actions. Clients can only invoke this RPC; all card/deck mutations
-- happen in one transaction and opponents' hands remain protected by RLS.
alter table public.uno_matches
  add column if not exists awaiting_draw_decision boolean not null default false;

create or replace function public.egymt_uno_action(
  p_room_code text,
  p_action text,
  p_card_id text default null,
  p_chosen_color text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid text := auth.jwt()->>'sub';
  v_iss text := auth.jwt()->>'iss';
  v_aud text := auth.jwt()->>'aud';
  v_room public.game_rooms%rowtype;
  v_match public.uno_matches%rowtype;
  v_players text[];
  v_names jsonb;
  v_hands jsonb;
  v_hand jsonb;
  v_deck jsonb;
  v_discard jsonb;
  v_card jsonb;
  v_top jsonb;
  v_counts jsonb := '{}'::jsonb;
  v_color text;
  v_value text;
  v_target text;
  v_current_index integer;
  v_target_index integer;
  v_step integer := 1;
  v_dir integer;
  v_next text;
  v_revision bigint;
  v_i integer;
  v_j integer;
  v_n integer;
  v_uid2 text;
  v_cards jsonb := '[]'::jsonb;
  v_card_id text;
  v_draw_count integer := 0;
begin
  if coalesce(v_iss,'') <> 'https://securetoken.google.com/egymt-5d3ac'
     or coalesce(v_aud,'') <> 'egymt-5d3ac'
     or nullif(v_uid,'') is null
     or p_room_code is null or p_room_code !~ '^[A-Z0-9]{4,12}$'
     or p_action not in ('start','draw','pass','play') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  select * into v_room from public.game_rooms
   where room_code = p_room_code for update;
  if not found or not (v_uid = any(v_room.player_uids)) then
    raise exception 'not_room_player' using errcode = '42501';
  end if;
  v_players := v_room.player_uids;

  if p_action = 'start' then
    if v_room.host_uid <> v_uid or v_room.status <> 'waiting'
       or cardinality(v_players) < 2 or cardinality(v_players) > 6
       or v_room.game_type <> 'uno' then
      raise exception 'cannot_start' using errcode = '55000';
    end if;

    v_deck := '[]'::jsonb;
    v_i := 0;
    foreach v_color in array array['red','yellow','green','blue'] loop
      v_deck := v_deck || jsonb_build_array(jsonb_build_object('id','u'||v_i,'color',v_color,'value','0')); v_i := v_i + 1;
      for v_n in 1..9 loop
        for v_j in 1..2 loop
          v_deck := v_deck || jsonb_build_array(jsonb_build_object('id','u'||v_i,'color',v_color,'value',v_n::text)); v_i := v_i + 1;
        end loop;
      end loop;
      foreach v_value in array array['skip','reverse','draw2'] loop
        for v_j in 1..2 loop
          v_deck := v_deck || jsonb_build_array(jsonb_build_object('id','u'||v_i,'color',v_color,'value',v_value)); v_i := v_i + 1;
        end loop;
      end loop;
    end loop;
    for v_j in 1..4 loop
      v_deck := v_deck || jsonb_build_array(jsonb_build_object('id','u'||v_i,'color','wild','value','wild')); v_i := v_i + 1;
      v_deck := v_deck || jsonb_build_array(jsonb_build_object('id','u'||v_i,'color','wild','value','wild4')); v_i := v_i + 1;
    end loop;
    select coalesce(jsonb_agg(x order by random()),'[]'::jsonb)
      into v_deck from jsonb_array_elements(v_deck) x;

    v_hands := '{}'::jsonb;
    foreach v_uid2 in array v_players loop
      v_hands := v_hands || jsonb_build_object(v_uid2,'[]'::jsonb);
    end loop;
    for v_i in 1..7 loop
      foreach v_uid2 in array v_players loop
        v_n := jsonb_array_length(v_deck)-1;
        v_card := v_deck->v_n;
        v_deck := v_deck-v_n;
        v_hands := jsonb_set(v_hands,array[v_uid2],(v_hands->v_uid2)||jsonb_build_array(v_card),true);
      end loop;
    end loop;
    loop
      v_n := jsonb_array_length(v_deck)-1;
      if v_n < 0 then raise exception 'deck_empty'; end if;
      v_card := v_deck->v_n;
      v_deck := v_deck-v_n;
      exit when v_card->>'color' <> 'wild'
        and v_card->>'value' not in ('skip','reverse','draw2');
      v_deck := jsonb_build_array(v_card)||v_deck;
    end loop;
    v_discard := jsonb_build_array(v_card);

    delete from public.uno_player_hands where room_code=p_room_code;
    foreach v_uid2 in array v_players loop
      insert into public.uno_player_hands(room_code,player_uid,cards)
      values(p_room_code,v_uid2,v_hands->v_uid2);
      v_counts := v_counts || jsonb_build_object(v_uid2,jsonb_array_length(v_hands->v_uid2));
    end loop;
    insert into private.uno_match_secrets(room_code,draw_pile,discard_pile)
      values(p_room_code,v_deck,v_discard)
      on conflict(room_code) do update set draw_pile=excluded.draw_pile,discard_pile=excluded.discard_pile;
    insert into public.uno_matches(room_code,status,current_turn_uid,direction,active_color,top_card,card_counts,winner_uid,revision,awaiting_draw_decision)
      values(p_room_code,'playing',v_players[1],1,v_card->>'color',v_card,v_counts,null,1,false)
      on conflict(room_code) do update set status='playing',current_turn_uid=excluded.current_turn_uid,direction=1,
        active_color=excluded.active_color,top_card=excluded.top_card,card_counts=excluded.card_counts,
        winner_uid=null,revision=1,awaiting_draw_decision=false,updated_at=now();
    update public.game_rooms set status='playing',updated_at=now() where room_code=p_room_code;
    insert into public.uno_match_events(room_code,revision,actor_uid,event_type,public_payload)
      values(p_room_code,1,v_uid,'match_started',jsonb_build_object('player_count',cardinality(v_players)));
    return jsonb_build_object('ok',true,'revision',1);
  end if;

  select * into v_match from public.uno_matches
   where room_code=p_room_code for update;
  if not found or v_match.status <> 'playing' then
    raise exception 'match_not_playing' using errcode='55000';
  end if;
  if v_match.current_turn_uid <> v_uid then
    raise exception 'not_your_turn' using errcode='42501';
  end if;
  select draw_pile,discard_pile into v_deck,v_discard
    from private.uno_match_secrets where room_code=p_room_code for update;
  select cards into v_hand from public.uno_player_hands
    where room_code=p_room_code and player_uid=v_uid for update;
  v_revision := v_match.revision+1;

  if p_action='draw' then
    if v_match.awaiting_draw_decision then raise exception 'already_drew'; end if;
    if jsonb_array_length(v_deck)=0 then
      if jsonb_array_length(v_discard)<=1 then raise exception 'deck_empty'; end if;
      v_top := v_discard->(jsonb_array_length(v_discard)-1);
      -- Rebuild draw pile from all discard cards except the top card.
      select coalesce(jsonb_agg(x order by random()),'[]'::jsonb) into v_deck
        from jsonb_array_elements(v_discard) with ordinality e(x,ord)
        where ord < jsonb_array_length(v_discard);
      v_discard := jsonb_build_array(v_top);
    end if;
    v_n := jsonb_array_length(v_deck)-1;
    v_card := v_deck->v_n;
    v_deck := v_deck-v_n;
    v_hand := v_hand||jsonb_build_array(v_card);
    update public.uno_player_hands set cards=v_hand,updated_at=now()
      where room_code=p_room_code and player_uid=v_uid;
    update private.uno_match_secrets set draw_pile=v_deck,discard_pile=v_discard where room_code=p_room_code;
    update public.uno_matches set awaiting_draw_decision=true,
      card_counts=jsonb_set(card_counts,array[v_uid],to_jsonb(jsonb_array_length(v_hand))),
      revision=v_revision,updated_at=now() where room_code=p_room_code;
    insert into public.uno_match_events(room_code,revision,actor_uid,event_type,public_payload)
      values(p_room_code,v_revision,v_uid,'card_drawn',jsonb_build_object('card_count',jsonb_array_length(v_hand)));
    return jsonb_build_object('ok',true,'drawn_card',v_card,'revision',v_revision);
  end if;

  if p_action='pass' then
    if not v_match.awaiting_draw_decision then raise exception 'nothing_to_pass'; end if;
    v_current_index := array_position(v_players,v_uid);
    v_target_index := ((v_current_index-1+v_match.direction+cardinality(v_players))%cardinality(v_players))+1;
    v_next := v_players[v_target_index];
    update public.uno_matches set current_turn_uid=v_next,awaiting_draw_decision=false,
      revision=v_revision,updated_at=now() where room_code=p_room_code;
    insert into public.uno_match_events(room_code,revision,actor_uid,event_type,public_payload)
      values(p_room_code,v_revision,v_uid,'turn_passed',jsonb_build_object('next_player_uid',v_next));
    return jsonb_build_object('ok',true,'next_player_uid',v_next,'revision',v_revision);
  end if;

  if p_action='play' then
    if p_card_id is null then raise exception 'card_required'; end if;
    select x into v_card from jsonb_array_elements(v_hand) x where x->>'id'=p_card_id limit 1;
    if v_card is null then raise exception 'card_not_owned'; end if;
    if v_match.awaiting_draw_decision
       and p_card_id <> (v_hand->(jsonb_array_length(v_hand)-1)->>'id') then
      raise exception 'must_play_drawn_card';
    end if;
    v_color := v_card->>'color'; v_value := v_card->>'value';
    if not (v_color='wild' or v_color=v_match.active_color or v_value=v_match.top_card->>'value') then
      raise exception 'illegal_move';
    end if;
    if v_color='wild' then
      if p_chosen_color not in ('red','yellow','green','blue') then raise exception 'choose_color'; end if;
      v_color := p_chosen_color;
    elsif p_chosen_color is not null then raise exception 'unexpected_color'; end if;
    select coalesce(jsonb_agg(x),'[]'::jsonb) into v_hand
      from jsonb_array_elements(v_hand) x where x->>'id'<>p_card_id;
    v_discard := v_discard||jsonb_build_array(v_card);
    update public.uno_player_hands set cards=v_hand,updated_at=now()
      where room_code=p_room_code and player_uid=v_uid;
    v_counts := jsonb_set(v_match.card_counts,array[v_uid],to_jsonb(jsonb_array_length(v_hand)),true);
    v_dir := v_match.direction;
    if jsonb_array_length(v_hand)=0 then
      update private.uno_match_secrets set discard_pile=v_discard where room_code=p_room_code;
      update public.uno_matches set status='finished',winner_uid=v_uid,top_card=v_card,
        active_color=v_color,card_counts=v_counts,revision=v_revision,awaiting_draw_decision=false,updated_at=now()
        where room_code=p_room_code;
      update public.game_rooms set status='finished',winner_uid=v_uid,updated_at=now() where room_code=p_room_code;
      insert into public.uno_match_events(room_code,revision,actor_uid,event_type,public_payload)
        values(p_room_code,v_revision,v_uid,'match_finished',jsonb_build_object('winner_uid',v_uid));
      return jsonb_build_object('ok',true,'finished',true,'revision',v_revision);
    end if;
    v_current_index := array_position(v_players,v_uid);
    if v_value='reverse' then
      v_dir := -v_dir;
      if cardinality(v_players)=2 then v_step:=2; end if;
    elsif v_value='skip' then v_step:=2;
    elsif v_value in ('draw2','wild4') then v_draw_count:=case when v_value='draw2' then 2 else 4 end; v_step:=2;
    end if;
    v_target_index := ((v_current_index-1+v_step*v_dir+cardinality(v_players)*2)%cardinality(v_players))+1;
    v_next := v_players[v_target_index];
    if v_draw_count>0 then
      select cards into v_hand from public.uno_player_hands
        where room_code=p_room_code and player_uid=v_next for update;
      for v_i in 1..v_draw_count loop
        if jsonb_array_length(v_deck)=0 then
          if jsonb_array_length(v_discard)<=1 then raise exception 'deck_empty'; end if;
          v_top := v_discard->(jsonb_array_length(v_discard)-1);
          select coalesce(jsonb_agg(x order by random()),'[]'::jsonb) into v_deck
            from jsonb_array_elements(v_discard) with ordinality e(x,ord)
            where ord < jsonb_array_length(v_discard);
          v_discard:=jsonb_build_array(v_top);
        end if;
        v_n:=jsonb_array_length(v_deck)-1; v_card_id:=v_deck->v_n->>'id';
        v_hand:=v_hand||jsonb_build_array(v_deck->v_n); v_deck:=v_deck-v_n;
      end loop;
      update public.uno_player_hands set cards=v_hand,updated_at=now()
        where room_code=p_room_code and player_uid=v_next;
      v_counts:=jsonb_set(v_counts,array[v_next],to_jsonb(jsonb_array_length(v_hand)),true);
    end if;
    update private.uno_match_secrets set draw_pile=v_deck,discard_pile=v_discard where room_code=p_room_code;
    update public.uno_matches set current_turn_uid=v_next,direction=v_dir,active_color=v_color,
      top_card=v_card,card_counts=v_counts,revision=v_revision,awaiting_draw_decision=false,updated_at=now()
      where room_code=p_room_code;
    insert into public.uno_match_events(room_code,revision,actor_uid,event_type,public_payload)
      values(p_room_code,v_revision,v_uid,'card_played',
        jsonb_build_object('card_color',v_color,'card_value',v_value,'next_player_uid',v_next,'penalty_cards',v_draw_count));
    return jsonb_build_object('ok',true,'next_player_uid',v_next,'revision',v_revision);
  end if;
  raise exception 'unknown_action';
end;
$$;

revoke all on function public.egymt_uno_action(text,text,text,text) from public, anon;
grant execute on function public.egymt_uno_action(text,text,text,text) to authenticated;
