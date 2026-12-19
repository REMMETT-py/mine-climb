-- SQL tests for the flag rules (D-078, D-090). Run through the connector:
-- everything happens inside one DO block that ends by raising an exception,
-- so nothing it creates is kept. The exception's message is the report:
-- "PASS n" or the failures, one per line.
do $$
declare
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  c uuid := gen_random_uuid();
  report text := '';
  passed int := 0;
  got text;
  base jsonb := '{"v": 1, "pattern": "chevron", "field": 11, "second": 4, "mark": 18, "emblem": "pick", "motto": "Up and out"}';

  -- helpers as inline blocks below
begin
  insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values (a, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mctest_fa@players.mineclimb.invalid', '{"username": "mctest_fa"}', now(), now()),
         (b, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mctest_fb@players.mineclimb.invalid', '{"username": "mctest_fb"}', now(), now()),
         (c, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mctest_fc@players.mineclimb.invalid', '{"username": "mctest_fc"}', now(), now());

  -- 1. The rules, as a pure function.
  if public.mc_flag_problem(base) is null then passed := passed + 1; else report := report || E'\nvalid design refused: ' || public.mc_flag_problem(base); end if;
  if public.mc_flag_problem(base - 'motto') = 'format' then passed := passed + 1; else report := report || E'\nmissing key accepted'; end if;
  if public.mc_flag_problem(base || '{"extra": 1}') = 'format' then passed := passed + 1; else report := report || E'\nextra key accepted'; end if;
  if public.mc_flag_problem(base || '{"v": 2}') = 'format' then passed := passed + 1; else report := report || E'\nversion 2 accepted'; end if;
  if public.mc_flag_problem(base || '{"pattern": "tartan"}') = 'pattern' then passed := passed + 1; else report := report || E'\nunknown pattern accepted'; end if;
  if public.mc_flag_problem(base || '{"emblem": "skull"}') = 'emblem' then passed := passed + 1; else report := report || E'\nunknown emblem accepted'; end if;
  if public.mc_flag_problem(base || '{"field": 24}') = 'colour' then passed := passed + 1; else report := report || E'\ncolour 24 accepted'; end if;
  if public.mc_flag_problem(base || '{"field": 1.5}') = 'colour' then passed := passed + 1; else report := report || E'\nfractional colour accepted'; end if;
  if public.mc_flag_problem(base || '{"field": "3"}') = 'colour' then passed := passed + 1; else report := report || E'\ncolour as text accepted'; end if;
  if public.mc_flag_problem(base || '{"field": 10, "second": 11}') = 'contrast' then passed := passed + 1; else report := report || E'\ntwo blues on the cloth accepted'; end if;
  if public.mc_flag_problem(base || '{"mark": 10}') = 'contrast' then passed := passed + 1; else report := report || E'\nblue emblem on blue field accepted'; end if;
  if public.mc_flag_problem(base || '{"mark": 5}') = 'contrast' then passed := passed + 1; else report := report || E'\nochre emblem on yellow second accepted'; end if;
  if public.mc_flag_problem(base || '{"pattern": "plain", "mark": 5}') is null then passed := passed + 1; else report := report || E'\nplain field: the unseen second colour should not matter'; end if;
  if public.mc_flag_problem(base || '{"emblem": "none", "mark": 10}') is null then passed := passed + 1; else report := report || E'\nno emblem: the unseen mark colour should not matter'; end if;
  if public.mc_flag_problem(base || '{"motto": ""}') is null then passed := passed + 1; else report := report || E'\nempty motto refused'; end if;
  if public.mc_flag_problem(base || '{"motto": "Toujours plus haut !"}') is null then passed := passed + 1; else report := report || E'\nFrench motto refused'; end if;
  if public.mc_flag_problem(base || '{"motto": "Élan, cœur"}') is null then passed := passed + 1; else report := report || E'\naccented motto refused'; end if;
  if public.mc_flag_problem(base || '{"motto": "This motto is far too long ok"}') = 'motto' then passed := passed + 1; else report := report || E'\n25+ char motto accepted'; end if;
  if public.mc_flag_problem(base || '{"motto": " up"}') = 'motto' then passed := passed + 1; else report := report || E'\nleading space accepted'; end if;
  if public.mc_flag_problem(base || '{"motto": "up  up"}') = 'motto' then passed := passed + 1; else report := report || E'\ndouble space accepted'; end if;
  if public.mc_flag_problem(base || '{"motto": "<b>hi</b>"}') = 'motto' then passed := passed + 1; else report := report || E'\nmarkup accepted'; end if;
  if public.mc_flag_problem(base || '{"motto": "sh1t happens"}') = 'rude' then passed := passed + 1; else report := report || E'\nrude motto accepted'; end if;
  if public.mc_flag_problem(base || '{"motto": "quel con"}') = 'rude' then passed := passed + 1; else report := report || E'\nrude French word accepted'; end if;
  if public.mc_flag_problem(base || '{"motto": "Second wind"}') is null then passed := passed + 1; else report := report || E'\na clean motto refused as rude'; end if;
  if public.mc_flag_problem('[1, 2]'::jsonb) = 'format' then passed := passed + 1; else report := report || E'\nan array accepted'; end if;

  -- 2. The similarity key.
  if public.mc_flag_similar_key(base) = 'point:pick:5:2:9' then passed := passed + 1; else report := report || E'\nkey of base is ' || public.mc_flag_similar_key(base); end if;
  if public.mc_flag_similar_key(base || '{"pattern": "hoist", "field": 10, "second": 5, "mark": 19, "motto": "Other"}') = public.mc_flag_similar_key(base)
    then passed := passed + 1; else report := report || E'\nsame family, emblem and colour families should share a key'; end if;
  if public.mc_flag_similar_key(base || '{"pattern": "plain", "second": 0}') = public.mc_flag_similar_key(base || '{"pattern": "plain", "second": 6}')
    then passed := passed + 1; else report := report || E'\nplain: the unseen second colour should not change the key'; end if;
  if public.mc_flag_similar_key(base || '{"emblem": "star"}') <> public.mc_flag_similar_key(base)
    then passed := passed + 1; else report := report || E'\nanother emblem should be another key'; end if;
  if public.mc_flag_similar_key(base || '{"pattern": "cross"}') <> public.mc_flag_similar_key(base)
    then passed := passed + 1; else report := report || E'\nanother pattern family should be another key'; end if;
  if public.mc_flag_similar_key(base || '{"mark": 0}') <> public.mc_flag_similar_key(base)
    then passed := passed + 1; else report := report || E'\nanother emblem colour family should be another key'; end if;

  -- 3. As the players, through the API's rules.
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  if public.mc_flag_check(base) is null then passed := passed + 1; else report := report || E'\ncheck before any flag: ' || public.mc_flag_check(base); end if;
  begin
    insert into public.mc_flags (user_id, design) values (a, base || '{"motto": "fuck it"}');
    report := report || E'\na rude flag was stored';
  exception when others then
    if sqlerrm = 'mc_flag_rude' then passed := passed + 1; else report := report || E'\nrude flag: ' || sqlerrm; end if;
  end;
  insert into public.mc_flags (user_id, design) values (a, base);
  passed := passed + 1;
  if public.mc_flag_check(base || '{"emblem": "star"}') = 'have' then passed := passed + 1; else report := report || E'\ncheck after own flag should say have'; end if;
  begin
    insert into public.mc_flags (user_id, design) values (a, base || '{"emblem": "star"}');
    report := report || E'\na second flag was stored';
  exception when others then passed := passed + 1;
  end;
  begin
    update public.mc_flags set design = base || '{"emblem": "star"}' where user_id = a;
    get diagnostics got = row_count;
    if got = '0' then passed := passed + 1; else report := report || E'\nthe owner changed the flag'; end if;
  exception when others then passed := passed + 1;
  end;
  begin
    delete from public.mc_flags where user_id = a;
    get diagnostics got = row_count;
    if got = '0' then passed := passed + 1; else report := report || E'\nthe owner deleted the flag'; end if;
  exception when others then passed := passed + 1;
  end;

  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  if public.mc_flag_check(base || '{"pattern": "hoist", "field": 10, "second": 5, "mark": 19, "motto": "Mine"}') = 'similar' then passed := passed + 1; else report := report || E'\ncheck of a similar design should say similar'; end if;
  begin
    insert into public.mc_flags (user_id, design) values (b, base || '{"pattern": "hoist", "field": 10, "second": 5, "mark": 19, "motto": "Mine"}');
    report := report || E'\na too-similar flag was stored';
  exception when others then
    if sqlerrm = 'mc_flag_similar' then passed := passed + 1; else report := report || E'\nsimilar flag: ' || sqlerrm; end if;
  end;
  begin
    insert into public.mc_flags (user_id, design) values (b, base);
    report := report || E'\nthe exact same flag was stored';
  exception when others then passed := passed + 1;
  end;
  begin
    insert into public.mc_flags (user_id, design, similar_key) values (b, base || '{"emblem": "star"}', 'x');
    report := report || E'\na client wrote similar_key';
  exception when others then passed := passed + 1;
  end;
  begin
    insert into public.mc_flags (user_id, design) values (c, base || '{"emblem": "moon"}');
    report := report || E'\na flag was stored for someone else';
  exception when others then passed := passed + 1;
  end;
  if public.mc_flag_check(base || '{"emblem": "star"}') is null then passed := passed + 1; else report := report || E'\na different design should be free'; end if;
  insert into public.mc_flags (user_id, design) values (b, base || '{"emblem": "star"}');
  passed := passed + 1;
  if (select count(*) from public.mc_flags where user_id in (a, b)) = 2 then passed := passed + 1; else report := report || E'\nflags are readable by players'; end if;

  execute 'reset role';
  -- Even the project's own role cannot change a flag.
  begin
    update public.mc_flags set design = base || '{"emblem": "moon"}' where user_id = a;
    report := report || E'\nthe owner role changed a flag';
  exception when others then passed := passed + 1;
  end;
  -- Deleting the account frees the flag and its similarity key.
  delete from auth.users where id = a;
  if not exists (select 1 from public.mc_flags where user_id = a) then passed := passed + 1; else report := report || E'\naccount deletion kept the flag'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  if public.mc_flag_check(base || '{"pattern": "hoist", "field": 10, "second": 5, "mark": 19}') is null then passed := passed + 1; else report := report || E'\nthe deleted flag still blocks its look'; end if;
  execute 'reset role';

  raise exception 'MC_TEST % passed%', passed, case when report = '' then ', no failures' else E'\nFAILURES:' || report end;
end;
$$;
