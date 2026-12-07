-- SP reviewed-worker prerequisite: 20261207010000_sp_varied_fact_questions.sql.
begin;
set local lock_timeout = '5s';

alter table sp_quiz.generation_settings add column pool_enabled boolean not null default true;
alter table sp_quiz.attempts add column pool_variant_id uuid unique;

-- A row is empty, reserved for generation, or ready. Six fixed slots per team
-- bound both stock and in-flight jobs, even with multiple worker PCs.
create table sp_quiz.review_pool (
  team_id text not null references sp_teams.catalog(id),
  slot smallint not null check (slot between 1 and 6),
  variant_id uuid unique,
  token uuid,
  available_at timestamptz not null default '-infinity',
  topic_id text references sp_quiz.generation_topics(id) on delete set null,
  rules jsonb, question text, choices text[], answer text, ready_at timestamptz,
  primary key (team_id, slot),
  check ((ready_at is null and question is null and choices is null and answer is null)
      or (ready_at is not null and variant_id is not null and token is null and rules is not null
          and question is not null and choices is not null and cardinality(choices)=4
          and answer is not null and array_position(choices,answer) is not null))
);
create unique index review_pool_distinct_ready_question on sp_quiz.review_pool
  (team_id,(regexp_replace(lower(question),'[^[:alnum:]]','','g'))) where ready_at is not null;
alter table sp_quiz.review_pool enable row level security;
revoke all on sp_quiz.review_pool from public, anon, authenticated, service_role;
insert into sp_quiz.review_pool(team_id,slot)
select id, s from sp_teams.catalog cross join generate_series(1,6) s;

create function sp_quiz.claim_pool_slot() returns jsonb
language plpgsql set search_path='' as $$
declare
  p sp_quiz.review_pool; t sp_quiz.generation_topics; r jsonb;
  vid uuid := gen_random_uuid(); lease uuid := gen_random_uuid();
  opts text[]; n integer; bits text; extra_choices text[];
begin
  if not exists(select 1 from sp_quiz.generation_settings where singleton and enabled and pool_enabled)
    then return null; end if;
  select s.* into p from sp_quiz.review_pool s
  join sp_teams.catalog c on c.id=s.team_id and c.enabled
  where s.ready_at is null and s.available_at<=clock_timestamp()
  order by (select count(*) from sp_quiz.review_pool o where o.team_id=s.team_id
            and (o.ready_at is not null or o.token is not null and o.available_at>clock_timestamp())),
           s.available_at,c.sort_order,s.slot
  limit 1 for update of s skip locked;
  if not found then return null; end if;

  for t in
    select g.* from sp_quiz.generation_topics g
    where g.enabled and g.team_id=p.team_id
    order by (g.id is not distinct from p.topic_id),
             (select count(*) from sp_quiz.review_pool o where o.topic_id=g.id and o.variant_id is not null),
             random()
  loop
    r := sp_quiz.exercise_rules(t.rules, vid);
    if r->>'form'='binary' then
      n := 16 + ((hashtextextended(vid::text,1) & 2147483647) % 240)::integer;
      bits := ltrim((n::bit(8))::text,'0');
      r := r||jsonb_build_object('correct',n::text,'wording',replace(r->>'wording','{input}',bits),
                                 'pattern',replace(r->>'pattern','{input}',bits));
    end if;
    if r->>'correct' ~ '^-?[0-9]+$' then
      n := (r->>'correct')::integer;
      opts := array[n::text,(n+1)::text,(n+3)::text,(case when n>1 then n-1 else n+2 end)::text];
    else
      select d.extra into extra_choices from sp_quiz.choice_distractors d where d.topic_id=t.id;
      opts := array[r->>'correct',r->>'decoy']||extra_choices;
    end if;
    if cardinality(opts)<>4 or
       (select count(distinct lower(trim(v))) from unnest(opts) v where nullif(trim(v),'') is not null)<>4
       then continue; end if;
    r := r||jsonb_build_object('options',opts);
    update sp_quiz.review_pool set variant_id=vid,token=lease,topic_id=t.id,rules=r,
        available_at=clock_timestamp()+interval '2 minutes'
      where team_id=p.team_id and slot=p.slot;
    return jsonb_build_object('id',vid,'token',lease,'team_id',p.team_id,'football',true,
              'topic',jsonb_build_object('evidence',t.evidence,'rules',r));
  end loop;
  update sp_quiz.review_pool set variant_id=null,token=null,topic_id=null,rules=null,
    available_at=clock_timestamp()+interval '30 seconds' where team_id=p.team_id and slot=p.slot;
  return null;
