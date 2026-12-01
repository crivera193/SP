do $$
declare
  butterfly_id text;
  anchor constant jsonb := '[{"longitude":0,"latitude":0}]';
begin
  begin
    select id into strict butterfly_id from sp_quiz.locations
    where animation = 'butterfly' for update;
  exception
    when too_many_rows then
      raise exception 'Multiple butterfly stops exist. Select the intended stop before moving it.';
    when no_data_found then
      -- Fresh installations may have no butterfly in their catalog yet.
      insert into sp_quiz.locations (
        id, name, description, latitude, longitude, animation, question_id,
        entry_meters, exit_meters, repeat_after_seconds, tie_policy, max_hp, hp
      )
      select 'floral-butterfly', 'Floral Butterfly', 'Floral butterfly campus quiz stop.',
             26.309677, -98.174455, 'butterfly', question_id,
             entry_meters, exit_meters, repeat_after_seconds, tie_policy, max_hp, max_hp
      from sp_quiz.locations where id = 'monstera'
      returning id into strict butterfly_id;
  end;

  update sp_quiz.locations
     set latitude = 26.309677, longitude = -98.174455, art_offsets = anchor
   where id = butterfly_id
     and (latitude, longitude, art_offsets) is distinct from (26.309677, -98.174455, anchor);
end $$;

select id, name, latitude, longitude from sp_quiz.locations where animation = 'butterfly';
