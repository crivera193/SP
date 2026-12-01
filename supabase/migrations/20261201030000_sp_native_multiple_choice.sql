begin;
set local lock_timeout='4s';

-- Historical binary attempts still require a boolean. New football receipts
-- carry four choices and a private zero-based goal instead.
alter table sp_quiz.attempts drop constraint attempts_ready_prompt_check,
  add constraint attempts_ready_prompt_check check (
    status not in ('active','answered') or (prompt is not null and
    (answer is not null or (football and kick_prompt is not null and choices is not null
      and cardinality(choices)=4 and correct_goal is not null and correct_goal between 0 and 3))));

drop trigger build_choices on sp_quiz.attempts;
create trigger build_choices before update of status on sp_quiz.attempts
  for each row when (new.answer is not null) execute function sp_quiz.build_choices();

create function public.sp_quiz_generation_claim_v2() returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  job jsonb; a sp_quiz.attempts; r jsonb; options text[]; more text[];
  n integer; bits text; seed integer;
begin
  loop
    job:=public.sp_quiz_generation_claim();
    if job is null then return null; end if;
    select * into strict a from sp_quiz.attempts where id=(job->>'id')::uuid;
    if not a.football then return job||jsonb_build_object('football',false); end if;
    r:=a.claimed_rules;
    if job->'topic'='null'::jsonb then return job||jsonb_build_object('football',true); end if;
    if r->>'form'='binary' then
      seed:=(hashtextextended(a.id::text,1) & 2147483647)%240;
      select v,b into n,bits from (
        select 16+(seed+i)%240 v,i from generate_series(0,239) i
      ) nums cross join lateral (select ltrim((v::bit(8))::text,'0') b) bin
      where not exists (select 1 from sp_quiz.attempts h where h.user_id=a.user_id
        and h.generation_topic=a.generation_topic and h.kick_prompt is not null
        and h.kick_prompt ~ ('\m'||b||'\M')) order by i limit 1;
      r:=r||jsonb_build_object('correct',n::text,'wording',replace(r->>'wording','{input}',bits),
        'pattern',replace(r->>'pattern','{input}',bits));
    end if;
    if r->>'correct' ~ '^-?[0-9]+$' then
      n:=(r->>'correct')::integer;
      options:=array[n::text,(n+1)::text,(n+3)::text,(case when n>1 then n-1 else n+2 end)::text];
    else
      select extra into more from sp_quiz.choice_distractors where topic_id=a.generation_topic;
      options:=array[r->>'correct',r->>'decoy']||more;
    end if;
    if cardinality(options)=4 and (select count(distinct lower(trim(v))) from unnest(options) v where trim(v)<>'')=4 then
      r:=r||jsonb_build_object('options',options);
      update sp_quiz.attempts set claimed_rules=r where id=a.id;
      return jsonb_set(job,'{topic,rules}',r)||jsonb_build_object('football',true);
    end if;
    update sp_quiz.attempts set generation_rejected_topics=array_append(generation_rejected_topics,generation_topic),
      worker_token=null,worker_deadline=null where id=a.id;
  end loop;
end $$;

create function public.sp_quiz_finish_choices(attempt_id uuid,claim_token uuid,question text,options text[],correct_answer text)
returns boolean language plpgsql security definer set search_path='' as $$
declare a sp_quiz.attempts; approved text[]; shuffled text[];
begin
  select * into a from sp_quiz.attempts where id=attempt_id and football and status='generating'
    and worker_token=claim_token and worker_deadline>clock_timestamp() for update;
  if not found then return false; end if;
  select array_agg(v order by v) into approved from jsonb_array_elements_text(a.claimed_rules->'options') v;
  if approved is null or question is null or length(question) not between 5 and 300
    or regexp_count(question,'____')<>1
    or not (lower(question)=lower(replace(a.claimed_rules->>'wording','{value}','____'))
      or question ~* ('^(?:'||replace(a.claimed_rules->>'pattern','{value}','____')||')$'))
    or correct_answer is distinct from (a.claimed_rules->>'correct')
    or cardinality(options) is distinct from 4
    or (select array_agg(v order by v) from unnest(options) v) is distinct from approved then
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

revoke all on function public.sp_quiz_generation_claim_v2(),public.sp_quiz_finish_choices(uuid,uuid,text,text[],text) from public,anon,authenticated;
grant execute on function public.sp_quiz_generation_claim_v2(),public.sp_quiz_finish_choices(uuid,uuid,text,text[],text) to service_role;
notify pgrst,'reload schema';
commit;
