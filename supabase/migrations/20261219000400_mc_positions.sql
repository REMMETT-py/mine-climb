-- Last positions (D-075). While playing, the game writes where its miner is
-- once a minute (an upsert of one row per player). Other players read the rows
-- near their own height to show where someone stopped, as a small marker.
-- Players read everyone's row and write only their own; the time is the
-- server's; a row cannot be rewritten more often than every 10 seconds.

create table public.mc_positions (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  x          real not null check (x between -2000 and 2000),
  y          real not null check (y between -200 and 6000),
  level      smallint not null check (level between 1 and 99),
  updated_at timestamptz not null default now()
);

comment on table public.mc_positions is 'Each player''s last position, written every 60 s while playing.';

create index mc_positions_level_y_idx on public.mc_positions (level, y);

alter table public.mc_positions enable row level security;

revoke all on public.mc_positions from anon, authenticated;
grant select on public.mc_positions to authenticated;
grant insert (user_id, x, y, level) on public.mc_positions to authenticated;
-- user_id too: an upsert sets every column it sends; the policy keeps it the player's own.
grant update (user_id, x, y, level) on public.mc_positions to authenticated;

create policy mc_positions_read on public.mc_positions
  for select to authenticated
  using (true);

create policy mc_positions_insert_own on public.mc_positions
  for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy mc_positions_update_own on public.mc_positions
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create or replace function public.mc_positions_stamp()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and old.updated_at > now() - interval '10 seconds' then
    raise exception 'position written too often' using errcode = '54000';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

revoke all on function public.mc_positions_stamp() from public, anon, authenticated;

create trigger mc_positions_stamp
  before insert or update on public.mc_positions
  for each row execute function public.mc_positions_stamp();
