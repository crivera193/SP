begin;

alter table sp_quiz.locations
  drop constraint locations_repeat_after_seconds_check,
  add constraint locations_repeat_after_seconds_check check (repeat_after_seconds between 0 and 86400),
  alter column repeat_after_seconds set default 0;

update sp_quiz.locations set repeat_after_seconds = 0 where repeat_after_seconds <> 0;

-- A new question in an unfinished round inherits its parent's rest setting.
-- Update open or resumable rounds and release any outstanding completion locks.
update sp_quiz.attempts
set rest_seconds = 0,
    locked_until = case when locked_until is not null then least(locked_until, now()) end
where football and (locked_until > now() or
  (rest_seconds is distinct from 0 and
    (status in ('active','generating','generation_failed') or
     (status = 'answered' and question_number < round_size
      and answered_at + interval '30 seconds' >= now()))));

-- Keep the idle-round expiry separate from the completed-round replay wait.
create or replace function sp_quiz.sp_quiz_round(location_id text,request_id uuid,previous_attempt uuid,
  latitude double precision,longitude double precision,accuracy_meters double precision,fix_at timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  actor uuid:=sp_teams.require_player();
  site sp_quiz.locations;
  latest sp_quiz.attempts;
  parent sp_quiz.attempts;
  target sp_quiz.attempts;
  player_team text;
  position_in_round integer:=1;
  size_of_round integer;
  link uuid:=previous_attempt;
  stale boolean;
begin
  if request_id is null or coalesce(nullif(current_setting('request.headers',true),'')::jsonb->>'x-sp-football','')<>'v1' then
    raise exception 'A football client and request ID are required.' using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(actor::text,61117));
  select * into site from sp_quiz.locations l where l.id=location_id for update;
  perform sp_quiz.require_fix(location_id,latitude,longitude,accuracy_meters,fix_at);
  select m.team_id into strict player_team from sp_teams.memberships m where m.user_id=actor;
  select * into target from sp_quiz.attempts a where a.user_id=actor and a.request_id=sp_quiz_round.request_id;
  if target.id is not null and (target.location_id<>site.id or target.previous_question is distinct from previous_attempt) then
    raise exception 'Request belongs to another question.' using errcode='22023';
  end if;
  select * into latest from sp_quiz.attempts a where a.user_id=actor and a.location_id=site.id
    and a.play_version=site.play_version and a.status<>'retired' order by a.created_at desc,a.id desc limit 1;
  stale:=latest.football and (latest.question_number<latest.round_size or latest.status<>'answered')
    and coalesce(latest.answered_at,latest.deadline,latest.created_at)
      +interval '30 seconds'<=clock_timestamp();
  if previous_attempt is not null then
    select * into parent from sp_quiz.attempts a where a.id=previous_attempt and a.user_id=actor
      and a.location_id=site.id and a.play_version=site.play_version and a.status='answered';
    if parent.id is null then raise exception 'Finish the current question first.' using errcode='PT409'; end if;
    if target.id is null then
      select * into target from sp_quiz.attempts a where a.previous_question=parent.id;
    end if;
    if target.id is null and latest.id is distinct from parent.id then
      raise exception 'Reopen the current round.' using errcode='PT409';
    end if;
    if not stale and parent.football and parent.question_number<parent.round_size then
      position_in_round:=parent.question_number+1;
      size_of_round:=parent.round_size;
    end if;
  elsif target.id is null and stale then
    if latest.status='answered' then link:=latest.id; end if;
  elsif target.id is null and latest.football and (latest.status<>'answered'
      or latest.question_number<latest.round_size
      or latest.answered_at+make_interval(secs=>site.repeat_after_seconds)>clock_timestamp()) then
    target:=latest;
  end if;
  if target.id is not null and target.status<>'generation_failed' then
    return sp_quiz.attempt_payload(target.id);
  end if;
  if not exists(select 1 from sp_quiz.generation_settings where singleton and enabled) then
    raise exception 'Football question generation is unavailable.' using errcode='55000';
  end if;
  if target.id is null then
    if size_of_round is null then
      select questions_per_round into strict size_of_round from sp_quiz.progression_settings where id;
    end if;
    if (not latest.football or stale) and latest.status in ('active','generating','generation_failed') then
      update sp_quiz.attempts set status='retired',worker_token=null,worker_deadline=null where id=latest.id;
    end if;
    insert into sp_quiz.attempts(user_id,team_id,location_id,request_id,play_version,status,
      previous_question,question_number,round_size)
    values(actor,player_team,site.id,request_id,site.play_version,'generating',
      link,position_in_round,size_of_round) returning * into target;
  else
    update sp_quiz.attempts set status='generating',worker_token=null,worker_deadline=null where id=target.id;
  end if;
  perform realtime.send('{}'::jsonb,'quiz-request','sp-quiz-worker',true);
  return sp_quiz.attempt_payload(target.id);
end $$;

commit;

select count(*) as stops_with_replay_wait
from sp_quiz.locations where repeat_after_seconds > 0;
