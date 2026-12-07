begin;
set local lock_timeout='4s';

-- Allow up to three draft/review pairs with the worker's 15-second HTTP timeout.
create function public.sp_quiz_claim_for_review() returns jsonb
language plpgsql security definer set search_path='' as $$
declare job jsonb;
begin
  job := public.sp_quiz_generation_claim_v2();
  if (job->>'football')::boolean and job->'topic' <> 'null'::jsonb then
    update sp_quiz.attempts set worker_deadline=greatest(worker_deadline,clock_timestamp()+interval '2 minutes')
      where id=(job->>'id')::uuid and worker_token=(job->>'token')::uuid;
  end if;
  return job;
end $$;

-- The worker generates and reviews the content. This endpoint verifies the
-- lease and stores a playable four-goal receipt. The previous RPC continues
-- to serve already-installed workers during rollout.
create function public.sp_quiz_publish_reviewed_choices(attempt_id uuid,claim_token uuid,question text,options text[],correct_answer text)
returns boolean language plpgsql security definer set search_path='' as $$
declare a sp_quiz.attempts; shuffled text[];
begin
  select * into a from sp_quiz.attempts where id=attempt_id and football and status='generating'
    and worker_token=claim_token and worker_deadline>clock_timestamp() for update;
  if not found then return false; end if;
  if nullif(btrim(question),'') is null or length(question) > 300
    or cardinality(options) is distinct from 4 or array_ndims(options) is distinct from 1
    or (select count(distinct lower(btrim(v))) from unnest(options) v where nullif(btrim(v),'') is not null) <> 4
    or correct_answer is null or array_position(options,correct_answer) is null then
    return false;
  end if;
  select array_agg(v order by random()) into shuffled from unnest(options) v;
  update sp_quiz.attempts set status='active',prompt=question,kick_prompt=question,
    choices=shuffled,correct_goal=array_position(shuffled,correct_answer)-1,answer=null,
    generation_rejected_topics='{}',worker_token=null,worker_deadline=null where id=a.id;
  perform realtime.send(sp_quiz.attempt_payload(a.id),'quiz-ready','sp-quiz-player:'||a.user_id::text,true);
  return true;
exception when unique_violation then return false;
end $$;

revoke all on function public.sp_quiz_claim_for_review(),public.sp_quiz_publish_reviewed_choices(uuid,uuid,text,text[],text)
  from public,anon,authenticated;
grant execute on function public.sp_quiz_claim_for_review(),public.sp_quiz_publish_reviewed_choices(uuid,uuid,text,text[],text)
  to service_role;
notify pgrst,'reload schema';
commit;
