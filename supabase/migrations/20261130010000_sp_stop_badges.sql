begin;

alter table sp_quiz.player_profiles add column major text not null default '' check(length(major)<=64),
  add column public_number bigint generated always as identity unique;
alter table sp_quiz.locations add column capture_attempt uuid references sp_quiz.attempts(id);
create table sp_quiz.stop_badges(
  player uuid not null references sp_quiz.player_profiles(id), stop text not null references sp_quiz.locations(id),
  first_capture uuid not null unique references sp_quiz.attempts(id), primary key(player,stop)
);
alter table sp_quiz.stop_badges enable row level security;
revoke all on sp_quiz.stop_badges from public,anon,authenticated;

insert into sp_quiz.player_profiles(id)
select distinct user_id from sp_quiz.attempts where captured and status='answered' on conflict do nothing;
insert into sp_quiz.stop_badges(player,stop,first_capture)
select distinct on(user_id,location_id) user_id,location_id,id from sp_quiz.attempts
where captured and status='answered' order by user_id,location_id,answered_at,id;
update sp_quiz.locations l set capture_attempt=a.id from
(select distinct on(location_id) location_id,team_id,id from sp_quiz.attempts where captured and status='answered'
 order by location_id,answered_at desc,id desc) a where a.location_id=l.id and l.owner_team_id=a.team_id;

create function sp_quiz.award_stop_badge() returns trigger language plpgsql set search_path='' as $$
begin
  insert into sp_quiz.player_profiles(id) values(new.user_id) on conflict do nothing;
  insert into sp_quiz.stop_badges values(new.user_id,new.location_id,new.id) on conflict(player,stop) do nothing;
  update sp_quiz.locations set capture_attempt=new.id where id=new.location_id;
  return new;
end $$;
create trigger award_stop_badge after update of captured on sp_quiz.attempts for each row
when (new.captured and new.status='answered' and old.captured is distinct from true) execute function sp_quiz.award_stop_badge();
create function sp_quiz.clear_stale_credit() returns trigger language plpgsql set search_path='' as $$
begin
  if not exists(select 1 from sp_quiz.attempts a where a.id=new.capture_attempt and a.team_id=new.owner_team_id) then
    new.capture_attempt:=null;
  end if;
  return new;
end $$;
create trigger clear_stale_credit before update of owner_team_id on sp_quiz.locations for each row
when (old.owner_team_id is distinct from new.owner_team_id) execute function sp_quiz.clear_stale_credit();

create function sp_quiz.badge_list(actor uuid) returns jsonb language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'name',l.name,'animation',l.animation) order by a.answered_at,l.id),'[]'::jsonb)
 from sp_quiz.stop_badges b join sp_quiz.locations l on l.id=b.stop join sp_quiz.attempts a on a.id=b.first_capture where b.player=actor;
$$;
alter function sp_quiz.location_payload(text) rename to before_badge_location;
create function sp_quiz.location_payload(lid text) returns jsonb language sql stable set search_path='' as $$
 select sp_quiz.before_badge_location(l.id)||jsonb_build_object('capturer_number',p.public_number,
 'capturer_handle',coalesce(p.username,'trainer-'||p.public_number))
 from sp_quiz.locations l left join sp_quiz.attempts a on a.id=l.capture_attempt and a.team_id=l.owner_team_id
 left join sp_quiz.player_profiles p on p.id=a.user_id where l.id=lid;
$$;
alter function sp_quiz.attempt_payload(uuid) rename to before_badge_attempt;
create function sp_quiz.attempt_payload(aid uuid) returns jsonb language sql volatile set search_path='' as $$
 select sp_quiz.before_badge_attempt(aid)||jsonb_build_object('badge_earned',exists(select 1 from sp_quiz.stop_badges where first_capture=aid));
$$;
alter function public.sp_trainer_read() set schema sp_quiz;
revoke all on function sp_quiz.sp_trainer_read() from public,anon,authenticated;
create function public.sp_trainer_read() returns jsonb language sql security definer set search_path='' as $$
 select sp_quiz.sp_trainer_read()||jsonb_build_object('stop_badges',sp_quiz.badge_list(auth.uid()));
$$;
create function public.sp_trainer_save_major(trainer_username text,trainer_name text,trainer_bio text,trainer_avatar text,expected_revision bigint,trainer_major text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=sp_teams.require_player(); result jsonb;
begin
 if trainer_major is null or length(btrim(trainer_major))>64 or trainer_major ~ '[[:cntrl:]]' then raise exception 'Use up to 64 characters for your major.' using errcode='22023'; end if;
 result:=public.sp_trainer_save(trainer_username,trainer_name,trainer_bio,trainer_avatar,expected_revision);
 update sp_quiz.player_profiles set major=btrim(trainer_major) where id=actor;
 return result||jsonb_build_object('major',btrim(trainer_major));
end $$;
create function public.sp_trainer_card(profile_number bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 perform sp_teams.require_player();
 select jsonb_build_object('username',coalesce(p.username,'trainer-'||p.public_number),'major',p.major,'team',to_jsonb(t),
 'level',(select max(level) from sp_quiz.progression_levels where min_xp<=coalesce(g.xp,0)), 'badges',sp_quiz.badge_list(p.id))
 into result from sp_quiz.player_profiles p join sp_teams.memberships m on m.user_id=p.id join sp_teams.catalog t on t.id=m.team_id
 left join sp_quiz.player_progress g on g.user_id=p.id where p.public_number=profile_number;
 if result is null then raise exception 'Trainer unavailable.' using errcode='PT404'; end if;
 return result;
end $$;
revoke all on function sp_quiz.award_stop_badge(),sp_quiz.clear_stale_credit(),sp_quiz.badge_list(uuid),sp_quiz.location_payload(text),sp_quiz.attempt_payload(uuid) from public,anon,authenticated;
revoke all on function public.sp_trainer_read(),public.sp_trainer_card(bigint),public.sp_trainer_save_major(text,text,text,text,bigint,text) from public,anon;
grant execute on function public.sp_trainer_read(),public.sp_trainer_card(bigint),public.sp_trainer_save_major(text,text,text,text,bigint,text) to authenticated;
notify pgrst,'reload schema';
commit;
