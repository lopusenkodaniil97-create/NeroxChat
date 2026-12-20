-- NeroxChat: instant mutual friend add + shared conversation.
-- Run once in Supabase SQL Editor. Does not delete or rewrite existing app data.
create or replace function public.nerox_add_friend(p_user_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_peer uuid;
  v_request_id uuid;
  v_conversation_id uuid;
  v_a uuid;
  v_b uuid;
begin
  if v_me is null then raise exception 'Нужно войти в аккаунт'; end if;

  select id into v_peer
  from public.profiles
  where upper(user_code) = upper(trim(coalesce(p_user_code, '')))
  limit 1;

  if v_peer is null then raise exception 'Пользователь не найден'; end if;
  if v_peer = v_me then raise exception 'Нельзя добавить самого себя'; end if;

  -- Serialize operations for this pair to prevent duplicate conversations.
  perform pg_advisory_xact_lock(hashtextextended(
    least(v_me::text, v_peer::text) || ':' || greatest(v_me::text, v_peer::text), 0
  ));

  -- Preserve an existing relationship row; otherwise create an accepted one.
  perform 1
  from public.friend_requests
  where (sender_id = v_me and receiver_id = v_peer)
     or (sender_id = v_peer and receiver_id = v_me)
  for update;

  update public.friend_requests
  set status = 'accepted'
  where (sender_id = v_me and receiver_id = v_peer)
     or (sender_id = v_peer and receiver_id = v_me);

  if not found then
    insert into public.friend_requests(sender_id, receiver_id, status)
    values (v_me, v_peer, 'accepted')
    returning id into v_request_id;
  end if;

  v_a := least(v_me, v_peer);
  v_b := greatest(v_me, v_peer);

  select id into v_conversation_id
  from public.conversations
  where (user_a = v_me and user_b = v_peer)
     or (user_a = v_peer and user_b = v_me)
  limit 1;

  if v_conversation_id is null then
    insert into public.conversations(user_a, user_b)
    values (v_a, v_b)
    returning id into v_conversation_id;
  end if;

  return jsonb_build_object(
    'status', 'accepted',
    'conversation_id', v_conversation_id,
    'friend_id', v_peer
  );
end;
$$;

revoke all on function public.nerox_add_friend(text) from public, anon;
grant execute on function public.nerox_add_friend(text) to authenticated;
