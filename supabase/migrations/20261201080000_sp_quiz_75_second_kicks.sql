begin;

alter table sp_quiz.progression_settings
  alter column shot_seconds set default 75;

update sp_quiz.progression_settings
set shot_seconds = 75
where id and shot_seconds <> 75;

commit;

select shot_seconds as seconds_per_kick
from sp_quiz.progression_settings
where id;
