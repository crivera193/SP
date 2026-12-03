begin;

-- Keep a new install private. Hosted projects can already have http in extensions.
create extension if not exists http with schema sp_quiz;

create function sp_quiz.username_allowed(candidate text)
returns boolean language plpgsql security definer
set search_path = pg_catalog, sp_quiz, extensions
as $$
declare
  status_code integer;
  verdict jsonb;
begin
  if candidate is null or candidate !~ '^[a-z][a-z0-9_]{2,19}$' then
    return false;
  end if;

  begin
    select r.status, r.content::jsonb into status_code, verdict
    from http_post(
      'https://bsvcnndqvjizxgnxhxkd.supabase.co/functions/v1/username-filter',
      candidate, 'text/plain'
    ) as r;
    if status_code is distinct from 200 or jsonb_typeof(verdict) is distinct from 'boolean' then
      raise exception 'Invalid moderation response';
    end if;
  exception when others then
    raise exception 'Unable to check this username. Please try again.' using errcode = 'PT503';
  end;
  return verdict = 'true'::jsonb;
end;
$$;
revoke all on function sp_quiz.username_allowed(text) from public, anon, authenticated;

-- Verify the deployed matcher before activating a write gate on a live table.
do $$
begin
  if not sp_quiz.username_allowed('vaquero7') or sp_quiz.username_allowed('sh1t')
     or sp_quiz.username_allowed('vaquero_mierda') then
    raise exception 'SP username filter failed its deployment check';
  end if;
end;
$$;

create function sp_quiz.check_new_username()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.username is null then return new; end if;
  if tg_op = 'UPDATE' and new.username is not distinct from old.username then return new; end if;
  if not sp_quiz.username_allowed(new.username) then
    raise exception 'Please choose a different username.' using errcode = 'PT422';
  end if;
  return new;
end;
$$;
revoke all on function sp_quiz.check_new_username() from public, anon, authenticated;

create trigger sp_check_new_username before insert or update of username on sp_quiz.player_profiles
for each row execute function sp_quiz.check_new_username();

create or replace function public.sp_signup_username_available(candidate text)
returns boolean language sql volatile security definer set search_path = '' as $$
  select sp_quiz.username_allowed(candidate)
    and not exists (select 1 from sp_quiz.player_profiles where username = candidate);
$$;
commit;
