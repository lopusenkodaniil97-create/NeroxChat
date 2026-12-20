-- NeroxChat: direct friend add (no approval/request flow).
-- Run this file once in Supabase SQL Editor for the project used by the app.
create or replace function public.nerox_add_friend_direct(p_peer_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_conversation_id uuid;
  v_low uuid;
  v_high uuid;
begin
  if v_me is null then
    raise exception 'Нужно войти в аккаунт';
  end if;
  if p_peer_id is null or p_peer_id = v_me then
    raise exception 'Нельзя добавить самого себя';
  end if;
  if not exists (select 1 from public.profiles where id = p_peer_id) then
    raise exception 'Пользователь не найден';
  end if;

  v_low := least(v_me, p_peer_id);
  v_high := greatest(v_me, p_peer_id);

  -- Serialize operations for this pair to prevent duplicate friendships/chats.
  perform pg_advisory_xact_lock(hashtext(v_low::text || ':' || v_high::text));

  -- Mark any legacy request in either direction as accepted. If none exists,
  -- create an accepted friendship so existing friend-list queries keep working.
  update public.friend_requests
     set status = 'accepted'
   where (sender_id = v_me and receiver_id = p_peer_id)
      or (sender_id = p_peer_id and receiver_id = v_me);

  if not found then
    insert into public.friend_requests(sender_id, receiver_id, status)
    values (v_me, p_peer_id, 'accepted');
  end if;

  -- Reuse an existing conversation; otherwise create one.
  select id into v_conversation_id
    from public.conversations
   where (user_a = v_me and user_b = p_peer_id)
      or (user_a = p_peer_id and user_b = v_me)
   order by created_at asc
   limit 1;

  if v_conversation_id is null then
    insert into public.conversations(user_a, user_b)
    values (v_low, v_high)
    returning id into v_conversation_id;
  end if;

  return jsonb_build_object(
    'status', 'accepted',
    'conversation_id', v_conversation_id
  );
end;
$$;

revoke all on function public.nerox_add_friend_direct(uuid) from public, anon;
grant execute on function public.nerox_add_friend_direct(uuid) to authenticated;
