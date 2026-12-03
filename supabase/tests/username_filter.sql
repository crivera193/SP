-- Run against an SP database with the filter deployed. All fixture rows roll back.
begin;
do $$
declare
  actor uuid := gen_random_uuid();
  candidate text;
  snapshot jsonb;
  initial_name text := 'vaquero_' || substr(replace(actor::text, '-', ''), 1, 8);
  next_name text := 'cowboy_' || substr(replace(actor::text, '-', ''), 1, 8);
begin
  foreach candidate in array array['cassidy','classof2027','assistant_coach','shiitake'] loop
    if not sp_quiz.username_allowed(candidate) then
      raise exception 'Clean username rejected: %', candidate;
    end if;
  end loop;
  foreach candidate in array array['sh1t', 'vaquero_mierda', 'mierda7'] loop
    if public.sp_signup_username_available(candidate) then
      raise exception 'Blocked username reported available: %', candidate;
    end if;
    begin
      insert into auth.users(id, email, raw_user_meta_data)
      values(actor, actor::text || '@utrgv.edu', jsonb_build_object('trainer_username', candidate));
      raise exception 'Expected signup rejection: %', candidate;
    exception when sqlstate 'PT422' then null;
    end;
  end loop;

  insert into auth.users(id, email, raw_user_meta_data)
  values(actor, actor::text || '@utrgv.edu', jsonb_build_object('trainer_username', initial_name));
  perform set_config('request.jwt.claim.sub', actor::text, true);
  snapshot := public.sp_trainer_read();
  if snapshot->'profile'->>'username' is distinct from initial_name then
    raise exception 'Expected clean signup';
  end if;

  foreach candidate in array array['f_u_c_k','mierda_7','pendejo99',next_name] loop
    begin
      perform public.sp_trainer_save_major(candidate, '', '', 'cowboy',
        (snapshot->'profile'->>'revision')::bigint, '');
      if candidate <> next_name then raise exception 'Expected rename rejection: %', candidate; end if;
    exception when sqlstate 'PT422' then
      if candidate = next_name then raise; end if;
    end;
  end loop;
  if (select username from sp_quiz.player_profiles where id = actor) is distinct from next_name then
    raise exception 'Expected clean rename';
  end if;
end;
$$;
rollback;