end $$;

-- Keep the public worker API and its existing handling of real player jobs.
-- Moving functions intact preserves their bodies and any prior migrations.
alter function public.sp_quiz_claim_for_review() set schema sp_quiz;
alter function public.sp_quiz_publish_reviewed_choices(uuid,uuid,text,text[],text) set schema sp_quiz;
alter function public.sp_quiz_generation_finish(uuid,uuid,text,boolean) set schema sp_quiz;

create function public.sp_quiz_claim_for_review() returns jsonb
language plpgsql security definer set search_path='' as $$
declare job jsonb;
begin
  job := sp_quiz.sp_quiz_claim_for_review();
  if job is not null then return job; end if;
  return sp_quiz.claim_pool_slot();
end $$;

create function public.sp_quiz_publish_reviewed_choices(attempt_id uuid, claim_token uuid,
    question text, options text[], correct_answer text) returns boolean
language plpgsql security definer set search_path='' as $$
declare p sp_quiz.review_pool;
begin
  select * into p from sp_quiz.review_pool s where s.variant_id=attempt_id for update;
  if not found then
    return sp_quiz.sp_quiz_publish_reviewed_choices(attempt_id,claim_token,question,options,correct_answer);
  end if;
  if p.token is null or p.token is distinct from claim_token or p.available_at<=clock_timestamp()
     or nullif(btrim(question),'') is null or length(question)>300
     or cardinality(options) is distinct from 4 or array_ndims(options) is distinct from 1
     or (select count(distinct lower(btrim(v))) from unnest(options) v where nullif(btrim(v),'') is not null)<>4
     or correct_answer is null or array_position(options,correct_answer) is null then return false; end if;
  update sp_quiz.review_pool set question=btrim(sp_quiz_publish_reviewed_choices.question),
    choices=options,answer=correct_answer,ready_at=clock_timestamp(),token=null
    where variant_id=attempt_id;
  return true;
exception when unique_violation then
  -- The worker may try another draft if another slot already holds this question.
  return false;
end $$;

create function public.sp_quiz_generation_finish(attempt_id uuid,claim_token uuid,statement text,expected boolean)
returns boolean language plpgsql security definer set search_path='' as $$
begin
  -- A worker reports null after exhausting its generation/review attempts.
  if exists(select 1 from sp_quiz.review_pool where variant_id=attempt_id) then
    if statement is not null or expected is not null then return false; end if;
    update sp_quiz.review_pool set variant_id=null,token=null,rules=null,
      available_at=clock_timestamp()+interval '15 seconds'
      where variant_id=attempt_id and token=claim_token and available_at>clock_timestamp();
    return found;
  end if;
  return sp_quiz.sp_quiz_generation_finish(attempt_id,claim_token,statement,expected);
end $$;

