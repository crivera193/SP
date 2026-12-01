begin;

create or replace function public.sp_signup_username_available(candidate text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(candidate ~ '^[a-z][a-z0-9_]{2,19}$', false)
     and not exists (select 1 from sp_quiz.player_profiles where username = candidate);
$$;
revoke all on function public.sp_signup_username_available(text) from public;
grant execute on function public.sp_signup_username_available(text) to anon, authenticated;

create or replace function sp_quiz.set_signup_username()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into sp_quiz.player_profiles(id, username)
  values (new.id, lower(btrim(new.raw_user_meta_data->>'trainer_username')));
  return new;
end;
$$;
revoke all on function sp_quiz.set_signup_username() from public, anon, authenticated;
drop trigger if exists sp_set_signup_username on auth.users;
create trigger sp_set_signup_username after insert on auth.users
for each row when (new.raw_user_meta_data->>'trainer_username' is not null)
execute function sp_quiz.set_signup_username();

notify pgrst, 'reload schema';
commit;
