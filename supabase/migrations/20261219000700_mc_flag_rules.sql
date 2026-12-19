-- The banner maker's rules (D-090). A design is compact JSON:
--   {"v": 1, "pattern": "chevron", "field": 11, "second": 4, "mark": 18,
--    "emblem": "pick", "motto": "Up and out"}
-- field, second and mark are indices into a palette of 24 colours, two shades
-- of each of 12 colour families (family = index / 2). The lists are the same
-- as game/data/online/flags.json (tools/check_online.py keeps them equal).
--
-- Too similar (the bible's "same shape, pattern and emblem with every colour
-- close"): two flags are too similar when they have the same pattern family,
-- the same emblem, and every colour that shows in the same colour family.
-- A colour that does not show is left out: the second colour of a plain field,
-- the emblem colour of a flag with no emblem. The motto never counts. That is
-- one text, similar_key, worked out here and unique, so the rule holds even
-- for two players pressing Confirm in the same second.

-- Which family a pattern belongs to (mirrors are the same family), or null.
create or replace function public.mc_flag_pattern_family(p_pattern text)
returns text
language sql
immutable
set search_path = ''
as $$
  select '{"plain": "plain", "fess": "horizontal", "per_fess": "horizontal", "stripes": "horizontal", "wave": "horizontal", "pale": "vertical", "per_pale": "vertical", "tricolour": "vertical", "bend": "diagonal", "bend_sinister": "diagonal", "per_bend": "diagonal", "per_bend_sinister": "diagonal", "cross": "cross", "saltire": "cross", "chevron": "point", "hoist": "point", "quarters": "checks", "checks": "checks", "border": "frame", "disc": "frame"}'::jsonb ->> p_pattern
$$;

-- True when a text (a motto) holds a rude word: the username lists, read
-- word by word and run together, digits read as letters, accents dropped.
create or replace function public.mc_text_rude(p_text text)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  low text;
  joined text;
begin
  low := translate(lower(coalesce(p_text, '')), '01345789@$!', 'oieastbgasi');
  low := translate(low, 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ', 'aaaaaaceeeeiiiinooooouuuuyyoa');
  joined := regexp_replace(low, '[^a-z]', '', 'g');
  if exists (select 1 from unnest(array['fuck', 'fuk', 'fck', 'shit', 'cunt', 'nigg', 'fag', 'bitch', 'whore', 'slut', 'rapist', 'nazi', 'hitler', 'porn', 'pussy', 'penis', 'vagina', 'dick', 'cock', 'jizz', 'wank', 'twat', 'retard', 'molest', 'pedo', 'incest', 'dildo', 'boob', 'horny', 'hentai', 'semen', 'orgasm', 'blowjob', 'handjob', 'bastard', 'douche', 'kike', 'wetback', 'tranny', 'heil', 'merde', 'putain', 'salope', 'connard', 'connasse', 'encule', 'couille', 'batard', 'chatte', 'branleur', 'branlette', 'bougnoul', 'negre', 'youpin', 'tapette', 'gouine', 'salaud', 'enfoire', 'foutre', 'tamere', 'niquer', 'niquetamere']) as w where position(w in joined) > 0) then
    return true;
  end if;
  return exists (select 1 from regexp_split_to_table(regexp_replace(low, '[^a-z]+', ' ', 'g'), ' ') as x
                 where x = any(array['ass', 'arse', 'sex', 'cum', 'tit', 'tits', 'rape', 'anus', 'spic', 'chink', 'gook', 'kkk', 'pute', 'putes', 'con', 'cons', 'pd', 'fdp', 'ntm', 'cul', 'bite', 'nique', 'teub', 'zob', 'sexy', 'nude', 'milf', 'prick', 'anal']));
end;
$$;

-- Why a design is refused, or null when it is a valid flag:
-- format, pattern, emblem, colour, contrast, motto, rude.
create or replace function public.mc_flag_problem(p_design jsonb)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  emblems constant text[] := array['none', 'star', 'sun', 'moon', 'peak', 'sun_peak', 'pick', 'ring', 'crystal', 'flame', 'drop', 'snowflake', 'lantern', 'bell', 'gear', 'leaf', 'mushroom', 'fish', 'bird', 'anchor', 'key', 'crown', 'arrow', 'heart', 'rune'];
  v_keys text[];
  v_key text;
  f int;
  s int;
  m int;
  v_pattern text;
  v_emblem text;
  v_motto text;
begin
  if p_design is null or jsonb_typeof(p_design) <> 'object' then
    return 'format';
  end if;
  select array_agg(k collate "C" order by k collate "C") into v_keys from jsonb_object_keys(p_design) as k;
  if v_keys is distinct from array['emblem', 'field', 'mark', 'motto', 'pattern', 'second', 'v']::text[] then
    return 'format';
  end if;
  if p_design -> 'v' <> '1'::jsonb then
    return 'format';
  end if;
  if jsonb_typeof(p_design -> 'pattern') <> 'string' or public.mc_flag_pattern_family(p_design ->> 'pattern') is null then
    return 'pattern';
  end if;
  if jsonb_typeof(p_design -> 'emblem') <> 'string' or not ((p_design ->> 'emblem') = any(emblems)) then
    return 'emblem';
  end if;
  foreach v_key in array array['field', 'second', 'mark'] loop
    if jsonb_typeof(p_design -> v_key) <> 'number' or (p_design ->> v_key) !~ '^[0-9]{1,2}$'
       or (p_design ->> v_key)::int > 23 then
      return 'colour';
    end if;
  end loop;
  v_pattern := p_design ->> 'pattern';
  v_emblem := p_design ->> 'emblem';
  f := (p_design ->> 'field')::int;
  s := (p_design ->> 'second')::int;
  m := (p_design ->> 'mark')::int;
  -- The two colours of the cloth are always of two families, and an emblem
  -- never sits on a colour of its own family.
  if f / 2 = s / 2 then
    return 'contrast';
  end if;
  if v_emblem <> 'none' and (m / 2 = f / 2 or (v_pattern <> 'plain' and m / 2 = s / 2)) then
    return 'contrast';
  end if;
  if jsonb_typeof(p_design -> 'motto') <> 'string' then
    return 'format';
  end if;
  v_motto := p_design ->> 'motto';
  if char_length(v_motto) > 24 or v_motto <> btrim(v_motto) or position('  ' in v_motto) > 0
     or v_motto !~ '^[A-Za-zÀ-ÖØ-öø-ÿŒœ0-9 ''.,!?-]*$' then
    return 'motto';
  end if;
  if public.mc_text_rude(v_motto) then
    return 'rude';
  end if;
  return null;
end;
$$;

-- The text two too-similar flags share (see the top of this file).
create or replace function public.mc_flag_similar_key(p_design jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select public.mc_flag_pattern_family(p_design ->> 'pattern')
    || ':' || (p_design ->> 'emblem')
    || ':' || ((p_design ->> 'field')::int / 2)::text
    || ':' || case when p_design ->> 'pattern' = 'plain' then '-' else ((p_design ->> 'second')::int / 2)::text end
    || ':' || case when p_design ->> 'emblem' = 'none' then '-' else ((p_design ->> 'mark')::int / 2)::text end
$$;

alter table public.mc_flags add column similar_key text not null unique;

comment on column public.mc_flags.similar_key is 'pattern family : emblem : colour families that show. Unique: no two flags too similar (D-090).';

-- The banner maker asks before the hold-to-confirm: null when this design can
-- be made now, else why not (a problem above, or "have": this player already
-- has a flag, "similar": another flag is too close).
create or replace function public.mc_flag_check(p_design jsonb)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  v_problem text := public.mc_flag_problem(p_design);
begin
  if v_problem is not null then
    return v_problem;
  end if;
  if exists (select 1 from public.mc_flags where user_id = (select auth.uid())) then
    return 'have';
  end if;
  if exists (select 1 from public.mc_flags where similar_key = public.mc_flag_similar_key(p_design)) then
    return 'similar';
  end if;
  return null;
end;
$$;

revoke all on function public.mc_flag_pattern_family(text) from public, anon;
revoke all on function public.mc_text_rude(text) from public, anon;
revoke all on function public.mc_flag_problem(jsonb) from public, anon;
revoke all on function public.mc_flag_similar_key(jsonb) from public, anon;
revoke all on function public.mc_flag_check(jsonb) from public, anon;
grant execute on function public.mc_flag_pattern_family(text) to authenticated;
grant execute on function public.mc_text_rude(text) to authenticated;
grant execute on function public.mc_flag_problem(jsonb) to authenticated;
grant execute on function public.mc_flag_similar_key(jsonb) to authenticated;
grant execute on function public.mc_flag_check(jsonb) to authenticated;

-- The guard of D-078, now also refusing a bad or too-similar design.
create or replace function public.mc_flags_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_problem text;
begin
  if tg_op = 'INSERT' then
    v_problem := public.mc_flag_problem(new.design);
    if v_problem is not null then
      raise exception 'mc_flag_%', v_problem using errcode = '23514';
    end if;
    new.design_hash := encode(pg_catalog.sha256(convert_to(new.design::text, 'UTF8')), 'hex');
    new.similar_key := public.mc_flag_similar_key(new.design);
    new.created_at := now();
    if exists (select 1 from public.mc_flags where similar_key = new.similar_key) then
      raise exception 'mc_flag_similar' using errcode = '23505';
    end if;
    return new;
  end if;
  if tg_op = 'DELETE' and not exists (select 1 from auth.users where id = old.user_id) then
    return old;   -- the account itself is being deleted: its flag goes with it
  end if;
  raise exception 'a flag is permanent' using errcode = '42501';
end;
$$;

revoke all on function public.mc_flags_guard() from public, anon, authenticated;
