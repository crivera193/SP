-- SP football progression. Private tables are accessible through account-scoped RPCs.
begin;
create policy sp_trainer_player_notifications on realtime.messages for select to authenticated
using (extension='broadcast' and (select realtime.topic())='sp-trainer:'||(select auth.uid())::text);
create table sp_quiz.trainer_avatars (
 id text primary key,label text not null,
 design text not null check(design in ('cat','fox','owl','robot','cactus','cowboy')),
 background text not null check(background ~ '^#[0-9A-Fa-f]{6}$'),
 accent text not null check(accent ~ '^#[0-9A-Fa-f]{6}$'),
 enabled boolean not null default true,sort_order integer not null default 0
);
insert into sp_quiz.trainer_avatars(id,label,design,background,accent,sort_order) values
 ('cowboy','Cowboy','cowboy','#DDEBDD','#9A572F',1),
 ('cat','Cat','cat','#F9E4CC','#D6A05C',2),
 ('fox','Fox','fox','#E2EDF8','#E9893D',3),
 ('owl','Owl','owl','#EDE3F6','#9270B3',4),
 ('robot','Robot','robot','#E0F0F0','#50989B',5),
 ('cactus','Cactus','cactus','#FAE8D4','#4D9569',6);
create table sp_quiz.progression_settings (
 id boolean primary key default true check(id),
 correct_xp integer not null check(correct_xp between 0 and 10000),
 capture_xp integer not null check(capture_xp between 0 and 10000)
);
insert into sp_quiz.progression_settings values(true,25,100);
create table sp_quiz.progression_levels (
 level integer primary key check(level>0), min_xp bigint unique not null check(min_xp>=0)
);
insert into sp_quiz.progression_levels select n,100::bigint*(n-1)*(n-1) from generate_series(1,20) n;
create table sp_quiz.progression_ranks (
 id text primary key,name text not null,min_level integer unique not null check(min_level>0)
);
insert into sp_quiz.progression_ranks values ('newcomer','Newcomer',1),('scout','Campus Scout',3),
 ('trailblazer','Trailblazer',5),('guardian','Campus Guardian',10),('legend','Campus Legend',20);
create table sp_quiz.progression_achievements (
 id text primary key,title text not null,description text not null,
 kind text not null check(kind in ('badge','achievement')),
 metric text not null check(metric in ('correct_kicks','captures','completed_attacks','xp')),
 target bigint not null check(target>0), emblem text not null default '★',enabled boolean not null default true,
 sort_order integer not null default 0
);
insert into sp_quiz.progression_achievements(id,title,description,kind,metric,target,emblem,sort_order) values
 ('first-kick','First on Target','Land your first correct kick.','achievement','correct_kicks',1,'◎',1),
 ('ten-correct','Sharp Shooter','Land 10 correct kicks.','badge','correct_kicks',10,'🎯',2),
 ('hundred-correct','Knowledge Keeper','Land 100 correct kicks.','badge','correct_kicks',100,'📚',3),
 ('first-capture','Flag Bearer','Take the lead at a location for your team.','achievement','captures',1,'⚑',6),
 ('ten-captures','Campus Champion','Capture 10 points for your team.','badge','captures',10,'🏆',7),
 ('ten-attacks','Committed Explorer','Finish 10 football quizzes.','achievement','completed_attacks',10,'◇',8);
create table sp_quiz.player_progress (
 user_id uuid primary key references auth.users(id),xp bigint not null default 0 check(xp>=0),
 correct_kicks bigint not null default 0,captures bigint not null default 0,
 completed_attacks bigint not null default 0,
 revision bigint not null default 0
);
create table sp_quiz.player_achievements (
 user_id uuid not null references auth.users(id),achievement_id text not null references sp_quiz.progression_achievements(id),
 earned_at timestamptz not null default clock_timestamp(),primary key(user_id,achievement_id)
);

