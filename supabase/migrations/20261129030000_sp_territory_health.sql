begin;

alter table sp_quiz.locations
  add column max_hp numeric not null default 100 check(max_hp>0),
  add column hp numeric not null default 100 check(hp>0 and hp<=max_hp);
alter table sp_quiz.locations alter column hp drop default;
update sp_quiz.locations set repeat_after_seconds=600 where repeat_after_seconds<>600;
alter table sp_quiz.progression_settings
  add column attack_percent numeric not null default 25 check(attack_percent>0 and attack_percent<=100),
  add column shot_seconds integer not null default 15 check(shot_seconds between 1 and 3600);
alter table sp_quiz.attempts
  add column budget_hp numeric, add column rest_seconds integer, add column shot_seconds integer,
  add column deadline timestamptz, add column damage numeric,
  add column timed_out boolean not null default false, add column locked_until timestamptz;
create index territory_cooldowns on sp_quiz.attempts(user_id,location_id,locked_until desc)
  where locked_until is not null;

create function sp_quiz.territory_site() returns trigger language plpgsql set search_path='' as $$
begin
  if tg_op='INSERT' then new.hp:=coalesce(new.hp,new.max_hp);
  elsif new.owner_team_id is distinct from old.owner_team_id then
    new.play_version:=greatest(new.play_version,old.play_version+1);
    update sp_quiz.attempts set status='retired',worker_token=null,worker_deadline=null
      where location_id=old.id and status in ('active','generating','generation_failed');
  end if;
  return new;
end $$;
create trigger zz_territory_site before insert or update on sp_quiz.locations for each row execute function sp_quiz.territory_site();

create function sp_quiz.attack_snapshot() returns trigger language plpgsql set search_path='' as $$
declare prior sp_quiz.attempts;
begin
  if not new.football then return new; end if;
  if tg_op='INSERT' then
    if new.question_number>1 then select * into prior from sp_quiz.attempts where id=new.previous_question; end if;
    select coalesce(prior.budget_hp,l.max_hp*c.attack_percent/100),coalesce(prior.rest_seconds,l.repeat_after_seconds),
      coalesce(prior.shot_seconds,c.shot_seconds) into strict new.budget_hp,new.rest_seconds,new.shot_seconds
      from sp_quiz.locations l cross join sp_quiz.progression_settings c where l.id=new.location_id and c.id;
  elsif new.status='active' and old.status='generating' then
    new.deadline:=clock_timestamp()+make_interval(secs=>new.shot_seconds);
  end if;
  return new;
end $$;
create trigger zz_attack_snapshot before insert or update of status on sp_quiz.attempts
  for each row execute function sp_quiz.attack_snapshot();
update sp_quiz.attempts a set budget_hp=l.max_hp*c.attack_percent/100,rest_seconds=l.repeat_after_seconds,shot_seconds=c.shot_seconds
  from sp_quiz.locations l cross join sp_quiz.progression_settings c
  where l.id=a.location_id and c.id and a.football and a.status<>'retired';
update sp_quiz.attempts set locked_until=answered_at+make_interval(secs=>rest_seconds)
  where football and status='answered' and question_number=round_size and answered_at+make_interval(secs=>rest_seconds)>clock_timestamp();

alter function sp_quiz.location_payload(text) rename to pre_health_location;
create function sp_quiz.location_payload(lid text) returns jsonb language sql stable set search_path='' as $$
  select sp_quiz.pre_health_location(l.id)||jsonb_build_object('hp',l.hp,'max_hp',l.max_hp,
    'friendly',exists(select 1 from sp_teams.memberships m where m.user_id=auth.uid() and m.team_id=l.owner_team_id))
  from sp_quiz.locations l where l.id=lid;
$$;

create function sp_quiz.check_shot_time(aid uuid) returns void language plpgsql set search_path='' as $$
declare a sp_quiz.attempts; site sp_quiz.locations;
begin
  select * into a from sp_quiz.attempts where id=aid;
  if a.id is null or a.status<>'active' or not a.football or (a.deadline is not null and a.deadline>clock_timestamp()) then return; end if;
  perform pg_advisory_xact_lock(hashtextextended(a.user_id::text,61117));
  select * into site from sp_quiz.locations where id=a.location_id for update;
  select * into a from sp_quiz.attempts where id=aid for update;
  if a.status<>'active' or a.play_version<>site.play_version then return; end if;
  if a.deadline is null then
    update sp_quiz.attempts set deadline=clock_timestamp()+make_interval(secs=>shot_seconds) where id=aid;
  elsif a.deadline<=clock_timestamp() then
    update sp_quiz.attempts set status='answered',answered_at=a.deadline,timed_out=true,damage=0,correct=false,
      awarded_points=0,reward_level=a.kick_level,hit_goal=-1,captured=false,xp_gain=0,
      locked_until=case when a.question_number=a.round_size then a.deadline+make_interval(secs=>a.rest_seconds) end where id=aid;
    if a.question_number=a.round_size then
      insert into sp_quiz.player_progress as p(user_id,completed_attacks) values(a.user_id,1)
      on conflict(user_id) do update set completed_attacks=p.completed_attacks+1,revision=p.revision+1;
      perform sp_quiz.evaluate_trainer_achievements(a.user_id);
    end if;
  end if;
