begin;

insert into sp_quiz.duck_stickers (id, name, animation) values
  ('dragon-christmas','Christmas Hat Shattered Dragon','dragon-christmas'),
  ('dragon-hearts','Hearts Shattered Dragon','dragon-hearts'),
  ('dragon-angry','Angry Shattered Dragon','dragon-angry'),
  ('dragon-happy','Happy Shattered Dragon','dragon-happy'),
  ('dragon-shiny','Shiny Shattered Dragon','dragon-shiny')
on conflict (id) do nothing;

create or replace function sp_quiz.assign_duck_sticker(capture_id uuid, player uuid)
returns void language plpgsql set search_path='' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(player::text,7252));
  insert into sp_quiz.capture_stickers(attempt_id,sticker_id)
  select capture_id, d.id
    from sp_quiz.attempts win
    join sp_quiz.duck_stickers d
      on (d.animation like 'dragon-%') = (win.location_id = 'stained-glass')
   where win.id = capture_id and win.user_id = player
   order by exists (
     select 1 from sp_quiz.capture_stickers c
       join sp_quiz.attempts a on a.id = c.attempt_id
      where a.user_id = player and c.sticker_id = d.id
   ), random()
   limit 1 on conflict (attempt_id) do nothing;
end $$;

commit;