create table sp_quiz.player_profiles (
 id uuid primary key references auth.users(id), username text unique check(username ~ '^[a-z][a-z0-9_]{2,19}$'),
 display_name text not null default '',bio text not null default '',
 avatar_id text not null default 'cowboy' references sp_quiz.trainer_avatars(id),
 revision bigint not null default 0,updated_at timestamptz not null default now()
);
create function sp_quiz.evaluate_trainer_achievements(actor uuid) returns void
 language sql security definer set search_path='' as $$
 insert into sp_quiz.player_achievements(user_id,achievement_id)
 select actor,a.id from sp_quiz.progression_achievements a join sp_quiz.player_progress p on p.user_id=actor
 where a.enabled and coalesce((to_jsonb(p)->>a.metric)::bigint,0)>=a.target
 on conflict(user_id,achievement_id) do nothing;
$$;
revoke all on function sp_quiz.evaluate_trainer_achievements(uuid) from public,anon,authenticated;
create or replace function public.sp_trainer_save(trainer_username text,trainer_name text,trainer_bio text,trainer_avatar text,expected_revision bigint)
 returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=sp_teams.require_player();p sp_quiz.player_profiles;clean text:=lower(btrim(trainer_username));
begin

 if clean is null or clean !~ '^[a-z][a-z0-9_]{2,19}$' or trainer_name is null or trainer_bio is null
 or length(btrim(trainer_name))>32 or length(btrim(trainer_bio))>200 then
 raise exception 'Use a 3–20 character username starting with a letter; name max 32 and bio max 200 characters.' using errcode='22023';end if;
 if trainer_avatar is null or not exists(select 1 from sp_quiz.trainer_avatars where id=trainer_avatar and enabled) then
 raise exception 'Choose an available preset avatar.' using errcode='22023';end if;
 update sp_quiz.player_profiles set username=clean,display_name=btrim(trainer_name),bio=btrim(trainer_bio),avatar_id=trainer_avatar,
 revision=revision+1,updated_at=clock_timestamp() where id=actor and revision=expected_revision returning * into p;
 if p.id is null then raise exception 'Your profile changed on another session. Refresh before saving.' using errcode='PT409';end if;
 perform realtime.send('{}','trainer-changed','sp-trainer:'||actor::text,true);
 return to_jsonb(p);
exception when unique_violation then raise exception 'That username is already taken.' using errcode='PT409';
end;$$;
revoke all on function public.sp_trainer_save(text,text,text,text,bigint) from public,anon,authenticated;
grant execute on function public.sp_trainer_save(text,text,text,text,bigint) to authenticated;

create or replace function public.sp_trainer_read() returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=sp_teams.require_player();result jsonb;
begin

 perform pg_advisory_xact_lock(hashtextextended(actor::text,7241));
 insert into sp_quiz.player_profiles(id) values(actor) on conflict do nothing;
 insert into sp_quiz.player_progress(user_id) values(actor) on conflict do nothing;
 perform sp_quiz.evaluate_trainer_achievements(actor);
 select jsonb_build_object('profile',to_jsonb(p),'progress',to_jsonb(g)||jsonb_build_object('friend_level',(sp_contacts.progress_payload(actor)->>'level')::int),
 'avatars',(select coalesce(jsonb_agg(to_jsonb(v) order by v.sort_order,v.id),'[]'::jsonb) from sp_quiz.trainer_avatars v where v.enabled or v.id=p.avatar_id),
 'levels',(select coalesce(jsonb_agg(to_jsonb(l) order by l.min_xp),'[]'::jsonb) from sp_quiz.progression_levels l),
 'ranks',(select coalesce(jsonb_agg(to_jsonb(r) order by r.min_level),'[]'::jsonb) from sp_quiz.progression_ranks r),
 'settings',(select to_jsonb(s) from sp_quiz.progression_settings s where id),
 'achievements',(select coalesce(jsonb_agg(to_jsonb(a)||jsonb_build_object('earned_at',e.earned_at,'value',coalesce((to_jsonb(g)->>a.metric)::bigint,0)) order by a.sort_order,a.id),'[]'::jsonb)
 from sp_quiz.progression_achievements a left join sp_quiz.player_achievements e on e.user_id=actor and e.achievement_id=a.id where a.enabled))
 into result from sp_quiz.player_profiles p join sp_quiz.player_progress g on g.user_id=p.id where p.id=actor;
 return result;
end;$$;
revoke all on function public.sp_trainer_read() from public,anon,authenticated;
grant execute on function public.sp_trainer_read() to authenticated;

