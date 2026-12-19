-- The permanent flag, first part (D-076). One flag per player, made once and
-- never changed: no update or delete grant or policy for anyone through the
-- API, and a trigger that refuses every update and every delete except the
-- one that comes with deleting the account (which frees its hash). The hash is
-- worked out here from the design itself (jsonb text is canonical: keys in a
-- fixed order, no spaces), so no game can claim another's. The "too similar"
-- check waits for the banner maker's design format.

create table public.mc_flags (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  design      jsonb not null check (jsonb_typeof(design) = 'object' and pg_column_size(design) <= 4096),
  design_hash text not null unique,
  created_at  timestamptz not null default now()
);

comment on table public.mc_flags is 'Each player''s flag: written once, never changed. Hash unique.';

alter table public.mc_flags enable row level security;

revoke all on public.mc_flags from anon, authenticated;
grant select on public.mc_flags to anon, authenticated;
grant insert (user_id, design) on public.mc_flags to authenticated;

create policy mc_flags_read on public.mc_flags
  for select to anon, authenticated
  using (true);

create policy mc_flags_insert_own on public.mc_flags
  for insert to authenticated
  with check (user_id = (select auth.uid()));

create or replace function public.mc_flags_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.design_hash := encode(pg_catalog.sha256(convert_to(new.design::text, 'UTF8')), 'hex');
    new.created_at := now();
    return new;
  end if;
  if tg_op = 'DELETE' and not exists (select 1 from auth.users where id = old.user_id) then
    return old;   -- the account itself is being deleted: its flag goes with it
  end if;
  raise exception 'a flag is permanent' using errcode = '42501';
end;
$$;

revoke all on function public.mc_flags_guard() from public, anon, authenticated;

create trigger mc_flags_guard
  before insert or update or delete on public.mc_flags
  for each row execute function public.mc_flags_guard();
