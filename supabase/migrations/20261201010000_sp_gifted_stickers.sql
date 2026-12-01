begin;

create table sp_quiz.gifted_stickers (
  player uuid not null references sp_quiz.player_profiles(id),
  sticker_id text not null references sp_quiz.duck_stickers(id),
  primary key (player, sticker_id)
);
alter table sp_quiz.gifted_stickers enable row level security;
revoke all on sp_quiz.gifted_stickers from public, anon, authenticated;

create view sp_quiz.owned_duck_stickers as
  select a.user_id as player, c.sticker_id
  from sp_quiz.capture_stickers c join sp_quiz.attempts a on a.id=c.attempt_id
  union all
  select g.player, g.sticker_id from sp_quiz.gifted_stickers g;
revoke all on sp_quiz.owned_duck_stickers from public, anon, authenticated;

create or replace function sp_quiz.sticker_list(player uuid) returns jsonb
language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(s) order by s.name),'[]'::jsonb)
  from (select d.id, d.name, d.animation, count(*) as quantity
    from sp_quiz.owned_duck_stickers o join sp_quiz.duck_stickers d on d.id=o.sticker_id
    where o.player=$1 group by d.id) s;
$$;

create or replace function sp_quiz.assign_duck_sticker(capture_id uuid, player uuid)
returns void language plpgsql set search_path='' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(player::text,7252));
  insert into sp_quiz.capture_stickers(attempt_id,sticker_id)
  select capture_id, d.id from sp_quiz.duck_stickers d
  order by exists (select 1 from sp_quiz.owned_duck_stickers o where o.player=$2 and o.sticker_id=d.id), random()
  limit 1 on conflict (attempt_id) do nothing;
end $$;
commit;
