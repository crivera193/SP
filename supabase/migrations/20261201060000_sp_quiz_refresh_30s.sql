begin;

alter table sp_quiz.locations alter column repeat_after_seconds set default 30;
update sp_quiz.locations set repeat_after_seconds = 30 where repeat_after_seconds <> 30;

-- Bring in-progress rounds and outstanding waits onto the same schedule.
update sp_quiz.attempts
set rest_seconds = 30,
    locked_until = case when locked_until is not null
                        then least(locked_until, answered_at + interval '30 seconds') end
where football and rest_seconds is distinct from 30
  and (status in ('generating', 'active', 'generation_failed')
       or locked_until > now()
       or (status = 'answered' and question_number < round_size
           and answered_at + make_interval(secs => rest_seconds) > now()));

commit;
