-- Admin Mode on the server (D-092), the defence in depth of the bible's §7.
-- When the admin turns Admin Mode on, the game calls mc_admin_mode(true): the
-- server checks mc_profiles.is_admin and marks the account as in Admin Mode
-- for 3 minutes; the game renews it every 60 s while Admin Mode stays on, and
-- calls mc_admin_mode(false) when it is turned off. While the mark stands,
-- every save write of that account is refused here (its last position, its
-- flag, and each table of saves added later gets the same trigger), so even a
-- bug in the game's own SaveGate cannot keep anything done in Admin Mode.
-- If the game stops (crash, quit, lost network), the mark runs out by itself.

create table public.mc_admin_mode (
  user_id uuid primary key references auth.users (id) on delete cascade,
  until   timestamptz not null
);

comment on table public.mc_admin_mode is 'Accounts in Admin Mode now (until the time given). Written only by mc_admin_mode().';

alter table public.mc_admin_mode enable row level security;

-- Nobody reads or writes it through the API (no grant, no policy): only the
-- function below, which checks is_admin first.
revoke all on public.mc_admin_mode from anon, authenticated;

create or replace function public.mc_admin_mode(p_on boolean)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if not coalesce(p_on, false) then
    delete from public.mc_admin_mode where user_id = v_me;
    return false;
  end if;
  if not exists (select 1 from public.mc_profiles where id = v_me and is_admin) then
    raise exception 'mc_not_admin' using errcode = '42501';
  end if;
  insert into public.mc_admin_mode (user_id, until) values (v_me, now() + interval '3 minutes')
  on conflict (user_id) do update set until = excluded.until;
  return true;
end;
$$;

revoke all on function public.mc_admin_mode(boolean) from public, anon;
grant execute on function public.mc_admin_mode(boolean) to authenticated;

-- Refuses a save write from an account in Admin Mode.
create or replace function public.mc_admin_mode_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from public.mc_admin_mode where user_id = new.user_id and until > now()) then
    raise exception 'mc_admin_mode' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.mc_admin_mode_guard() from public, anon, authenticated;

create trigger mc_admin_mode_guard
  before insert or update on public.mc_positions
  for each row execute function public.mc_admin_mode_guard();

create trigger mc_admin_mode_guard
  before insert on public.mc_flags
  for each row execute function public.mc_admin_mode_guard();