alter table sp_quiz.progression_settings
 add column weather_max_level integer not null default 20 check(weather_max_level between 2 and 100),
 add column max_crosswind double precision not null default 11 check(max_crosswind between 0 and 14),
 add column max_wet_mass_fraction double precision not null default 0.12 check(max_wet_mass_fraction between 0 and 0.15);
alter table sp_quiz.attempts
 add column football boolean not null default false,
 add column kick_level integer, add column wind double precision, add column wet double precision,
 add column xp_rules jsonb, add column kick_prompt text, add column choices text[],
 add column correct_goal integer, add column hit_goal integer, add column kick_dx integer, add column kick_dy integer,
 add column xp_gain integer, add column captured boolean, add column claimed_rules jsonb;
create unique index quiz_distinct_football_prompt_per_player
 on sp_quiz.attempts(user_id,(regexp_replace(lower(kick_prompt),'[^[:alnum:]]','','g')))
 where football and kick_prompt is not null;
create function sp_quiz.training_level(player uuid) returns integer language sql stable set search_path='' as $$
 select greatest((sp_contacts.progress_payload(player)->>'level')::integer,
  (select max(level) from sp_quiz.progression_levels where min_xp<=coalesce(
   (select xp from sp_quiz.player_progress where user_id=player),0)));
$$;
create function sp_quiz.prepare_kick() returns trigger language plpgsql set search_path='' as $$
declare cfg sp_quiz.progression_settings; difficulty double precision;
begin
 new.football:=coalesce(nullif(current_setting('request.headers',true),'')::jsonb->>'x-sp-football'='v1',false);
 if not new.football then return new; end if;
 if new.status<>'generating' then raise exception 'Football question generation is unavailable.' using errcode='55000'; end if;
 select * into strict cfg from sp_quiz.progression_settings where id;
 new.kick_level:=sp_quiz.training_level(new.user_id);
 difficulty:=least(1.0,(new.kick_level-1.0)/(cfg.weather_max_level-1));
 new.wind:=round(((case when random()<0.5 then -1 else 1 end)*cfg.max_crosswind*difficulty*(0.55+random()*0.45))::numeric,2);
 new.wet:=round((cfg.max_wet_mass_fraction*difficulty*random())::numeric,3);
 new.xp_rules:=jsonb_build_object('correct',cfg.correct_xp,'capture',cfg.capture_xp);
 return new;
end $$;
create trigger prepare_kick before insert on sp_quiz.attempts for each row execute function sp_quiz.prepare_kick();
-- Keep using SP's running Ollama worker. Store the exact vetted material it
-- claimed, including resolved inputs for parameterized course exercises.
alter function public.sp_quiz_generation_claim() rename to generation_claim_before_football;
alter function public.generation_claim_before_football() set schema sp_quiz;
create function public.sp_quiz_generation_claim() returns jsonb
language plpgsql security definer set search_path='' as $$
declare job jsonb;
begin
 job:=sp_quiz.generation_claim_before_football();
 if job is not null then
  update sp_quiz.attempts set claimed_rules=job#>'{topic,rules}'
   where id=(job->>'id')::uuid and football;
 end if;
 return job;
end $$;
revoke all on function public.sp_quiz_generation_claim() from public,anon,authenticated;
grant execute on function public.sp_quiz_generation_claim() to service_role;

create table sp_quiz.choice_distractors(topic_id text primary key, extra text[] not null check(cardinality(extra)=2));
insert into sp_quiz.choice_distractors values
 ('math-stargate',array['weather balloons','migrating birds']),
 ('science-ridley',array['mobile observatory','flight simulator']),
 ('science-simman',array['surgical microscope','prosthetic limb']),
 ('science-enzymes',array['double','leave unchanged']),
 ('art-treble-clef',array['A','B']),
 ('science-whale-jaw',array['gray whale','humpback whale']),
 ('science-oyster-hatchery',array['shrimp','sea urchins']),
 ('science-beach-watch',array['wind speed','tide height']),
 ('science-antigravity-treadmill',array['Harlingen','McAllen']),
 ('science-artery-direction',array['only within','in circles around']),
 ('math-seer-pulsars',array['groundwater levels','tectonic plates']),
 ('math-semiconductor-lab',array['bridge foundations','fuel injectors']),
 ('math-asce-canoe',array['Solar Decathlon','RoboCup']),
 ('science-nurse-anne',array['genotype','bone density']),
 ('science-krishnan-simulation',array['a spacecraft landing','a river flood']),
 ('science-turtle-network',array['sea lions','dolphins']),
 ('science-agroecology-garden',array['Accountancy','Social Work']),
 ('science-osmosis-cell',array['keep its original volume','divide immediately']),
 ('science-diaphragm',array['stops moving','moves upward']),
 ('science-alveoli-oxygen',array['osmosis','endocytosis']),
 ('art-mariachi-opera',array['Dallas Opera','Seattle Opera']),
 ('art-folklorico-symphony',array['Houston Symphony','Dallas Symphony']),
 ('art-senior-studio-exhibit',array['recital','audition']),
 ('art-gallery-campuses',array['Weslaco','Mission']),
 ('art-relief-print',array['lithographic','screen-printing']),
 ('art-carving-stone',array['casting','assemblage']),
 ('art-one-point',array['three vanishing points','four vanishing points']);
