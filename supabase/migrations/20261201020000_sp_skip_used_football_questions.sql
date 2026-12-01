begin;

-- Keep the production worker protocol and the legacy team's weighted topic picker.
create or replace function public.sp_quiz_generation_claim() returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  job jsonb;
  attempt sp_quiz.attempts;
  topic sp_quiz.generation_topics;
  rules jsonb;
  blank_key text;
  probe integer;
begin
  loop
    job := sp_quiz.generation_claim_before_football();
    if job is null then return null; end if;
    select * into strict attempt from sp_quiz.attempts where id=(job->>'id')::uuid;
    if not attempt.football then return job; end if;

    rules := job#>'{topic,rules}';
    if rules is null or rules->>'form'='binary' then
      update sp_quiz.attempts set claimed_rules=rules where id=attempt.id;
      return job;
    end if;
    select * into strict topic from sp_quiz.generation_topics where id=attempt.generation_topic;

    -- Fixed facts have one blank regardless of the truth value. Exercises can
    -- reuse the topic with fresh inputs. Stable probes also survive lease recovery.
    for probe in 0..(case when topic.rules->>'form'='exercise' then 63 else 0 end) loop
      if probe>0 then
        rules := sp_quiz.exercise_rules(topic.rules,md5(attempt.id::text||':'||probe::text)::uuid);
      end if;
      blank_key := regexp_replace(lower(replace(rules->>'wording','{value}','____')),'[^[:alnum:]]','','g');
      if not exists (
        select 1 from sp_quiz.attempts past
        where past.user_id=attempt.user_id and past.football and past.kick_prompt is not null
          and (regexp_replace(lower(past.kick_prompt),'[^[:alnum:]]','','g')=blank_key or
            (past.generation_topic=topic.id and
             regexp_replace(lower(replace(past.claimed_rules->>'wording','{value}','____')),'[^[:alnum:]]','','g')=blank_key))
      ) then
        update sp_quiz.attempts set claimed_rules=rules where id=attempt.id;
        return jsonb_set(job,'{topic,rules}',rules);
      end if;
    end loop;

    -- The row stays locked until commit. Each iteration eliminates a topic;
    -- an exhausted catalog follows the worker's existing no-topic finish path.
    update sp_quiz.attempts set generation_rejected_topics=array_append(generation_rejected_topics,topic.id),
      worker_token=null, worker_deadline=null, claimed_rules=null where id=attempt.id;
  end loop;
end $$;

commit;
