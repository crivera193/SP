import {PGlite} from '../tmp/nearby-sql/node_modules/@electric-sql/pglite/dist/index.js';
import {readFile} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
import assert from 'node:assert/strict';

const db=new PGlite();
const player=randomUUID();
const sql=async(query,args=[]) => (await db.query(query,args)).rows;
const rpc=async(name,args=[]) => (await sql('select public.'+name+'('+args.map((_,i)=>'$'+(i+1)).join(',')+') v',args))[0].v;
try {
 await db.exec(`create role anon;create role authenticated;create role service_role;create schema auth;create schema realtime;
 create table auth.users(id uuid primary key,email text);
 create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 create function auth.jwt() returns jsonb language sql as $$select jsonb_build_object('exp',extract(epoch from clock_timestamp()+interval '1 hour')::bigint)$$;
 create table realtime.messages(extension text);
 create function realtime.topic() returns text language sql as $$select ''::text$$;
 create function realtime.send(jsonb,text,text,boolean) returns void language sql as $$select $$;`);
 const files=['20261108010000_sp_permanent_teams','20261105010000_sp_bluetooth_nearby','20261115010000_sp_friend_communication','20261116010000_sp_offline_friend_directory','20261116020000_sp_durable_offline_friends','20261116030000_sp_short_friend_codes','20261117010000_sp_location_quizzes','20261118010000_sp_bluetooth_contacts','20261118011000_sp_level_quiz_points','20261122010000_sp_eieab_duck_quiz','20261123010000_sp_generated_location_quizzes','20261123011000_sp_quiz_generation_topics','20261123231500_sp_quiz_rotate_exhausted_topics','20261124160000_sp_quiz_team_topic_mix','20261129010000_sp_football_quiz','20261129020000_sp_football_rounds'];
 for(const file of files) await db.exec(await readFile(new URL('../supabase/migrations/'+file+'.sql',import.meta.url),'utf8'));
 await sql('insert into auth.users values($1,$2)',[player,'football@utrgv.edu']);
 await db.exec("update sp_quiz.locations set latitude=0,longitude=0;update sp_quiz.generation_settings set enabled=true;update sp_quiz.generation_topics set enabled=(id='math-stargate')");
 const auth=()=>db.exec('set role authenticated');
 await auth();
 await sql("select set_config('request.jwt.claim.sub',$1,false),set_config('request.headers',$2,false)",[player,JSON.stringify({'x-sp-football':'v1','x-sp-quiz-generation':'on-demand-v1'})]);
 await rpc('sp_teams_choose',['math_engineering']);
 const profile=await rpc('sp_trainer_read');
 await rpc('sp_trainer_save',['explorer','Explorer','Campus player','fox',profile.profile.revision]);
 await assert.rejects(rpc('sp_trainer_save',['explorer','Stale','','cat',profile.profile.revision]));
 const fix=()=>[0,0,3,new Date().toISOString()];
 const begin=async()=>rpc('sp_quiz_begin',['kitty-island',randomUUID(),...fix()]);
 const a=await begin();
 assert.equal(a.status,'generating');assert.equal(a.wind,0);assert.equal(a.wet,0);
 await db.exec('reset role;set role service_role');
 const job=await rpc('sp_quiz_generation_claim');assert.equal(job.id,a.id);
 assert.equal(await rpc('sp_quiz_generation_finish',[a.id,job.token,'UTRGV STARGATE antennas can track submarines.',false]),true);
 await auth();
 const ready=await begin();assert.equal(ready.id,a.id);assert.equal(ready.choices.length,4);assert.ok(ready.prompt.includes('____'));assert.equal(ready.correct_goal,undefined);
 const goal=ready.choices.indexOf('spacecraft');assert.ok(goal>=0);
 await assert.rejects(rpc('sp_quiz_answer',[a.id,randomUUID(),false,...fix()]));
 const command=randomUUID(),dx=[-120,-40,40,120][goal];
 const kick=()=>rpc('sp_quiz_kick',[a.id,command,dx,-240,...fix()]);
 const receipt=await kick();assert.equal(receipt.correct,true);assert.equal(receipt.captured,true);assert.equal(receipt.xp_gain,125);
 assert.equal((await kick()).xp_gain,125);
 const saved=await rpc('sp_trainer_read');assert.equal(saved.profile.avatar_id,'fox');assert.equal(saved.progress.xp,125);assert.equal(saved.progress.captures,1);
 await db.exec('reset role');
 assert.equal((await sql('select sp_quiz.training_level($1) lvl',[player]))[0].lvl,2);
 // Reproduce the retry using the other truth value of the same saved fact.
 await db.exec('begin');
 await sql("update sp_quiz.attempts set answered_at=now()-interval '2 hours' where id=$1",[a.id]);
 await auth();
 const repeat=await begin();
 await db.exec('reset role;set role service_role');
 const duplicate=await rpc('sp_quiz_generation_claim');
 assert.equal(duplicate.topic.id,'math-stargate');
 assert.equal(await rpc('sp_quiz_generation_finish',[repeat.id,duplicate.token,
   'UTRGV STARGATE antennas can track spacecraft.',true]),false,'same blank violates football uniqueness');
 await db.exec('rollback');
 await db.exec(await readFile(new URL('../supabase/migrations/20261201020000_sp_skip_used_football_questions.sql',import.meta.url),'utf8'));
 await db.exec('begin');
 await sql("update sp_quiz.attempts set answered_at=now()-interval '2 hours' where id=$1",[a.id]);
 await auth();
 const pending=await begin();
 await db.exec('reset role;set role service_role');
 const exhausted=await rpc('sp_quiz_generation_claim');
 assert.equal(exhausted.id,pending.id);
 assert.equal(exhausted.topic,null,'one football exposure exhausts the fixed fact for this player');
 await db.exec('reset role');
 await sql("update sp_quiz.generation_topics set enabled=(id='math-linear-equation')");
 const [firstInput]=await sql("select sp_quiz.exercise_rules(rules,$1) r from sp_quiz.generation_topics where enabled",[pending.id]);
 // A historic paraphrase still has its original, resolved wording snapshot.
 await sql("update sp_quiz.attempts set claimed_rules=$2,generation_topic='math-linear-equation' where id=$1",[a.id,JSON.stringify(firstInput.r)]);
 await sql("update sp_quiz.attempts set worker_deadline=now()-interval '1 second' where id=$1",[pending.id]);
 await db.exec('set role service_role');
 const exercise=await rpc('sp_quiz_generation_claim');
 assert.equal(exercise.topic.id,'math-linear-equation');
 assert.notEqual(exercise.topic.rules.wording,firstInput.r.wording);
 await db.exec('reset role');
 await sql("update sp_quiz.attempts set worker_deadline=now()-interval '1 second' where id=$1",[pending.id]);
 await db.exec('set role service_role');
 const reclaimed=await rpc('sp_quiz_generation_claim');
 assert.deepEqual(reclaimed.topic.rules,exercise.topic.rules,'recover the identical unpublished exercise');
 const freshRules=reclaimed.topic.rules;
 const generated=freshRules.wording.replace('{value}', freshRules.correct);
 assert.equal(await rpc('sp_quiz_generation_finish',[pending.id,exercise.token,generated,true]),false);
 assert.equal(await rpc('sp_quiz_generation_finish',[pending.id,reclaimed.token,generated,true]),true);
 await auth();
 const published=await begin();
 assert.equal(published.id,pending.id);
 assert.equal(published.choices.length,4);
 assert.equal(published.prompt,freshRules.wording.replace('{value}','____'));
 await db.exec('rollback');
 console.log('Reproduced the old duplicate blank, skipped the used fact, recovered a fresh exercise and published four choices.');
 await db.exec(await readFile(new URL('../supabase/migrations/20261201030000_sp_native_multiple_choice.sql',import.meta.url),'utf8'));
 for (const topic of ['math-stargate','math-binary','math-linear-equation']) {
   await db.exec('begin');
   await db.exec('reset role');
   await sql('update sp_quiz.generation_topics set enabled=(id=$1)',[topic]);
   // A separate player has no pre-existing football prompts or cooldowns.
   const id=randomUUID();
   await sql('insert into auth.users values($1,$2)',[id,'choice@utrgv.edu']);
   await sql("select set_config('request.jwt.claim.sub',$1,false)",[id]);
   await auth(); await rpc('sp_teams_choose',['math_engineering']);
   const request=await begin();
   assert.equal((await sql("select has_function_privilege(current_user,'public.sp_quiz_generation_claim_v2()','execute') ok"))[0].ok,false);
   await db.exec('reset role;set role service_role');
   const job=await rpc('sp_quiz_generation_claim_v2');
   assert.equal(job.id,request.id);assert.equal(job.football,true);
   const r=job.topic.rules, options=r.options, stem=r.wording.replace('{value}','____');
   const finish=(q,choices,key)=>rpc('sp_quiz_finish_choices',[job.id,job.token,q,choices,key]);
   assert.equal(new Set(options).size,4);assert.ok(options.includes(r.correct));
   assert.equal(await finish('True or false?',options,r.correct),false);
   assert.equal(await finish(stem,Array(4).fill(r.correct),r.correct),false);
   assert.equal(await finish(stem,options,options.find(v=>v!==r.correct)),false);
   assert.equal(await finish(stem,options,r.correct),true);
   assert.equal(await finish(stem,options,r.correct),false);
   await db.exec('reset role');
   assert.equal((await sql('select answer from sp_quiz.attempts where id=$1',[job.id]))[0].answer,null);
   await auth();
   const visible=await begin();
   assert.equal(visible.prompt,stem);assert.deepEqual(new Set(visible.choices),new Set(options));
   assert.equal(visible.correct_goal,undefined);
   const shot=await rpc('sp_quiz_kick',[job.id,randomUUID(),[-120,-40,40,120][visible.choices.indexOf(r.correct)],-240,...fix()]);
   assert.equal(shot.correct,true);
   await db.exec('rollback');
 }
 console.log('Direct four-choice facts, binary conversions and exercises passed publication, private grading and replay checks.');
 // A later correct answer while already leading earns no second capture.
 await db.exec("update sp_quiz.attempts set answered_at=now()-interval '2 hours' where status='answered';update sp_quiz.generation_topics set enabled=(id='math-binary')");
 await auth();const next=await begin();assert.equal(next.kick_level,2);
 assert.ok(Math.abs(next.wind)>0);assert.equal((await begin()).wind,next.wind);
 await db.exec('reset role;set role service_role');
 const binary=await rpc('sp_quiz_generation_claim');
 assert.equal(await rpc('sp_quiz_generation_finish',[next.id,binary.token,'The binary number 10001 equals the decimal number 19.',false]),true);
 await auth();const b=await begin();
 assert.ok(b.prompt.includes('10001'));assert.ok(b.choices.includes('17'));
 const sameOwner=await rpc('sp_quiz_kick',[b.id,randomUUID(),[-120,-40,40,120][b.choices.indexOf('17')],-240,...fix()]);
 assert.equal(sameOwner.xp_gain,25);assert.equal(sameOwner.captured,false);
 const rival=randomUUID();await db.exec('reset role');await sql('insert into auth.users values($1,$2)',[rival,'rival@utrgv.edu']);
 await sql("select set_config('request.jwt.claim.sub',$1,false)",[rival]);await auth();
 await rpc('sp_teams_choose',['health_science']);
 assert.equal((await rpc('sp_trainer_read')).progress.xp,0);
 await assert.rejects(rpc('sp_quiz_read',[a.id]));
 await assert.rejects(sql('select correct_goal from sp_quiz.attempts'));
 await db.exec("reset role;update sp_quiz.generation_topics set enabled=(id='science-enzymes')");
 await auth();const rivalAttempt=await begin();await db.exec('reset role;set role service_role');
 const rivalJob=await rpc('sp_quiz_generation_claim');
 await rpc('sp_quiz_generation_finish',[rivalAttempt.id,rivalJob.token,'Enzymes lower the activation energy of a reaction.',true]);
 await auth();const miss=await rpc('sp_quiz_kick',[rivalAttempt.id,randomUUID(),0,-45,...fix()]);
 assert.equal(miss.hit_goal,-1);assert.equal(miss.correct,false);assert.equal(miss.xp_gain,0);assert.equal(miss.captured,false);
 await db.exec('reset role');
 for(const wind of [-14,0,14])for(const wet of [0,.15]){
  const goals=await sql('select distinct sp_quiz.kick_goal(x,-240,$1,$2) goal from generate_series(-180,180) x',[wind,wet]);
  for(const target of [0,1,2,3])assert.ok(goals.some(g=>g.goal===target));
 }
 const roundPlayer=randomUUID();
 await sql('insert into auth.users values($1,$2)',[roundPlayer,'round@utrgv.edu']);
 await sql("select set_config('request.jwt.claim.sub',$1,false)",[roundPlayer]);
 await db.exec("update sp_quiz.generation_topics set enabled=(id='math-binary')");
 await auth();await rpc('sp_teams_choose',['math_engineering']);
 const round=(request,previous=null,coords=fix())=>rpc('sp_quiz_round',['kitty-island',request,previous,...coords]);
 // Opening with the new client replaces an unanswered binary question only for this player.
 await sql("select set_config('request.headers','{}',false)");
 const legacy=await begin();
 await sql("select set_config('request.headers',$1,false)",[JSON.stringify({'x-sp-football':'v1','x-sp-quiz-generation':'on-demand-v1'})]);
 let entry=await round(randomUUID());assert.notEqual(entry.id,legacy.id);
 assert.equal((await rpc('sp_quiz_read',[legacy.id])).status,'retired');
 const prompts=new Set();
 for(let n=1;n<=4;n++){
  assert.equal(entry.question_number,n);assert.equal(entry.round_size,4);
  await assert.rejects(round(randomUUID(),entry.id));
  await db.exec('reset role;set role service_role');
  const job=await rpc('sp_quiz_generation_claim');assert.equal(job.id,entry.id);
  const value=20+n, bits=value.toString(2);
  assert.equal(await rpc('sp_quiz_generation_finish',[entry.id,job.token,`The binary number ${bits} equals the decimal number ${value}.`,true]),true);
  await auth();const active=await round(randomUUID());assert.equal(active.id,entry.id);
  prompts.add(active.prompt);assert.equal(active.choices.length,4);
  const score=await rpc('sp_quiz_kick',[active.id,randomUUID(),[-120,-40,40,120][active.choices.indexOf(String(value))],-240,...fix()]);
  assert.equal(score.correct,true);assert.equal(score.question_number,n);
  if(n===1){
   await db.exec("reset role;update sp_quiz.progression_settings set questions_per_round=6");
   await sql("update sp_quiz.attempts set answered_at=now()-interval '2 hours' where id=$1",[entry.id]);
   await auth();
  }
  assert.equal((await round(randomUUID())).id,entry.id);
  await assert.rejects(round(randomUUID(),entry.id,[1,1,3,new Date().toISOString()]));
  const request=randomUUID(), parent=entry.id;
  entry=await round(request,parent);
  assert.equal((await round(request,parent)).id,entry.id);
  assert.equal((await round(randomUUID(),parent)).id,entry.id);
 }
 assert.equal(prompts.size,4);assert.equal(entry.question_number,1);assert.equal(entry.round_size,6);
 console.log('Football physics, rewards, four-question progression, round rollover, resume, GPS and duplicate Next passed.');
 await db.exec('reset role');
 await db.exec(await readFile(new URL('../supabase/migrations/20261129030000_sp_territory_health.sql',import.meta.url),'utf8'));
 await db.exec("update sp_quiz.progression_settings set questions_per_round=4");
 await db.exec(await readFile(new URL('../supabase/migrations/20261130010000_sp_stop_badges.sql',import.meta.url),'utf8'));
 await db.exec(await readFile(new URL('../supabase/migrations/20261130020000_sp_duck_stickers.sql',import.meta.url),'utf8'));
 await db.exec(await readFile(new URL('../supabase/migrations/20261130030000_sp_expire_idle_rounds.sql',import.meta.url),'utf8'));
 await db.exec(await readFile(new URL('../supabase/migrations/20261201010000_sp_gifted_stickers.sql',import.meta.url),'utf8'));
 const history=(await sql("select count(*)::int n from sp_quiz.attempts where captured and status='answered'"))[0].n;
 assert.ok(history>0);assert.equal((await sql('select count(*)::int n from sp_quiz.capture_stickers'))[0].n,history);
 const oldBadges=await sql('select count(*)::int n from sp_quiz.stop_badges');
 assert.ok(oldBadges[0].n>0,'recorded historical captures earned badges');
 const site='kitty-island';
 const hp=async()=> (await sql("select hp::float8 hp,owner_team_id owner from sp_quiz.locations where id=$1",[site]))[0];
 const actor=async(id)=>{await sql("select set_config('request.jwt.claim.sub',$1,false)",[id]);await auth();};
 await db.exec("update sp_quiz.attempts set locked_until=null");
 await actor(roundPlayer);
 await assert.rejects(round(randomUUID()),/controls this stop/);
 await db.exec('reset role');
 const attackers=[];
 for(let i=0;i<5;i++){
   const id=randomUUID();
   await sql('insert into auth.users values($1,$2)',[id,'hp'+i+'@utrgv.edu']);
   await actor(id);await rpc('sp_teams_choose',['health_science']);attackers.push(id);
   await db.exec('reset role');
 }
 // Isolate older worker jobs before exercising the new rules.
 await db.exec("update sp_quiz.attempts set status='retired' where status='generating'");
 await db.exec("update sp_quiz.generation_topics set enabled=(id='math-binary')");
 await db.exec("update sp_quiz.generation_topics set team_id='health_science' where id='math-binary'");
 const attack=async(id)=>{
   await actor(id);
   const q=await round(randomUUID());
   await db.exec('reset role');
   return q;
 };
 const prime=async(q,val=20+q.question_number)=>{
   await db.exec('set role service_role');
   const job=await rpc('sp_quiz_generation_claim'); assert.equal(job.id,q.id);
   assert.equal(await rpc('sp_quiz_generation_finish',[q.id,job.token,'The binary number '+val.toString(2)+' equals the decimal number '+val+'.',true]),true);
   await db.exec('reset role');
 };
 let last;
 for(let playerIndex=0;playerIndex<4;playerIndex++){
   const id=attackers[playerIndex];
   let q=await attack(id);
   for(let n=1;n<=4;n++){
     assert.equal(q.question_number,n);await prime(q);
     await actor(id);
     const live=await rpc('sp_quiz_read',[q.id]);
     assert.ok(Date.parse(live.deadline)>Date.parse(live.server_now),JSON.stringify(live));assert.equal(live.location.friendly,false);
     const command=randomUUID(),dx=[-120,-40,40,120][live.choices.indexOf(String(20+n))];
     const send=()=>rpc('sp_quiz_kick',[q.id,command,dx,-240,...fix()]);
     const saved=await send();
     assert.equal(saved.damage,6.25);assert.equal(saved.correct,true);
     assert.equal((await send()).damage,saved.damage);
     const capture=playerIndex===3 && n===4;
     assert.equal(saved.captured,capture);
     assert.equal(saved.badge_earned,capture);
     assert.equal(Boolean(saved.duck_sticker),capture);
     if(capture){
       assert.deepEqual((await send()).duck_sticker,saved.duck_sticker);
       assert.equal((await send()).badge_earned,true);
       const self=await rpc('sp_trainer_read');
       assert.deepEqual(self.stop_badges.map(b=>b.id),[site]);
       assert.equal(saved.location.capturer_number,self.profile.public_number);
       assert.equal(saved.location.capturer_handle,'trainer-'+self.profile.public_number);
       await rpc('sp_trainer_save_major',['badge_winner','Trainer','private bio','cowboy',self.profile.revision,'Reading']);
       await assert.rejects(rpc('sp_trainer_save_major',['badge_winner','Trainer','','cowboy',self.profile.revision,'Math']));
       await actor(attackers[0]);
       const card=await rpc('sp_trainer_card',[self.profile.public_number]);
       assert.deepEqual(Object.keys(card).sort(),['badges','duck_stickers','level','major','team','username']);
       assert.equal(card.username,'badge_winner');assert.equal(card.major,'Reading');assert.equal(card.badges[0].animation,'cats');
       assert.deepEqual(card.duck_stickers,self.duck_stickers);
       assert.deepEqual(self.duck_stickers,[{...saved.duck_sticker,quantity:1}]);
       await assert.rejects(sql('select * from sp_quiz.capture_stickers'));
       assert.equal(card.team.id,'health_science');
       assert.equal((await rpc('sp_quiz_catalog')).find(s=>s.id===site).capturer_handle,'badge_winner');
       await assert.rejects(sql('select * from sp_quiz.stop_badges'));
       await actor(id);
     }
     assert.equal(saved.location.hp,capture?100:100-6.25*(4*playerIndex+n));
     assert.equal(saved.location.owner.id,capture?'health_science':'math_engineering');
     if(n<4){
       assert.equal(saved.retry_at,null);
       q=await round(randomUUID(),q.id);
     } else {
       assert.ok(Math.abs(Date.parse(saved.retry_at)-Date.parse(saved.server_now)-600000)<2000);
       assert.equal((await round(randomUUID(),q.id)).id,q.id);
       assert.equal((await begin()).id,q.id);
       last=q;
     }
     await db.exec('reset role');
   }
 }
 assert.deepEqual(await hp(),{hp:100,owner:'health_science'});
 await actor(attackers[0]);assert.equal((await begin()).question_number,4);
 await db.exec('reset role');
 await db.exec("update sp_quiz.locations set owner_team_id=null where id='kitty-island'");
 let q=await attack(attackers[4]);
 for(let n=1;n<=4;n++){
   await prime(q);
   if(n===2 || n===4) await sql("update sp_quiz.attempts set deadline=clock_timestamp()-interval '1 second' where id=$1",[q.id]);
   await actor(attackers[4]);
   let saved=await rpc('sp_quiz_read',[q.id]);
   if(n===1 || n===3){
     const dx=n===1?0:[-120,-40,40,120][(saved.choices.indexOf(String(20+n))+1)%4];
     saved=await rpc('sp_quiz_kick',[q.id,randomUUID(),dx,n===1?-45:-240,...fix()]);
   } else assert.equal(saved.timed_out,true);
   assert.equal(saved.damage,0);assert.equal(saved.location.hp,100);
   if(n<4)q=await round(randomUUID(),q.id);
   else assert.equal((await begin()).id,q.id);
   await db.exec('reset role');
 }
 await sql("update sp_quiz.attempts set locked_until=now()-interval '1 second' where id=$1",[q.id]);
 await actor(attackers[4]);const request=randomUUID(),newRound=await round(request);
 assert.equal(newRound.question_number,1);assert.notEqual(newRound.id,q.id);
 assert.equal((await round(request)).id,newRound.id);
 const other=await rpc('sp_quiz_round',['monstera',randomUUID(),null,...fix()]);assert.equal(other.question_number,1);
 // Recover the stop on a later turn. A repeated real capture keeps the original award.
 await db.exec('reset role');
 const winner=attackers[3];
 const original=(await sql('select first_capture from sp_quiz.stop_badges where player=$1 and stop=$2',[winner,site]))[0].first_capture;
 await sql("update sp_quiz.attempts set locked_until=clock_timestamp()-interval '1 second' where user_id=$1 and location_id=$2 and locked_until is not null",[winner,site]);
 await db.exec("update sp_quiz.attempts set status='retired' where status='generating'");
 await sql('update sp_quiz.locations set hp=3 where id=$1',[site]);
 const second=await attack(winner);
 await db.exec('set role service_role');
 const work=await rpc('sp_quiz_generation_claim');
 assert.equal(work.id,second.id);
 assert.equal(await rpc('sp_quiz_generation_finish',[second.id,work.token,'The binary number 11001 equals the decimal number 25.',true]),true);
 await actor(winner);
 const liveAgain=await rpc('sp_quiz_read',[second.id]);
 const receiptAgain=await rpc('sp_quiz_kick',[second.id,randomUUID(),[-120,-40,40,120][liveAgain.choices.indexOf('25')],-240,...fix()]);
 assert.equal(receiptAgain.captured,true);
 assert.equal(receiptAgain.badge_earned,false);
 const collection=(await rpc('sp_trainer_read')).duck_stickers;
 assert.equal(collection.length,2);
 assert.ok(collection.every(s=>s.quantity===1));
 assert.ok(collection.some(s=>s.id===receiptAgain.duck_sticker.id));
 assert.deepEqual((await rpc('sp_quiz_read',[second.id])).duck_sticker,receiptAgain.duck_sticker);
 assert.equal(receiptAgain.location.capturer_handle,'badge_winner');
 await db.exec('reset role');
 assert.equal((await sql('select first_capture from sp_quiz.stop_badges where player=$1 and stop=$2',[winner,site]))[0].first_capture,original);
 for(let n=3;n<=6;n++){
   await sql("update sp_quiz.attempts set locked_until=null where user_id=$1 and location_id=$2",[winner,site]);
   await sql("update sp_quiz.locations set hp=1,owner_team_id=null where id=$1",[site]);
   const next=await attack(winner);await prime(next,30+n);await actor(winner);
   const question=await rpc('sp_quiz_read',[next.id]);
   const dx=[-120,-40,40,120][question.choices.indexOf(String(30+n))];
   const win=await rpc('sp_quiz_kick',[next.id,randomUUID(),dx,-240,...fix()]);
   assert.ok(win.captured && win.duck_sticker);
   const shelf=(await rpc('sp_trainer_read')).duck_stickers;
   assert.equal(shelf.length,Math.min(n,5));
   assert.equal(shelf.reduce((sum,b)=>sum+b.quantity,0),n);
   await db.exec('reset role');
 }
 // A saved timeout is readable as history, but stops being a resumable round.
 const idlePlayer=randomUUID();
 await sql('insert into auth.users values($1,$2)',[idlePlayer,'idle-round@utrgv.edu']);
 await actor(idlePlayer);await rpc('sp_teams_choose',['health_science']);await db.exec('reset role');
 await sql("update sp_quiz.locations set owner_team_id=null where id=$1",[site]);
 const abandoned=await attack(idlePlayer);
 await prime(abandoned,51);
 await sql("update sp_quiz.attempts set deadline=now()-interval '1 second' where id=$1",[abandoned.id]);
 await actor(idlePlayer);
 assert.equal((await round(randomUUID())).id,abandoned.id,'brief disconnect resumes the existing receipt');
 await db.exec('reset role');
 await sql("update sp_quiz.attempts set deadline=now()-interval '1 day',answered_at=now()-interval '1 day' where id=$1",[abandoned.id]);
 await actor(idlePlayer);
 const reopenId=randomUUID();
 const restarted=await round(reopenId);
 assert.notEqual(restarted.id,abandoned.id);
 assert.equal(restarted.question_number,1);
 assert.equal(restarted.status,'generating');
 assert.equal((await round(reopenId)).id,restarted.id);
 assert.equal((await round(randomUUID(),abandoned.id)).id,restarted.id);
 assert.equal((await rpc('sp_quiz_read',[abandoned.id])).timed_out,true);
 await db.exec('reset role');await prime(restarted,52);
 await sql("update sp_quiz.attempts set deadline=now()-interval '1 day' where id=$1",[restarted.id]);
 await actor(idlePlayer);
 const lateNextId=randomUUID();
 const lateNext=await round(lateNextId,restarted.id);
 assert.equal(lateNext.question_number,1,'Next from an overnight receipt starts a new round');
 assert.equal((await round(lateNextId,restarted.id)).id,lateNext.id);
 // Complete a fresh replacement through the worker and the player's kick RPC.
 await db.exec('reset role');await prime(lateNext,53);await actor(idlePlayer);
 const playable=await rpc('sp_quiz_read',[lateNext.id]);
 assert.equal(playable.status,'active');
 assert.ok(playable.choices.includes('53'));
 const remaining=Date.parse(playable.deadline)-Date.parse(playable.server_now);
 assert.ok(remaining>13000 && remaining<=15000,'fresh 15-second kick window');
 const cleanKick=await rpc('sp_quiz_kick',[playable.id,randomUUID(),[-120,-40,40,120][playable.choices.indexOf('53')],-240,...fix()]);
 assert.equal(cleanKick.correct,true);
 assert.equal((await rpc('sp_quiz_read',[abandoned.id])).xp_gain,0);
 // A different stop uses its own snapshot even after its catalog setting changes.
 await db.exec('reset role');
 await sql("update sp_quiz.locations set repeat_after_seconds=120,owner_team_id=null where id='monstera'");
 const atPlant=(request,previous=null)=>rpc('sp_quiz_round',['monstera',request,previous,...fix()]);
 await actor(idlePlayer);const plantStart=await atPlant(randomUUID());
 await db.exec('reset role');await prime(plantStart,54);await actor(idlePlayer);
 const plantQuestion=await rpc('sp_quiz_read',[plantStart.id]);
 const plantKick=await rpc('sp_quiz_kick',[plantStart.id,randomUUID(),[-120,-40,40,120][plantQuestion.choices.indexOf('54')],-240,...fix()]);
 assert.equal(plantKick.correct,true);
 const plantSecond=await atPlant(randomUUID(),plantStart.id);
 assert.equal(plantSecond.question_number,2);
 await db.exec('reset role');await prime(plantSecond,55);
 await sql("update sp_quiz.locations set repeat_after_seconds=600 where id='monstera'");
 await sql("update sp_quiz.attempts set deadline=now()-interval '115 seconds' where id=$1",[plantSecond.id]);
 await actor(idlePlayer);
 assert.equal((await atPlant(randomUUID())).id,plantSecond.id);
 await db.exec('reset role');
 await sql("update sp_quiz.attempts set deadline=now()-interval '121 seconds',answered_at=now()-interval '121 seconds' where id=$1",[plantSecond.id]);
 await actor(idlePlayer);
 const plantReplacement=await atPlant(randomUUID());
 assert.notEqual(plantReplacement.id,plantSecond.id);
 assert.equal(plantReplacement.question_number,1);
 assert.equal((await round(randomUUID())).id,cleanKick.id,'restarting one stop preserves the other stop');
 console.log('Replacement generated, fresh deadline, correct kick, second stop, snapshotted expiry boundary and stop isolation passed.');
 console.log('Idle round expiry: fresh start on reopen and Next, immediate resumes, exact retries and old receipts passed.');
 await db.exec('reset role');
 await sql("insert into sp_quiz.gifted_stickers values ($1,'happy'),($1,'hearts')",[winner]);
 await actor(winner);
 const gifts=(await rpc('sp_trainer_read')).duck_stickers;
 assert.equal(gifts.reduce((sum,s)=>sum+s.quantity,0),8);
 assert.deepEqual((await rpc('sp_trainer_card',[receiptAgain.location.capturer_number])).duck_stickers,gifts);
 await assert.rejects(sql("insert into sp_quiz.gifted_stickers values ($1,'shiny')",[winner]));
 await db.exec('reset role');
 await db.exec('set role anon');
 await assert.rejects(rpc('sp_trainer_card',[receiptAgain.location.capturer_number]));
 console.log('Badge backfill, first and repeat captures, duplicate receipts, rename, major, cross-player reading and anonymous denial passed.');
 console.log('Territory verified: 16 damaging kicks, one capture and refill, duplicate receipts, correct/miss/wrong/timeout, cooldown persistence and expiry, friendly protection and separate stops.');
 await db.exec('reset role');
 await db.exec(await readFile(new URL('../supabase/migrations/20261201110000_sp_two_answer_capture.sql',import.meta.url),'utf8'));
 await db.exec("update sp_quiz.attempts set status='retired' where status='generating'");
 await sql("update sp_quiz.locations set owner_team_id=null,hp=max_hp where id=$1",[site]);
 for (const migration of [
   '20261201010100_sp_stained_glass_stop',
   '20261201020100_sp_move_eieab_duck',
   '20261201030100_sp_dragon_stickers',
   '20261201120000_sp_landmark_badge_sets',
 ]) {
   await db.exec(await readFile(new URL('../supabase/migrations/'+migration+'.sql',import.meta.url),'utf8'));
 }
 const challenger=randomUUID();
 await sql('insert into auth.users values($1,$2)',[challenger,'two-answers@utrgv.edu']);
 await actor(challenger);await rpc('sp_teams_choose',['health_science']);
 await db.exec('reset role');
 let turn=await attack(challenger);
 for (const n of [1,2]) {
   const answer=60+n;
   await prime(turn,answer);
   await actor(challenger);
   const live=await rpc('sp_quiz_read',[turn.id]);
   const args=[turn.id,randomUUID(),[-120,-40,40,120][live.choices.indexOf(String(answer))],-240,...fix()];
   const result=await rpc('sp_quiz_kick',args);
   assert.equal(result.damage,50);
   assert.equal(result.captured,n===2);
   assert.equal(result.location.hp,n===1?50:100);
   assert.equal((await rpc('sp_quiz_kick',args)).captured,result.captured);
   if(n===1) turn=await round(randomUUID(),turn.id);
   else assert.equal(result.location.owner.id,'health_science');
   await db.exec('reset role');
 }
 const captureSticker = async id => (await sql(
   'select sticker_id from sp_quiz.capture_stickers where attempt_id=$1',[id]
 ))[0]?.sticker_id;
 assert.match(await captureSticker(turn.id), /^cats-/);

 // Use four previous draws to leave exactly one uncaptured cat variant.
 // A gift of that fifth cat must not disqualify it from a capture reward.
 const draws=await sql(`select c.attempt_id from sp_quiz.capture_stickers c
   join sp_quiz.attempts a on a.id=c.attempt_id where a.user_id=$1 order by c.attempt_id limit 4`,[winner]);
 assert.equal(draws.length,4);
 for(const [i,style] of ['angry','christmas','happy','hearts'].entries()) {
   await sql('update sp_quiz.capture_stickers set sticker_id=$1 where attempt_id=$2',['cats-'+style,draws[i].attempt_id]);
 }
 await sql("insert into sp_quiz.gifted_stickers values ($1,'cats-shiny')",[winner]);
 const [target]=await sql(`select a.id from sp_quiz.attempts a where a.user_id=$1 and a.location_id=$2
   and not exists(select 1 from sp_quiz.capture_stickers c where c.attempt_id=a.id) limit 1`,[winner,site]);
 assert.ok(target);
 for(let retry=0;retry<2;retry++) {
   await sql('select sp_quiz.assign_duck_sticker($1,$2)',[target.id,winner]);
   assert.equal(await captureSticker(target.id),'cats-shiny');
 }
 console.log('Landmark capture uses its own family and capture history, including when the missing variant was gifted.');
 console.log('Two correct answers capture a full-health stop; repeats are idempotent.');
} finally {await db.close();}
