begin;
set local lock_timeout = '5s';

create or replace function sp_quiz.deal_reviewed_variant() returns trigger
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
        where a.user_id=new.user_id and a.football and a.kick_prompt is not null
          and regexp_replace(lower(a.kick_prompt),'[^[:alnum:]]','','g')
              =regexp_replace(lower(s.question),'[^[:alnum:]]','','g'))
    -- Exclude repeats of the displayed question. A familiar source template
    -- ranks behind every unseen one but may supply a new reviewed wording.
    order by exists (
        select 1 from sp_quiz.attempts h
        where h.user_id=new.user_id and h.football and h.kick_prompt is not null
          and h.generation_topic=s.topic_id
          and regexp_replace(lower(h.claimed_rules->>'wording'),'[^[:alnum:]]','','g')
              =regexp_replace(lower(s.rules->>'wording'),'[^[:alnum:]]','','g')
      ), (s.topic_id is not distinct from last_topic), s.ready_at, s.slot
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

commit;
