-- Nobody becomes admin by choosing a name (anyone can download the game and
-- could register "Ruben" first). The sign-up trigger now always writes
-- is_admin = false; the admin is set by hand, once Ruben has made his account
-- (docs/YOUR-TODO.md), with:
--   update public.mc_profiles set is_admin = true where lower(username) = 'ruben';
create or replace function public.mc_on_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_problem text;
begin
  if new.email is null or new.email not like '%@players.mineclimb.invalid' then
    return new;
  end if;
  v_name := coalesce(new.raw_user_meta_data ->> 'username', '');
  if split_part(new.email, '@', 1) <> lower(v_name) then
    raise exception 'mc_username_mismatch' using errcode = '23514';
  end if;
  v_problem := public.mc_name_problem(v_name);
  if v_problem is not null then
    raise exception 'mc_username_%', v_problem using errcode = '23514';
  end if;
  insert into public.mc_profiles (id, username, is_admin)
  values (new.id, v_name, false);
  return new;
end;
$$;

revoke all on function public.mc_on_new_user() from public, anon, authenticated;
