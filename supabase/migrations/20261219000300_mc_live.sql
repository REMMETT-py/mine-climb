-- Live players (D-075). Every signed-in player joins a private Realtime
-- broadcast channel for the level they are in, "mc-level-<n>", and sends
-- where their miner is a few times a second. Only signed-in players may
-- listen or send, and only on these topics, and only broadcast (no presence).
-- Realtime keeps nothing: these policies are checked when a channel is joined.

create policy mc_live_listen on realtime.messages
  for select to authenticated
  using (
    (select realtime.topic()) ~ '^mc-level-[0-9]{1,2}$'
    and realtime.messages.extension = 'broadcast'
  );

create policy mc_live_send on realtime.messages
  for insert to authenticated
  with check (
    (select realtime.topic()) ~ '^mc-level-[0-9]{1,2}$'
    and realtime.messages.extension = 'broadcast'
  );
