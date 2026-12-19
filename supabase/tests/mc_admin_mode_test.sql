-- SQL tests for Admin Mode on the server (D-092). Like mc_flag_rules_test.sql:
-- one DO block that ends by raising its report, so nothing is kept.
do $$
declare
  adm uuid := gen_random_uuid();
  pl uuid := gen_random_uuid();
  report text := '';
  passed int := 0;
  base jsonb := '{"v": 1, "pattern": "cross", "field": 0, "second": 18, "mark": 4, "emblem": "crown", "motto": ""}';
begin
  insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values (adm, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mctest_adm@players.mineclimb.invalid', '{"username": "mctest_adm"}', now(), now()),
         (pl, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mctest_pl@players.mineclimb.invalid', '{"username": "mctest_pl"}', now(), now());
  update public.mc_profiles set is_admin = true where id = adm;

  -- A player who is not admin cannot turn it on, nor read the table.
  perform set_config('request.jwt.claims', json_build_object('sub', pl, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.mc_admin_mode(true);
    report := report || E'\na player turned Admin Mode on';
  exception when others then
    if sqlerrm = 'mc_not_admin' then passed := passed + 1; else report := report || E'\nplayer: ' || sqlerrm; end if;
  end;
  begin
    perform 1 from public.mc_admin_mode;
    report := report || E'\na player read mc_admin_mode';
  exception when others then passed := passed + 1;
  end;
  begin
    insert into public.mc_admin_mode (user_id, until) values (pl, now() + interval '1 day');
    report := report || E'\na player wrote mc_admin_mode';
  exception when others then passed := passed + 1;
  end;
  insert into public.mc_positions (user_id, x, y, level) values (pl, 1, 2, 1);
  passed := passed + 1;

  -- The admin, with Admin Mode off, saves like anyone.
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  insert into public.mc_positions (user_id, x, y, level) values (adm, 3, 40, 1);
  passed := passed + 1;
  -- (The Admin Mode guard runs before the 10-second write limit, so the
  -- refusals below are Admin Mode's, not the limit's.)
  -- On: every save write is refused by the server, even the project's own role.
  if public.mc_admin_mode(true) then passed := passed + 1; else report := report || E'\nadmin could not turn it on'; end if;
  execute 'reset role';
  begin
    update public.mc_positions set x = 7 where user_id = adm;
    report := report || E'\nthe owner role wrote a position in Admin Mode';
  exception when others then
    if sqlerrm = 'mc_admin_mode' then passed := passed + 1; else report := report || E'\nowner position: ' || sqlerrm; end if;
  end;
  execute 'set local role authenticated';
  begin
    insert into public.mc_positions (user_id, x, y, level) values (adm, 9, 900, 3)
      on conflict (user_id) do update set x = excluded.x, y = excluded.y, level = excluded.level;
    report := report || E'\na position was saved in Admin Mode';
  exception when others then
    if sqlerrm = 'mc_admin_mode' then passed := passed + 1; else report := report || E'\nadmin position: ' || sqlerrm; end if;
  end;
  begin
    insert into public.mc_flags (user_id, design) values (adm, base);
    report := report || E'\na flag was made in Admin Mode';
  exception when others then
    if sqlerrm = 'mc_admin_mode' then passed := passed + 1; else report := report || E'\nadmin flag: ' || sqlerrm; end if;
  end;
  execute 'reset role';
  if (select y from public.mc_positions where user_id = adm) = 40 then passed := passed + 1; else report := report || E'\nthe saved position moved'; end if;
  -- A lapsed mark (no renewal for 3 minutes: the game stopped) no longer blocks.
  update public.mc_admin_mode set until = now() - interval '1 second' where user_id = adm;
  execute 'set local role authenticated';
  insert into public.mc_flags (user_id, design) values (adm, base);
  passed := passed + 1;
  -- Off again: saves count again.
  if public.mc_admin_mode(true) then passed := passed + 1; end if;
  if not public.mc_admin_mode(false) then passed := passed + 1; else report := report || E'\noff did not answer false'; end if;
  execute 'reset role';
  if not exists (select 1 from public.mc_admin_mode where user_id = adm) then passed := passed + 1; else report := report || E'\noff kept the mark'; end if;
  delete from public.mc_positions where user_id = adm;   -- clear of the 10 s write limit
  execute 'set local role authenticated';
  insert into public.mc_positions (user_id, x, y, level) values (adm, 5, 50, 1)
    on conflict (user_id) do update set x = excluded.x, y = excluded.y, level = excluded.level;
  passed := passed + 1;
  execute 'reset role';
  -- Not signed in: refused.
  perform set_config('request.jwt.claims', '{"role": "anon"}', true);
  execute 'set local role anon';
  begin
    perform public.mc_admin_mode(true);
    report := report || E'\nanon called mc_admin_mode';
  exception when others then passed := passed + 1;
  end;
  execute 'reset role';

  raise exception 'MC_TEST % passed%', passed, case when report = '' then ', no failures' else E'\nFAILURES:' || report end;
end;
$$;