create function sp_quiz.build_choices() returns trigger language plpgsql set search_path='' as $$
declare rules jsonb:=new.claimed_rules; correct_text text; proposed text; options text[];
 bits text; number integer; more text[]; escaped text;
begin
 if not new.football or old.status<>'generating' or new.status<>'active' then return new; end if;
 if rules->>'form'='binary' then
  bits:=substring(new.prompt from '\m[01]{5,8}\M');
  if bits is null then raise exception 'Missing binary input'; end if;
  number:=0;
  for i in 1..length(bits) loop number:=2*number+substr(bits,i,1)::int; end loop;
  correct_text:=number::text;
  new.kick_prompt:=replace(replace(rules->>'wording','{input}',bits),'{value}','____');
 else
  correct_text:=rules->>'correct';
  proposed:=case when new.answer then correct_text else rules->>'decoy' end;
  new.kick_prompt:=replace(rules->>'wording','{value}','____');
  -- Use the generated phrasing when replacing the answer is unambiguous.
  if proposed is not null and proposed ~ '^[[:alnum:] -]+$' then
   escaped:='\m'||proposed||'\M';
   if regexp_count(new.prompt,escaped,1,'i')=1 then
    new.kick_prompt:=regexp_replace(new.prompt,escaped,'____','i');
   end if;
  end if;
 end if;
 if correct_text ~ '^-?[0-9]+$' then
  number:=correct_text::integer;
  options:=array[correct_text,(number+1)::text,(number+3)::text,
   (case when number>1 then number-1 else number+2 end)::text];
 else
  select extra into more from sp_quiz.choice_distractors where topic_id=new.generation_topic;
  options:=array[correct_text,rules->>'decoy']||more;
 end if;
 if new.kick_prompt is null or position('____' in new.kick_prompt)=0 or
   (select count(distinct lower(v)) from unnest(options) v where length(trim(v))>0)<>4 then
  -- Let the unchanged worker rotate to another configured topic.
  new.status:='generating';new.prompt:=null;new.answer:=null;new.kick_prompt:=null;
  new.generation_rejected_topics:=array_append(old.generation_rejected_topics,new.generation_topic);
  return new;
 end if;
 select array_agg(v order by random()) into new.choices from unnest(options) v;
 new.correct_goal:=array_position(new.choices,correct_text)-1;
 return new;
end $$;
create trigger build_choices before update of status on sp_quiz.attempts for each row execute function sp_quiz.build_choices();

alter function sp_quiz.attempt_payload(uuid) rename to pre_football_payload;
create function sp_quiz.attempt_payload(aid uuid) returns jsonb language sql volatile set search_path='' as $$
 select sp_quiz.pre_football_payload(aid) || case when a.football then jsonb_build_object(
 'football',true,'prompt',a.kick_prompt,'choices',a.choices,'wind',a.wind,'wet',a.wet,'kick_level',a.kick_level,
 'hit_goal',a.hit_goal,'xp_gain',a.xp_gain,'captured',a.captured,'selected',null) else '{}'::jsonb end
 from sp_quiz.attempts a where a.id=aid;
$$;

