-- Crash reports (D-075). After a session that did not end cleanly, the game
-- sends the tail of the previous log, its version, OS, video adapter and the
-- last scene. Anyone may insert (no account needed); nobody can read through
-- the API. Read them through the dashboard or the connector only.

create table public.mc_crash_reports (
  id         bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  user_id    uuid default auth.uid(),
  version    text not null check (char_length(version) between 1 and 32),
  os         text not null default '' check (char_length(os) <= 64),
  adapter    text not null default '' check (char_length(adapter) <= 200),
  scene      text not null default '' check (char_length(scene) <= 200),
  log_tail   text not null default '' check (char_length(log_tail) <= 64000)
);

comment on table public.mc_crash_reports is 'Insert-only crash reports from the game. No API reads.';

alter table public.mc_crash_reports enable row level security;

-- Only these columns may be written by clients; id, created_at and user_id are
-- set by the server. No select, update or delete for anyone through the API.
revoke all on public.mc_crash_reports from anon, authenticated;
grant insert (version, os, adapter, scene, log_tail) on public.mc_crash_reports to anon, authenticated;

create policy mc_crash_reports_insert on public.mc_crash_reports
  for insert to anon, authenticated
  with check (char_length(log_tail) <= 64000 and char_length(version) <= 32);

-- A flood guard: at most 120 reports a minute from everyone together.
create or replace function public.mc_crash_reports_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select count(*) from public.mc_crash_reports
      where created_at > now() - interval '1 minute') >= 120 then
    raise exception 'too many crash reports, try later' using errcode = '54000';
  end if;
  return new;
end;
$$;

revoke all on function public.mc_crash_reports_guard() from public, anon, authenticated;

create trigger mc_crash_reports_guard
  before insert on public.mc_crash_reports
  for each row execute function public.mc_crash_reports_guard();

create index mc_crash_reports_created_at_idx on public.mc_crash_reports (created_at desc);
