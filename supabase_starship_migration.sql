-- NeroxChat STARSHIP wallet, promo codes and gifts
create table if not exists public.starship_wallets (user_id uuid primary key references auth.users(id) on delete cascade,balance bigint not null default 0 check(balance>=0),updated_at timestamptz not null default now());
create table if not exists public.starship_promo_codes (code text primary key,reward bigint not null check(reward>0),active boolean not null default true,created_at timestamptz not null default now());
create table if not exists public.starship_redemptions (id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,code text not null references public.starship_promo_codes(code),reward bigint not null,created_at timestamptz not null default now(),unique(user_id,code));
create table if not exists public.starship_gifts (id text primary key,name text not null,description text not null default '',emoji text not null,price bigint not null check(price>=0),sort_order integer not null default 0,active boolean not null default true);
create table if not exists public.starship_user_gifts (id uuid primary key default gen_random_uuid(),sender_id uuid not null references auth.users(id) on delete cascade,receiver_id uuid not null references auth.users(id) on delete cascade,gift_id text not null references public.starship_gifts(id),message text not null default '',created_at timestamptz not null default now(),check(sender_id<>receiver_id));
create table if not exists public.starship_transactions (id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,amount bigint not null,kind text not null check(kind in ('promo','gift_sent','gift_received','admin_adjustment')),note text not null default '',created_at timestamptz not null default now());
insert into public.starship_promo_codes(code,reward,active) values('zolo',300,true) on conflict(code) do update set reward=excluded.reward,active=true;
insert into public.starship_gifts(id,name,description,emoji,price,sort_order) values
('cosmic_rose','Космическая роза','Тёплый знак внимания','🌹',25,1),('blue_star','Синяя звезда','Звезда для особенного человека','💠',50,2),('moon','Лунный свет','Немного света в галактике','🌙',75,3),('rocket','Ракета','Пусть мечты взлетают','🚀',100,4),('galaxy','Галактика','Целая вселенная в подарок','🌌',150,5),('gold_star','Золотая звезда','Особенный сияющий подарок','⭐',200,6)
on conflict(id) do update set name=excluded.name,description=excluded.description,emoji=excluded.emoji,price=excluded.price,sort_order=excluded.sort_order,active=true;
create or replace function public.starship_redeem_promo(p_code text) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_code text:=lower(trim(coalesce(p_code,''))); v_reward bigint; v_balance bigint;
begin
if v_user is null then raise exception 'Нужно войти в аккаунт'; end if;
select reward into v_reward from public.starship_promo_codes where code=v_code and active=true;
if v_reward is null then raise exception 'Промокод не найден или отключён'; end if;
insert into public.starship_wallets(user_id,balance) values(v_user,0) on conflict(user_id) do nothing;
if exists(select 1 from public.starship_redemptions where user_id=v_user and code=v_code) then raise exception 'Этот промокод уже использован'; end if;
insert into public.starship_redemptions(user_id,code,reward) values(v_user,v_code,v_reward);
update public.starship_wallets set balance=balance+v_reward,updated_at=now() where user_id=v_user returning balance into v_balance;
insert into public.starship_transactions(user_id,amount,kind,note) values(v_user,v_reward,'promo','Промокод '||v_code);
return jsonb_build_object('reward',v_reward,'balance',v_balance);
end $$;
create or replace function public.starship_send_gift(p_receiver uuid,p_gift_id text,p_message text default '') returns jsonb language plpgsql security definer set search_path='' as $$
declare v_sender uuid:=auth.uid(); v_price bigint; v_balance bigint; v_gift uuid;
begin
if v_sender is null then raise exception 'Нужно войти в аккаунт'; end if;
if p_receiver is null or p_receiver=v_sender then raise exception 'Нельзя отправить подарок себе'; end if;
select price into v_price from public.starship_gifts where id=p_gift_id and active=true;
if v_price is null then raise exception 'Подарок недоступен'; end if;
perform 1 from public.profiles where id=p_receiver;
if not found then raise exception 'Получатель не найден'; end if;
insert into public.starship_wallets(user_id,balance) values(v_sender,0) on conflict(user_id) do nothing;
update public.starship_wallets set balance=balance-v_price,updated_at=now() where user_id=v_sender and balance>=v_price returning balance into v_balance;
if v_balance is null then raise exception 'Недостаточно STARSHIP. Активируй промокод'; end if;
insert into public.starship_user_gifts(sender_id,receiver_id,gift_id,message) values(v_sender,p_receiver,p_gift_id,left(coalesce(p_message,''),240)) returning id into v_gift;
insert into public.starship_transactions(user_id,amount,kind,note) values(v_sender,-v_price,'gift_sent','Подарок: '||p_gift_id);
insert into public.starship_transactions(user_id,amount,kind,note) values(p_receiver,0,'gift_received','Подарок получен');
return jsonb_build_object('gift_id',v_gift,'balance',v_balance);
end $$;
create or replace function public.starship_ensure_wallet() returns void language plpgsql security definer set search_path='' as $$
begin if auth.uid() is not null then insert into public.starship_wallets(user_id,balance) values(auth.uid(),0) on conflict(user_id) do nothing; end if; end $$;
alter table public.starship_wallets enable row level security; alter table public.starship_promo_codes enable row level security; alter table public.starship_redemptions enable row level security; alter table public.starship_gifts enable row level security; alter table public.starship_user_gifts enable row level security; alter table public.starship_transactions enable row level security;
drop policy if exists "wallet own read" on public.starship_wallets; create policy "wallet own read" on public.starship_wallets for select to authenticated using(user_id=auth.uid());
drop policy if exists "promo codes active read" on public.starship_promo_codes; create policy "promo codes active read" on public.starship_promo_codes for select to authenticated using(active=true);
drop policy if exists "redemptions own read" on public.starship_redemptions; create policy "redemptions own read" on public.starship_redemptions for select to authenticated using(user_id=auth.uid());
drop policy if exists "gifts active read" on public.starship_gifts; create policy "gifts active read" on public.starship_gifts for select to authenticated using(active=true);
drop policy if exists "user gifts participant read" on public.starship_user_gifts; create policy "user gifts participant read" on public.starship_user_gifts for select to authenticated using(sender_id=auth.uid() or receiver_id=auth.uid());
drop policy if exists "transactions own read" on public.starship_transactions; create policy "transactions own read" on public.starship_transactions for select to authenticated using(user_id=auth.uid());
revoke all on public.starship_wallets,public.starship_promo_codes,public.starship_redemptions,public.starship_gifts,public.starship_user_gifts,public.starship_transactions from anon,authenticated;
grant select on public.starship_wallets,public.starship_promo_codes,public.starship_redemptions,public.starship_gifts,public.starship_user_gifts,public.starship_transactions to authenticated;
revoke all on function public.starship_redeem_promo(text) from public,anon; revoke all on function public.starship_send_gift(uuid,text,text) from public,anon; revoke all on function public.starship_ensure_wallet() from public,anon;
grant execute on function public.starship_redeem_promo(text) to authenticated; grant execute on function public.starship_send_gift(uuid,text,text) to authenticated; grant execute on function public.starship_ensure_wallet() to authenticated;
