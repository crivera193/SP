begin;

insert into sp_quiz.duck_stickers (id, name, animation)
select art.prefix || '-' || style.id, style.label || ' ' || art.name,
       art.prefix || '-' || style.id
from (values
  ('horse','Stallion'), ('plant','Monstera'), ('butterfly','Floral Butterfly'),
  ('cats','Kitty Island Cats')
) as art(prefix,name)
cross join (values
  ('christmas','Christmas Hat'), ('hearts','Hearts'), ('angry','Angry'),
  ('happy','Happy'), ('shiny','Shiny')
) as style(id,label)
on conflict (id) do nothing;

create or replace function sp_quiz.assign_duck_sticker(capture_id uuid, player uuid)
returns void language plpgsql set search_path='' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(player::text,7252));
  insert into sp_quiz.capture_stickers(attempt_id,sticker_id)
  select capture_id, d.id
    from sp_quiz.attempts win
    join sp_quiz.locations l on l.id = win.location_id
    join sp_quiz.duck_stickers d on split_part(d.animation,'-',1) =
      case l.animation when 'stained-glass' then 'dragon'
                       else l.animation end
   where win.id = capture_id and win.user_id = player
   order by exists (
     select 1 from sp_quiz.capture_stickers c
       join sp_quiz.attempts a on a.id = c.attempt_id
      where a.user_id = player and c.sticker_id = d.id
   ), random()
   limit 1 on conflict (attempt_id) do nothing;
end $$;

commit;

select split_part(animation,'-',1) as badge_family, count(*) as variants
from sp_quiz.duck_stickers group by 1 order by 1;