-- Run only after the original round flow creates or retries an eligible attempt.
-- The normal active-transition triggers still start the shot clock and snapshot scoring.
create function sp_quiz.deal_reviewed_variant() returns trigger
language plpgsql security definer set search_path='' as $$
declare p sp_quiz.review_pool; shuffled text[]; last_topic text;
begin
  if tg_op='UPDATE' then
    if old.status<>'generation_failed' then return null; end if;
  end if;
  if not exists(select 1 from sp_quiz.generation_settings where singleton and enabled and pool_enabled)
    then return null; end if;
  select a.generation_topic into last_topic from sp_quiz.attempts a
    where a.user_id=new.user_id and a.football and a.kick_prompt is not null
    order by a.created_at desc,a.id desc limit 1;

  for p in
    select s.* from sp_quiz.review_pool s join sp_quiz.generation_topics g on g.id=s.topic_id and g.enabled
    where s.team_id=new.team_id and s.ready_at is not null
      and not exists (
        select 1 from sp_quiz.attempts a
        where a.user_id=new.user_id and a.football and a.kick_prompt is not null and (
          regexp_replace(lower(a.kick_prompt),'[^[:alnum:]]','','g')
            =regexp_replace(lower(s.question),'[^[:alnum:]]','','g')
          or (a.generation_topic=s.topic_id and
            regexp_replace(lower(a.claimed_rules->>'wording'),'[^[:alnum:]]','','g')
              =regexp_replace(lower(s.rules->>'wording'),'[^[:alnum:]]','','g'))))
    order by (s.topic_id is not distinct from last_topic),s.ready_at,s.slot
    for update of s skip locked
  loop
    select array_agg(v order by random()) into shuffled from unnest(p.choices) v;
    begin
      update sp_quiz.attempts set generation_topic=p.topic_id,claimed_rules=p.rules,
        pool_variant_id=p.variant_id,status='active',prompt=p.question,kick_prompt=p.question,
        choices=shuffled,correct_goal=array_position(shuffled,p.answer)-1,answer=null,
        worker_token=null,worker_deadline=null,generation_rejected_topics='{}'
        where id=new.id and status='generating' and worker_token is null;
      if not found then return null; end if;
    exception when unique_violation then continue;
    end;
    update sp_quiz.review_pool set variant_id=null,token=null,rules=null,question=null,
      choices=null,answer=null,ready_at=null,available_at='-infinity'
      where team_id=p.team_id and slot=p.slot;
    perform realtime.send(sp_quiz.attempt_payload(new.id),'quiz-ready','sp-quiz-player:'||new.user_id::text,true);
    return null;
  end loop;

  -- A saturated team can hold six questions this player already saw. Rotate one
  -- on a miss; the original on-demand path can claim this request immediately.
  if not exists(select 1 from sp_quiz.review_pool where team_id=new.team_id and ready_at is null) then
    update sp_quiz.review_pool set variant_id=null,token=null,rules=null,question=null,
      choices=null,answer=null,ready_at=null,available_at='-infinity'
      where (team_id,slot)=(select s.team_id,s.slot from sp_quiz.review_pool s
        where s.team_id=new.team_id and s.ready_at is not null order by s.ready_at
        limit 1 for update skip locked);
  end if;
  return null;
end $$;
create trigger deal_reviewed_variant after insert or update of status on sp_quiz.attempts
  for each row when (new.football and new.status='generating')
  execute function sp_quiz.deal_reviewed_variant();

-- Withdraw stock and outstanding leases when a source fact/choice changes.
create function sp_quiz.invalidate_review_pool() returns trigger
language plpgsql security definer set search_path='' as $$
declare ids text[];
begin
  if tg_table_name='generation_topics' then
    ids:=array[old.id];
  else
    if tg_op='INSERT' then ids:=array[new.topic_id];
    elsif tg_op='DELETE' then ids:=array[old.topic_id];
    else ids:=array[old.topic_id,new.topic_id]; end if;
  end if;
  update sp_quiz.review_pool set variant_id=null,token=null,rules=null,question=null,
    choices=null,answer=null,ready_at=null,available_at='-infinity',topic_id=null where topic_id=any(ids);
  return null;
end $$;
create trigger invalidate_review_pool before update or delete on sp_quiz.generation_topics
  for each row execute function sp_quiz.invalidate_review_pool();
create trigger invalidate_review_pool before insert or update or delete on sp_quiz.choice_distractors
  for each row execute function sp_quiz.invalidate_review_pool();

revoke all on function sp_quiz.claim_pool_slot(),sp_quiz.deal_reviewed_variant(),sp_quiz.invalidate_review_pool(),
  sp_quiz.sp_quiz_claim_for_review(),sp_quiz.sp_quiz_publish_reviewed_choices(uuid,uuid,text,text[],text),
  sp_quiz.sp_quiz_generation_finish(uuid,uuid,text,boolean) from public,anon,authenticated,service_role;
revoke all on function public.sp_quiz_claim_for_review(),public.sp_quiz_publish_reviewed_choices(uuid,uuid,text,text[],text),
  public.sp_quiz_generation_finish(uuid,uuid,text,boolean) from public,anon,authenticated;
grant execute on function public.sp_quiz_claim_for_review(),public.sp_quiz_publish_reviewed_choices(uuid,uuid,text,text[],text),
  public.sp_quiz_generation_finish(uuid,uuid,text,boolean) to service_role;
notify pgrst,'reload schema';
commit;

-- Status only. Run this SELECT again to watch the first fill.
select team_id, count(*) filter (where ready_at is not null) as ready,
       count(*) filter (where token is not null and available_at>clock_timestamp()) as generating,
       count(*) as capacity
from sp_quiz.review_pool
group by team_id order by team_id;