-- Preserve SP's installed generation and cooldown logic, including custom topic
-- selection, while telling an older device when an existing attempt needs football.
alter function public.sp_quiz_begin(text,uuid,double precision,double precision,double precision,timestamptz) set schema sp_quiz;
revoke all on function sp_quiz.sp_quiz_begin(text,uuid,double precision,double precision,double precision,timestamptz) from public,anon,authenticated;
create function public.sp_quiz_begin(location_id text,request_id uuid,latitude double precision,longitude double precision,
 accuracy_meters double precision,fix_at timestamptz) returns jsonb language plpgsql security definer set search_path='' as $$
declare payload jsonb;
begin
 payload:=sp_quiz.sp_quiz_begin(location_id,request_id,latitude,longitude,accuracy_meters,fix_at);
 if payload->>'football'='true' and coalesce(nullif(current_setting('request.headers',true),'')::jsonb->>'x-sp-football','')<>'v1' then
  raise exception 'Update SP to resume this football quiz.' using errcode='55000';
 end if;
 return payload;
end $$;
revoke all on function public.sp_quiz_begin(text,uuid,double precision,double precision,double precision,timestamptz) from public,anon,authenticated;
grant execute on function public.sp_quiz_begin(text,uuid,double precision,double precision,double precision,timestamptz) to authenticated;

-- Linearized aerodynamic drag near typical flight speed. The client renders
-- the same closed-form solution, but only this crossing determines the result.
create function sp_quiz.kick_goal(dx integer,dy integer,wind double precision,wet double precision)
 returns integer language plpgsql immutable strict set search_path='' as $$
declare power double precision; vz double precision; vx double precision; k double precision;
 t double precision; f double precision; x double precision; h double precision; idx integer;
begin
 if dx not between -400 and 400 or dy not between -650 and -45 then raise exception 'Invalid swipe.' using errcode='22023'; end if;
 power:=least(1.0,-dy/240.0);
 vz:=(17+15*power)/(1+wet);
 vx:=vz*greatest(-0.75,least(0.75,dx::float8/(-dy)));
 k:=0.30/(1+wet);
 f:=30/vz;
 t:=-ln(1-k*f)/k;
 x:=vx*f+wind*(t-f);
 h:=1+0.44*vz*f-9.81*(t-f)/k;
 idx:=floor((x+20)/10);
 if h not between 3.18 and 11.82 or idx not between 0 and 3 or abs(x-(-15+10*idx))>=4.02 then return -1; end if;
 return idx;
end $$;
create or replace function sp_quiz.submit_answer(attempt_id uuid,command_id uuid,selected boolean,dx integer,dy integer,
 latitude double precision,longitude double precision,accuracy_meters double precision,fix_at timestamptz) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid:=sp_teams.require_player(); a sp_quiz.attempts; l sp_quiz.locations;
 lid text; winner text; is_correct boolean; progress jsonb; award integer; player_level bigint; hit integer; gained integer; takeover boolean;