end $$;

alter function sp_quiz.attempt_payload(uuid) rename to pre_health_attempt;
create function sp_quiz.attempt_payload(aid uuid) returns jsonb language plpgsql volatile set search_path='' as $$
declare result jsonb;
begin
  perform sp_quiz.check_shot_time(aid);
  select sp_quiz.pre_health_attempt(a.id)||case when a.football then jsonb_build_object(
    'deadline',a.deadline,'damage',a.damage,'timed_out',a.timed_out,'retry_at',a.locked_until) else '{}'::jsonb end
    into result from sp_quiz.attempts a where a.id=aid;
  return result;
end $$;

alter function public.sp_quiz_round(text,uuid,uuid,double precision,double precision,double precision,timestamptz)
  set schema sp_quiz;
revoke all on function sp_quiz.sp_quiz_round(text,uuid,uuid,double precision,double precision,double precision,timestamptz)
  from public,anon,authenticated;
create function public.sp_quiz_round(location_id text,request_id uuid,previous_attempt uuid,
  latitude double precision,longitude double precision,accuracy_meters double precision,fix_at timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=sp_teams.require_player(); site sp_quiz.locations; latest sp_quiz.attempts; locked uuid; parent uuid:=previous_attempt;
begin
  perform pg_advisory_xact_lock(hashtextextended(actor::text,61117));
  select * into site from sp_quiz.locations where id=location_id for update;
  perform sp_quiz.require_fix(location_id,latitude,longitude,accuracy_meters,fix_at);
  select * into latest from sp_quiz.attempts a where a.user_id=actor and a.location_id=site.id
    and a.play_version=site.play_version and a.status<>'retired' order by a.created_at desc,a.id desc limit 1;
  if latest.status='active' then perform sp_quiz.check_shot_time(latest.id); end if;
  select a.id into locked from sp_quiz.attempts a where a.user_id=actor and a.location_id=site.id and a.locked_until>clock_timestamp()
    order by a.locked_until desc limit 1;
  if locked is not null then return sp_quiz.attempt_payload(locked); end if;
  if exists(select 1 from sp_teams.memberships where user_id=actor and team_id=site.owner_team_id) then
    raise exception 'Your team controls this stop.' using errcode='PT409';
  end if;
  if parent is null then
    select a.previous_question into parent from sp_quiz.attempts a where a.user_id=actor and a.request_id=sp_quiz_round.request_id
      and a.location_id=site.id and a.question_number=1;
    if not found and latest.locked_until<=clock_timestamp() and latest.question_number=latest.round_size
      and not exists(select 1 from sp_quiz.attempts a where a.user_id=actor and a.request_id=sp_quiz_round.request_id) then parent:=latest.id; end if;
  end if;
  if parent is not null and exists(select 1 from sp_quiz.attempts a where a.id=parent and a.user_id=actor and a.location_id=site.id
    and a.locked_until<=clock_timestamp() and a.play_version<>site.play_version) then parent:=null; end if;
  return sp_quiz.sp_quiz_round(location_id,request_id,parent,latitude,longitude,accuracy_meters,fix_at);
end $$;
grant execute on function public.sp_quiz_round(text,uuid,uuid,double precision,double precision,double precision,timestamptz) to authenticated;
revoke all on function public.sp_quiz_round(text,uuid,uuid,double precision,double precision,double precision,timestamptz) from public,anon;
create or replace function public.sp_quiz_begin(location_id text,request_id uuid,latitude double precision,longitude double precision,
 accuracy_meters double precision,fix_at timestamptz) returns jsonb language sql security definer set search_path='' as $$
 select public.sp_quiz_round($1,$2,null,$3,$4,$5,$6);
$$;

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
    dealt:=least(site.hp,round(a.budget_hp*a.question_number/a.round_size,4)-round(a.budget_hp*(a.question_number-1)/a.round_size,4));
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
revoke all on function sp_quiz.territory_site(),sp_quiz.attack_snapshot(),sp_quiz.check_shot_time(uuid),
  sp_quiz.attempt_payload(uuid),sp_quiz.location_payload(text) from public,anon,authenticated;
notify pgrst,'reload schema';
commit;
