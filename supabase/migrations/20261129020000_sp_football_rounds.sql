begin;

alter table sp_quiz.progression_settings
  add column questions_per_round integer not null default 4 check (questions_per_round >= 4);
alter table sp_quiz.attempts
  add column question_number integer not null default 1,
  add column round_size integer not null default 4,
  add column previous_question uuid unique references sp_quiz.attempts(id),
  add constraint valid_round_position check (round_size >= 4 and question_number between 1 and round_size);

alter function sp_quiz.attempt_payload(uuid) rename to single_question_payload;
create function sp_quiz.attempt_payload(aid uuid) returns jsonb
language sql volatile set search_path='' as $$
  select sp_quiz.single_question_payload(a.id) ||
    case when a.football then jsonb_build_object('question_number',a.question_number,'round_size',a.round_size)
         else '{}'::jsonb end
  from sp_quiz.attempts a where a.id=aid;
$$;
revoke all on function sp_quiz.attempt_payload(uuid) from public,anon,authenticated;

create function public.sp_quiz_round(location_id text,request_id uuid,previous_attempt uuid,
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
    if parent.football and parent.question_number<parent.round_size then
      position_in_round:=parent.question_number+1;
      size_of_round:=parent.round_size;
    end if;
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
    if not latest.football and latest.status in ('active','generating','generation_failed') then
      update sp_quiz.attempts set status='retired',worker_token=null,worker_deadline=null where id=latest.id;
    end if;
    insert into sp_quiz.attempts(user_id,team_id,location_id,request_id,play_version,status,
      previous_question,question_number,round_size)
    values(actor,player_team,site.id,request_id,site.play_version,'generating',
      previous_attempt,position_in_round,size_of_round) returning * into target;
  else
    update sp_quiz.attempts set status='generating',worker_token=null,worker_deadline=null where id=target.id;
  end if;
  perform realtime.send('{}'::jsonb,'quiz-request','sp-quiz-worker',true);
  return sp_quiz.attempt_payload(target.id);
end $$;
revoke all on function public.sp_quiz_round(text,uuid,uuid,double precision,double precision,double precision,timestamptz)
  from public,anon,authenticated;
grant execute on function public.sp_quiz_round(text,uuid,uuid,double precision,double precision,double precision,timestamptz)
  to authenticated;
notify pgrst,'reload schema';
commit;
