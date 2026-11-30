begin;

create table sp_quiz.duck_stickers (
  id text primary key, name text not null, animation text not null unique
);
insert into sp_quiz.duck_stickers values
  ('christmas','Christmas Hat Duck','duck-christmas'),
  ('hearts','Hearts Duck','duck-hearts'),
  ('angry','Angry Duck','duck-angry'),
  ('happy','Happy Duck','duck-happy'),
  ('shiny','Shiny Duck','duck-shiny');

create table sp_quiz.capture_stickers (
  attempt_id uuid primary key references sp_quiz.attempts(id),
  sticker_id text not null references sp_quiz.duck_stickers(id)
);
alter table sp_quiz.duck_stickers enable row level security;
alter table sp_quiz.capture_stickers enable row level security;
revoke all on sp_quiz.duck_stickers, sp_quiz.capture_stickers from public, anon, authenticated;

create function sp_quiz.assign_duck_sticker(capture_id uuid, player uuid)
returns void language plpgsql set search_path='' as $$
begin
  -- Serialize this player's draws across stops, including a concurrent recapture.
  perform pg_advisory_xact_lock(hashtextextended(player::text,7252));
  insert into sp_quiz.capture_stickers(attempt_id,sticker_id)
  select capture_id, d.id from sp_quiz.duck_stickers d
  order by exists (
    select 1 from sp_quiz.capture_stickers c join sp_quiz.attempts a on a.id=c.attempt_id
    where a.user_id=player and c.sticker_id=d.id
  ), random()
  limit 1 on conflict (attempt_id) do nothing;
end $$;

create function sp_quiz.on_sticker_capture() returns trigger language plpgsql set search_path='' as $$
begin
  perform sp_quiz.assign_duck_sticker(new.id,new.user_id);
  return new;
end $$;
create trigger award_duck_sticker after update of captured on sp_quiz.attempts for each row
when (new.captured and new.status='answered' and old.captured is distinct from true)
execute function sp_quiz.on_sticker_capture();

-- Give previous winning kicks the same permanent reward as new captures.
do $$
declare win record;
begin
  for win in select id,user_id from sp_quiz.attempts where captured and status='answered'
    order by user_id,answered_at,id
  loop
    perform sp_quiz.assign_duck_sticker(win.id,win.user_id);
  end loop;
end $$;

create function sp_quiz.sticker_list(player uuid) returns jsonb language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(s) order by s.name),'[]'::jsonb)
  from (select d.id,d.name,d.animation,count(*) as quantity from sp_quiz.capture_stickers c
    join sp_quiz.attempts a on a.id=c.attempt_id join sp_quiz.duck_stickers d on d.id=c.sticker_id
    where a.user_id=player group by d.id) s;
$$;

alter function sp_quiz.attempt_payload(uuid) rename to before_sticker_attempt;
create function sp_quiz.attempt_payload(aid uuid) returns jsonb language sql volatile set search_path='' as $$
  select sp_quiz.before_sticker_attempt(aid) || jsonb_build_object('duck_sticker',(
    select to_jsonb(d) from sp_quiz.capture_stickers c join sp_quiz.duck_stickers d on d.id=c.sticker_id
    where c.attempt_id=aid));
$$;

create or replace function public.sp_trainer_read() returns jsonb language sql security definer set search_path='' as $$
  select sp_quiz.sp_trainer_read() || jsonb_build_object('stop_badges',sp_quiz.badge_list(auth.uid()),
    'duck_stickers',sp_quiz.sticker_list(auth.uid()));
$$;

alter function public.sp_trainer_card(bigint) set schema sp_quiz;
revoke all on function sp_quiz.sp_trainer_card(bigint) from public,anon,authenticated;
create function public.sp_trainer_card(profile_number bigint) returns jsonb language sql stable security definer set search_path='' as $$
  select sp_quiz.sp_trainer_card(profile_number) || jsonb_build_object('duck_stickers',
    sp_quiz.sticker_list((select id from sp_quiz.player_profiles where public_number=profile_number)));
$$;

revoke all on function sp_quiz.assign_duck_sticker(uuid,uuid),sp_quiz.on_sticker_capture(),
  sp_quiz.sticker_list(uuid),sp_quiz.attempt_payload(uuid) from public,anon,authenticated;
revoke all on function public.sp_trainer_card(bigint) from public,anon;
grant execute on function public.sp_trainer_card(bigint) to authenticated;
notify pgrst,'reload schema';
commit;
