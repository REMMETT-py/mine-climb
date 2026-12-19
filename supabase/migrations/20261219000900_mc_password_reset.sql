-- Forgot password without email (Ruben, 19 Dec 2026, D-093): the player asks
-- for a reset by name; the server makes a one-time six-digit code that only
-- an admin can see (Ruben's admin menu in the game). The admin gives it to the
-- player, who types it with a new password; the code works once, for 24 hours,
-- and five wrong tries spend it.
create table public.mc_reset_requests (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  code       text not null,
  tries      int not null default 0,
  created_at timestamptz not null default now(),
  used_at    timestamptz
);
create index mc_reset_requests_user on public.mc_reset_requests (user_id, created_at desc);
alter table public.mc_reset_requests enable row level security;
-- No policy and no grant: nobody reads or writes it through the API; only the
-- functions below (security definer) touch it.
revoke all on public.mc_reset_requests from anon, authenticated;

-- Ask for a code. Says nothing about whether the name exists. A request still
-- open keeps its code (asking again does not make a new one).
create or replace function public.mc_request_reset(p_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
begin
  select id into v_user from public.mc_profiles where lower(username) = lower(trim(p_name));
  if v_user is null then
    return;
  end if;
  if exists (select 1 from public.mc_reset_requests
             where user_id = v_user and used_at is null and tries < 5
               and created_at > now() - interval '24 hours') then
    return;
  end if;
  -- At most three codes a day for one name: fifteen guesses at a six-digit code.
  if (select count(*) from public.mc_reset_requests
      where user_id = v_user and created_at > now() - interval '24 hours') >= 3 then
    return;
  end if;
  if (select count(*) from public.mc_reset_requests where created_at > now() - interval '1 hour') > 200 then
    raise exception 'mc_busy' using errcode = 'P0001';
  end if;
  insert into public.mc_reset_requests (user_id, code)
  values (v_user, lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0'));
end;
$$;
revoke all on function public.mc_request_reset(text) from public;
grant execute on function public.mc_request_reset(text) to anon, authenticated;

-- The admin's list: open requests, newest first.
create or replace function public.mc_reset_codes()
returns table (username text, code text, asked_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.mc_profiles where id = auth.uid() and is_admin) then
    raise exception 'mc_not_admin' using errcode = '42501';
  end if;
  return query
    select p.username, r.code, r.created_at
    from public.mc_reset_requests r join public.mc_profiles p on p.id = r.user_id
    where r.used_at is null and r.tries < 5 and r.created_at > now() - interval '24 hours'
    order by r.created_at desc
    limit 50;
end;
$$;
revoke all on function public.mc_reset_codes() from public, anon;
grant execute on function public.mc_reset_codes() to authenticated;

-- Spend a code on a new password. Returns 'ok', 'wrong' (name, code or
-- expired), or 'password' (too short). Every session of the account ends.
create or replace function public.mc_reset_password(p_name text, p_code text, p_password text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
  v_req public.mc_reset_requests;
begin
  if p_password is null or length(p_password) < 8 or length(p_password) > 72 then
    return 'password';
  end if;
  select id into v_user from public.mc_profiles where lower(username) = lower(trim(p_name));
  if v_user is null then
    return 'wrong';
  end if;
  select * into v_req from public.mc_reset_requests
    where user_id = v_user and used_at is null and tries < 5 and created_at > now() - interval '24 hours'
    order by created_at desc limit 1
    for update;
  if not found then
    return 'wrong';
  end if;
  if v_req.code <> trim(coalesce(p_code, '')) then
    update public.mc_reset_requests set tries = tries + 1 where id = v_req.id;
    return 'wrong';
  end if;
  update auth.users
    set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')), updated_at = now()
    where id = v_user;
  delete from auth.sessions where user_id = v_user;
  update public.mc_reset_requests set used_at = now() where id = v_req.id;
  return 'ok';
end;
$$;
revoke all on function public.mc_reset_password(text, text, text) from public;
grant execute on function public.mc_reset_password(text, text, text) to anon, authenticated;
