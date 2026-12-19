-- Accounts (D-075). Players sign up through Supabase Auth with a username and
-- a password. The game turns the username into an address nobody ever sees
-- (<name>@players.mineclimb.invalid, a domain that can never receive mail), so
-- no email server is needed. A trigger creates the profile and refuses a bad
-- name, so the rules hold even for a client that skips its own checks.
-- The username "Ruben" is the admin (is_admin, set here and nowhere else).

-- Why a name is refused, or null when it is fine. The same lists are in
-- game/data/online/names.json (tools/check_online.py keeps them equal).
create or replace function public.mc_name_problem(p_name text)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  folded text;
begin
  if p_name is null or char_length(p_name) < 3 or char_length(p_name) > 16 then
    return 'length';
  end if;
  if p_name !~ '^[A-Za-z0-9_]+$' then
    return 'chars';
  end if;
  folded := regexp_replace(translate(lower(p_name), '01345789@$!', 'oieastbgasi'), '[^a-z]', '', 'g');
  if lower(p_name) = any(array['admin', 'administrator', 'moderator', 'mod', 'staff', 'support', 'system', 'server', 'official', 'mineclimb', 'root', 'null', 'undefined', 'guest', 'player', 'nobody', 'everyone', 'anonymous']) then
    return 'reserved';
  end if;
  if folded = any(array['ass', 'arse', 'sex', 'cum', 'tit', 'tits', 'rape', 'anus', 'spic', 'chink', 'gook', 'kkk', 'pute', 'putes', 'con', 'cons', 'pd', 'fdp', 'ntm', 'cul', 'bite', 'nique', 'teub', 'zob', 'sexy', 'nude', 'milf', 'prick', 'anal'])
     or exists (select 1 from unnest(array['fuck', 'fuk', 'fck', 'shit', 'cunt', 'nigg', 'fag', 'bitch', 'whore', 'slut', 'rapist', 'nazi', 'hitler', 'porn', 'pussy', 'penis', 'vagina', 'dick', 'cock', 'jizz', 'wank', 'twat', 'retard', 'molest', 'pedo', 'incest', 'dildo', 'boob', 'horny', 'hentai', 'semen', 'orgasm', 'blowjob', 'handjob', 'bastard', 'douche', 'kike', 'wetback', 'tranny', 'heil', 'merde', 'putain', 'salope', 'connard', 'connasse', 'encule', 'couille', 'batard', 'chatte', 'branleur', 'branlette', 'bougnoul', 'negre', 'youpin', 'tapette', 'gouine', 'salaud', 'enfoire', 'foutre', 'tamere', 'niquer', 'niquetamere']) as w where position(w in folded) > 0) then
    return 'rude';
  end if;
  if exists (select 1 from public.mc_profiles where lower(username) = lower(p_name)) then
    return 'taken';
  end if;
  return null;
end;
$$;

create table public.mc_profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  username   text not null check (username ~ '^[A-Za-z0-9_]{3,16}$'),
  is_admin   boolean not null default false,
  created_at timestamptz not null default now()
);

comment on table public.mc_profiles is 'One row per player. Written only by the sign-up trigger; usernames are public.';

create unique index mc_profiles_username_lower_idx on public.mc_profiles (lower(username));

alter table public.mc_profiles enable row level security;

-- Everyone may read names (they are shown above the miners). Nobody writes
-- through the API: no insert, update or delete grant, so is_admin can never
-- be set by a client.
revoke all on public.mc_profiles from anon, authenticated;
grant select on public.mc_profiles to anon, authenticated;

create policy mc_profiles_read on public.mc_profiles
  for select to anon, authenticated
  using (true);

-- Anyone may ask whether a name is free (the sign-up screen does, before it
-- sends anything). It runs with the caller's rights and reads only names.
grant execute on function public.mc_name_problem(text) to anon, authenticated;

-- The sign-up trigger. Only game accounts (the synthetic domain) are touched.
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
  values (new.id, v_name, lower(v_name) = 'ruben');
  return new;
end;
$$;

revoke all on function public.mc_on_new_user() from public, anon, authenticated;

create trigger mc_on_new_user
  after insert on auth.users
  for each row execute function public.mc_on_new_user();

-- A player deletes their own account: the auth user goes, and with it (by
-- cascade) the profile and everything else of theirs. Crash reports they sent
-- keep the log but lose the link to them.
create or replace function public.mc_delete_account()
returns void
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
  update public.mc_crash_reports set user_id = null where user_id = v_me;
  delete from auth.users where id = v_me;
end;
$$;

revoke all on function public.mc_delete_account() from public, anon;
grant execute on function public.mc_delete_account() to authenticated;