begin
 if command_id is null or (selected is null and (dx is null or dy is null)) then raise exception 'Answer and command ID required.' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended(actor::text,61117));
 select x.location_id into lid from sp_quiz.attempts x where x.id=attempt_id and x.user_id=actor;
 if lid is null then raise exception 'Quiz attempt unavailable.' using errcode='42501'; end if;
 select * into l from sp_quiz.locations where id=lid for update;
 select * into a from sp_quiz.attempts where id=attempt_id for update;
 if a.football<>(dx is not null) then raise exception 'Use the matching quiz version.' using errcode='PT409'; end if;
 if a.status='answered' then
  if a.command_id<>submit_answer.command_id or a.selected is distinct from submit_answer.selected or a.kick_dx is distinct from dx or a.kick_dy is distinct from dy then
   raise exception 'This question was already answered.' using errcode='PT409'; end if;
  return sp_quiz.attempt_payload(a.id);
 end if;
 if a.status<>'active' or not l.enabled or a.play_version<>l.play_version then
  raise exception 'This quiz changed. Close and reopen the location.' using errcode='PT409'; end if;
 perform sp_quiz.require_fix(lid,latitude,longitude,accuracy_meters,fix_at);
 progress:=sp_contacts.progress_payload(actor);
 player_level:=(progress->>'level')::bigint;
 if player_level is null or (progress->>'quiz_points')::integer is null then
  raise exception 'Quiz reward configuration unavailable.' using errcode='55000'; end if;
 if a.football then
  hit:=sp_quiz.kick_goal(dx,dy,a.wind,a.wet);
  is_correct:=hit=a.correct_goal;
  player_level:=a.kick_level;
  select jsonb_build_object('quiz_points',case when player_level>=bonus_from_level then bonus_quiz_points else base_quiz_points end)
   into strict progress from sp_contacts.settings where id;
 else
  is_correct:=selected=a.answer;
 end if;
 award:=case when is_correct then (progress->>'quiz_points')::integer else 0 end;
 update sp_quiz.attempts set status='answered',selected=submit_answer.selected,correct=is_correct,
  command_id=submit_answer.command_id,answered_at=clock_timestamp(),
  awarded_points=award,reward_level=player_level,hit_goal=hit,kick_dx=dx,kick_dy=dy where id=a.id;
 if is_correct then
  insert into sp_quiz.scores(location_id,team_id,correct,points) values(l.id,a.team_id,1,award)
  on conflict(location_id,team_id) do update set correct=sp_quiz.scores.correct+1,
   points=sp_quiz.scores.points+excluded.points,reached_order=nextval('sp_quiz.score_order');
  select s.team_id into winner from sp_quiz.scores s where s.location_id=l.id
   order by s.points desc,s.reached_order asc limit 1;
  update sp_quiz.locations set owner_team_id=winner where id=l.id;
 end if;
 if a.football then
  takeover:=is_correct and winner=a.team_id and l.owner_team_id is distinct from winner;
  gained:=case when is_correct then (a.xp_rules->>'correct')::int else 0 end
   +case when takeover then (a.xp_rules->>'capture')::int else 0 end;
  update sp_quiz.attempts set captured=takeover,xp_gain=gained where id=a.id;
  insert into sp_quiz.player_progress as p(user_id,xp,correct_kicks,captures,completed_attacks)
   values(actor,gained,is_correct::int,takeover::int,1)
   on conflict(user_id) do update set xp=p.xp+excluded.xp,correct_kicks=p.correct_kicks+excluded.correct_kicks,
    captures=p.captures+excluded.captures,completed_attacks=p.completed_attacks+1,revision=p.revision+1;
  perform sp_quiz.evaluate_trainer_achievements(actor);
  perform realtime.send('{}','trainer-changed','sp-trainer:'||actor::text,true);
 end if;
 return sp_quiz.attempt_payload(a.id);
end $$;


create or replace function public.sp_quiz_answer(attempt_id uuid,command_id uuid,selected boolean,
 latitude double precision,longitude double precision,accuracy_meters double precision,fix_at timestamptz)
 returns jsonb language sql security definer set search_path='' as $$
 select sp_quiz.submit_answer($1,$2,$3,null,null,$4,$5,$6,$7);
$$;
create function public.sp_quiz_kick(attempt_id uuid,command_id uuid,dx integer,dy integer,
 latitude double precision,longitude double precision,accuracy_meters double precision,fix_at timestamptz)
 returns jsonb language sql security definer set search_path='' as $$
 select sp_quiz.submit_answer($1,$2,null,$3,$4,$5,$6,$7,$8);
$$;
revoke all on function public.sp_quiz_kick(uuid,uuid,integer,integer,double precision,double precision,double precision,timestamptz) from public,anon,authenticated;
grant execute on function public.sp_quiz_kick(uuid,uuid,integer,integer,double precision,double precision,double precision,timestamptz) to authenticated;
revoke all on function sp_quiz.submit_answer(uuid,uuid,boolean,integer,integer,double precision,double precision,double precision,timestamptz),
 sp_quiz.training_level(uuid),sp_quiz.prepare_kick(),sp_quiz.build_choices(),sp_quiz.kick_goal(integer,integer,double precision,double precision),
 sp_quiz.attempt_payload(uuid) from public,anon,authenticated;
do $$declare tab text;begin
 foreach tab in array array['trainer_avatars','progression_settings','progression_levels','progression_ranks','progression_achievements',
  'player_progress','player_achievements','player_profiles','choice_distractors'] loop
  execute format('alter table sp_quiz.%I enable row level security',tab);
  execute format('revoke all on sp_quiz.%I from public,anon,authenticated',tab);
 end loop;
end $$;
notify pgrst,'reload schema';
commit;
