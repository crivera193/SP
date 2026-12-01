begin;

alter table sp_quiz.locations
  drop constraint locations_animation_check,
  add constraint locations_animation_check check (
    animation in ('horse', 'plant', 'cats', 'duck', 'butterfly', 'stained-glass')
  );

insert into sp_quiz.locations (
  id, name, description, latitude, longitude, animation, question_id,
  entry_meters, exit_meters, repeat_after_seconds, tie_policy, max_hp, hp
)
select 'stained-glass', 'Shattering Stained Glass', 'Stained glass campus quiz stop.',
       26.306537, -98.171532, 'stained-glass', duck.question_id,
       duck.entry_meters, duck.exit_meters, duck.repeat_after_seconds,
       duck.tie_policy, duck.max_hp, duck.max_hp
from sp_quiz.locations as duck
where duck.id = 'eieab'
on conflict (id) do nothing;

do $$
begin
  if not exists (select from sp_quiz.locations where id = 'stained-glass') then
    raise exception 'Missing EIEAB duck stop';
  end if;
end $$;

commit;
