begin;

create or replace function sp_quiz.submit_answer(attempt_id uuid,command_id uuid,selected boolean,dx integer,dy integer,
 latitude double precision,longitude double precision,accuracy_meters double precision,fix_at timestamptz) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid:=sp_teams.require_player(); a sp_quiz.attempts; site sp_quiz.locations;
  hit integer; good boolean; dealt numeric:=0; capture boolean:=false; finished boolean; award integer:=0; gained integer:=0; at_time timestamptz;
begin
  if command_id is null then raise exception 'Command ID required.' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended(actor::text,61117));
  select * into a from sp_quiz.attempts where id=attempt_id and user_id=actor;
  if a.id is null then raise exception 'Quiz unavailable.' using errcode='42501'; end if;
  select * into site from sp_quiz.locations where id=a.location_id for update;
  perform sp_quiz.check_shot_time(a.id);
  select * into a from sp_quiz.attempts where id=attempt_id for update;
  if a.status='answered' then
    if not a.timed_out and (a.command_id is distinct from submit_answer.command_id or a.selected is distinct from selected
      or a.kick_dx is distinct from dx or a.kick_dy is distinct from dy) then
      raise exception 'Already answered.' using errcode='PT409'; end if;
    return sp_quiz.attempt_payload(a.id);
  end if;
  if not a.football or selected is not null or dx is null or dy is null then raise exception 'Use the football round.' using errcode='PT409'; end if;
  if a.status<>'active' or a.play_version<>site.play_version or a.team_id=site.owner_team_id then
    raise exception 'This attack is no longer available.' using errcode='PT409'; end if;
  perform sp_quiz.require_fix(site.id,latitude,longitude,accuracy_meters,fix_at);
  hit:=sp_quiz.kick_goal(dx,dy,a.wind,a.wet); good:=hit=a.correct_goal;
  if good then
    dealt:=least(site.hp,site.max_hp / 2);
    capture:=dealt=site.hp;
    select case when a.kick_level>=bonus_from_level then bonus_quiz_points else base_quiz_points end into strict award from sp_contacts.settings where id;
    gained:=(a.xp_rules->>'correct')::int+case when capture then (a.xp_rules->>'capture')::int else 0 end;
  end if;
  finished:=capture or a.question_number=a.round_size; at_time:=clock_timestamp();
  update sp_quiz.attempts set status='answered',answered_at=at_time,correct=good,awarded_points=award,reward_level=a.kick_level,
    command_id=submit_answer.command_id,hit_goal=hit,kick_dx=dx,kick_dy=dy,damage=dealt,captured=capture,xp_gain=gained,
    locked_until=case when finished then at_time+make_interval(secs=>a.rest_seconds) end where id=a.id;
  if good then
    update sp_quiz.locations set hp=case when capture then max_hp else hp-dealt end,
      owner_team_id=case when capture then a.team_id else owner_team_id end where id=site.id;
    insert into sp_quiz.scores(location_id,team_id,correct,points) values(site.id,a.team_id,1,award)
      on conflict(location_id,team_id) do update set correct=sp_quiz.scores.correct+1,points=sp_quiz.scores.points+excluded.points,
        reached_order=nextval('sp_quiz.score_order');
  end if;
  insert into sp_quiz.player_progress as p(user_id,xp,correct_kicks,captures,completed_attacks)
    values(actor,gained,good::int,capture::int,finished::int) on conflict(user_id) do update set
    xp=p.xp+excluded.xp,correct_kicks=p.correct_kicks+excluded.correct_kicks,captures=p.captures+excluded.captures,
    completed_attacks=p.completed_attacks+excluded.completed_attacks,revision=p.revision+1;
  perform sp_quiz.evaluate_trainer_achievements(actor);
  perform realtime.send('{}','trainer-changed','sp-trainer:'||actor::text,true);
  return sp_quiz.attempt_payload(a.id);
end $$;

commit;
