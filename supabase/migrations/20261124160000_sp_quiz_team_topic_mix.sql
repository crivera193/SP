-- New questions remain on-demand. Favor exercises aligned with UTRGV courses.
begin;
set local lock_timeout='4s';

insert into sp_quiz.generation_topics (id,team_id,kind,source_url,evidence,rules)
select id,team_id,kind,source_url,evidence,jsonb_build_object(
  'form','fact','correct',correct,'decoy',decoy,'wording',wording,'pattern',pattern)
from (values
  ('math-raise-internships','math_engineering','campus',
   'https://www.utrgv.edu/newsroom/2025/10/17/students-gain-hands-on-research-experience.htm',
   'In summer 2025 UTRGV students took part in 10-week research internships through the NASA-funded RAISE project.',
   '10','4','UTRGV students joined {value}-week RAISE research internships in summer 2025.',
   'UTRGV students (joined|completed|took part in) {value}[- ]week (RAISE research|RAISE) internships in (the )?summer (of )?2025[.]?'),
  ('math-seer-pulsars','math_engineering','campus',
   'https://www.utrgv.edu/cara/programs/seer/index.htm',
   'One UTRGV SEER group research activity is to look for radio pulsars in radio observatory data.',
   'radio pulsars','ocean tides','UTRGV SEER students search radio observatory data for {value}.',
   'UTRGV SEER students (search|analyze|examine) radio observatory data for (signals from )?{value}[.]?'),
  ('math-semiconductor-lab','math_engineering','campus',
   'https://www.utrgv.edu/cecs/departments/ece/research/index.htm',
   'UTRGV electrical engineering uses its sputtering system for training on semiconductor devices and materials.',
   'semiconductor devices','reinforced concrete beams','UTRGV electrical engineering uses a sputtering system to train students in research on {value}.',
   'UTRGV electrical engineering (uses|employs) a sputtering system (to train students in research|for student training) on {value}[.]?'),
  ('math-asce-canoe','math_engineering','campus',
   'https://www.utrgv.edu/cive/_files/documents/about/department-profile-cive.pdf',
   'UTRGV Civil Engineering lists Concrete Canoe among the competitions its ASCE student chapter participates in.',
   'Concrete Canoe','Formula SAE','UTRGV Civil Engineering lists {value} among its ASCE student chapter competitions.',
   'UTRGV(’s|''s)? (Civil Engineering|Department of Civil Engineering) (lists|includes) {value} (among|in) its ASCE student chapter competitions[.]?'),
  ('science-nurse-anne','health_science','campus',
   'https://www.utrgv.edu/nursing/about/nursing-simulation-lab-and-high-fidelity-manikins/index.htm',
   'The UTRGV School of Nursing lists oxygen saturation as one of the vital signs its Nurse Anne simulator can display.',
   'oxygen saturation','blood type','UTRGV nursing students can see simulated {value} on the Nurse Anne manikin.',
   'UTRGV nursing students can (see|read|view) simulated {value} on (the )?Nurse Anne (manikin|simulator)[.]?'),
  ('science-krishnan-simulation','health_science','campus',
   'https://www.utrgv.edu/school-of-medicine/education/educational-affairs/utrgv-clinical-skills-simulation-hospital/index.htm',
   'The UTRGV School of Medicine describes its Krishnan Simulation Hospital technology as capable of simulating a baby delivery.',
   'childbirth','a bridge stress test','UTRGV lists {value} as a scenario its Krishnan Simulation Hospital can simulate.',
   'UTRGV (lists|describes) {value} as a scenario (its|the) Krishnan Simulation Hospital can simulate[.]?'),
  ('science-turtle-network','health_science','campus',
   'https://www.utrgv.edu/coastal-studies-lab/public-service/index.htm',
   'The UTRGV Coastal Studies Lab participates in the Sea Turtle Stranding and Salvage Network, which collects sea turtle stranding data.',
   'sea turtles','manatees','UTRGV Coastal Studies Lab helps a stranding network collect data on stranded {value}.',
   'UTRGV(’s|''s)? Coastal Studies Lab(oratory)? (helps|supports) a stranding network (collect|record) data on stranded {value}[.]?'),
  ('science-agroecology-garden','health_science','campus',
   'https://www.utrgv.edu/sustainability/academics/campus-as-a-living-lab/index.htm',
   'UTRGV established its Community Garden and Greenhouse to support the School of Agroecology through research and hands-on learning.',
   'Agroecology','Music','UTRGV established its Community Garden and Greenhouse to support the School of {value}.',
   'UTRGV (established|created|set up) its Community Garden (and|&) Greenhouse to support (the )?School of {value}[.]?'),
  ('science-osmosis-cell','health_science','classroom',
   'https://openstax.org/books/anatomy-and-physiology/pages/3-1-the-cell-membrane',
   'Water moves into a red blood cell in a hypotonic solution, making it swell.',
   'swell','shrink','A red blood cell placed in a hypotonic solution tends to {value}.',
   'A red blood cell (placed )?in a hypotonic solution (tends to|will) {value}[.]?'),
  ('science-diaphragm','health_science','classroom',
   'https://openstax.org/books/anatomy-and-physiology/pages/22-3-the-process-of-breathing',
   'During a normal inhalation the diaphragm contracts to help expand the chest cavity.',
   'contracts','relaxes','During a normal inhalation, the diaphragm {value}.',
   'During (a )?(normal|quiet) (inhalation|inspiration),? the diaphragm {value}[.]?'),
  ('science-alveoli-oxygen','health_science','classroom',
   'https://openstax.org/books/fundamentals-nursing/pages/7-1-indicators-of-physiologic-functioning',
   'Oxygen moves from the alveoli into pulmonary capillary blood by passive diffusion.',
   'diffusion','active transport','Oxygen moves from the alveoli into nearby capillary blood by {value}.',
   'Oxygen (moves|passes|travels) from (the )?alveoli into (nearby |pulmonary )?capillary blood (by|via|through) {value}[.]?'),

  ('art-mariachi-opera','art_stuff','campus',
   'https://www.utrgv.edu/cofa/schools-and-departments/school-of-music/music-ensembles/index.htm',
   'In December 2010, Mariachi Aztlán and Houston Grand Opera premiered Cruzar la Cara de la Luna together.',
   'Houston Grand Opera','Lyric Opera of Chicago','UTRGV Mariachi Aztlán premiered Cruzar la Cara de la Luna with {value}.',
   'UTRGV(’s|''s)? Mariachi Aztl[aá]n premiered Cruzar la Cara de la Luna (with|alongside) {value}[.]?'),
  ('art-folklorico-symphony','art_stuff','campus',
   'https://www.utrgv.edu/cofa/schools-and-departments/dance-department/utrgv-dance-companies/index.htm',
   'UTRGV Dance names the Valley Symphony Orchestra as a collaborator on joint productions with Ballet Folklórico.',
   'Valley Symphony Orchestra','Austin Symphony Orchestra','UTRGV Dance lists the {value} as a Ballet Folklórico production partner.',
   'UTRGV Dance (lists|names) the {value} as a Ballet Folkl[oó]rico production partner[.]?'),
  ('art-senior-studio-exhibit','art_stuff','campus',
   'https://www.utrgv.edu/advising/_files/documents/Roadmaps/2025-2026/college-of-fine-arts/25-26-art-sculpture-bfa.pdf',
   'The 2025–2026 UTRGV Art BFA plan for Sculpture lists a studio art exhibit as the capstone.',
   'exhibit','written exam','The 2025 UTRGV Sculpture BFA plan lists a studio art {value} as its capstone.',
   'The 2025 UTRGV Sculpture BFA plan (lists|names) a studio art {value} as (its|the) capstone[.]?'),
  ('art-gallery-campuses','art_stuff','campus',
   'https://www.utrgv.edu/cofa/schools-and-departments/school-of-art-and-design/index.htm',
   'The UTRGV School of Art and Design lists galleries in Edinburg and Brownsville.',
   'Brownsville','Harlingen','UTRGV School of Art and Design lists galleries in Edinburg and {value}.',
   '(The )?UTRGV School of Art and Design (lists|has) (art )?galleries in Edinburg and {value}[.]?'),
  ('art-relief-print','art_stuff','classroom',
   'https://resources.metmuseum.org/resources/metpublications/pdf/The_Metropolitan_Museum_of_Art_Guide_to_the_Collections_Prints.pdf',
   'In relief printmaking, ink transfers from raised portions; in intaglio it transfers from recesses.',
   'relief','intaglio','A print made by inking the raised areas of a block uses a {value} process.',
   'A print made by inking the (raised|raised-up) (areas|parts|surfaces) of a block uses (a |an )?{value} (printing )?process[.]?'),
  ('art-carving-stone','art_stuff','classroom',
   'https://www.getty.edu/education/for_teachers/curricula/sculpture/background2.html',
   'A sculptor making a form by removing stone is using the subtractive method of carving.',
   'subtractive','additive','Carving a figure out of a block of stone is a {value} sculpture technique.',
   'Carving a (figure|form) (out of|from) a block of stone is (a |an )?{value} (sculpture|sculptural) technique[.]?'),
  ('art-compound-meter','art_stuff','classroom',
   'https://musictheory.pugetsound.edu/mt21c/meter.html',
   'A standard 6/8 measure is compound duple. Its two main beats each last one dotted quarter note.',
   '2','3','A standard 6/8 measure contains {value} dotted quarter note beats.',
   'A (standard )?6/8 measure (contains|has) {value} dotted quarter[- ]note beats[.]?'),
  ('art-one-point','art_stuff','classroom',
   'https://www.getty.edu/education/teachers/classroom_resources/curricula/arts_lang_arts/a_la_lesson24.html',
   'In one-point perspective, the parallel lines aligned with the direction of depth converge at one vanishing point.',
   'one vanishing point','two vanishing points','In one-point perspective, lines that recede straight into depth converge at {value}.',
   'In one[- ]point perspective,? lines (that recede straight into depth|receding straight into depth) (converge|meet) at {value}[.]?')
) as topics(id,team_id,kind,source_url,evidence,correct,decoy,wording,pattern);

-- Exercises choose new inputs for an attempt. The existing worker still gets
-- a verified statement and answer in its existing fact format.
insert into sp_quiz.generation_topics (id,team_id,kind,source_url,evidence,rules)
select id,team_id,'classroom',source_url,evidence,jsonb_build_object(
  'form','exercise','generator',generator,'wording',wording,'pattern',pattern)
from (values
  ('math-linear-equation','math_engineering','linear-equation',
   'https://openstax.org/books/college-algebra-2e/pages/2-2-linear-equations-in-one-variable',
   'Solve a linear equation by subtracting the added constant and dividing by the coefficient of x.',
   'The solution to {a}x + {b} = {c} is x = {value}.',
   '(The solution (to|of) )?{a}[ ]*x[ ]*[+][ ]*{b}[ ]*=[ ]*{c} (is|has the solution) x[ ]*=[ ]*{value}[.]?'),
  ('math-series-resistors','math_engineering','series-resistors',
   'https://openstax.org/books/university-physics-volume-2/pages/10-2-resistors-in-series-and-parallel',
   'Equivalent resistance in series is the sum of the two resistances.',
   'A {a}-ohm resistor and a {b}-ohm resistor in series have a total resistance of {value} ohms.',
   '(A )?{a}[- ]ohm resistor and a {b}[- ]ohm resistor (connected )?in series have (a )?(total|equivalent) resistance of {value} (ohms|Ω)[.]?'),
  ('math-net-force','math_engineering','net-force',
   'https://openstax.org/books/university-physics-volume-1/pages/5-key-equations',
   'Newton’s second law gives net force in newtons as mass in kilograms times acceleration in meters per second squared.',
   'A {a} kg object accelerating at {b} meters per second squared experiences a net force of {value} newtons.',
   'A {a}[- ]kg object accelerating at {b} (meters per second squared|m/s²|m/s\^2) (experiences|has) a net force of {value} (newtons|N)[.]?'),
  ('math-matrix-determinant','math_engineering','matrix-determinant',
   'https://openstax.org/books/intermediate-algebra/pages/4-6-solve-systems-of-equations-using-determinants',
   'For a 2 by 2 matrix, subtract the product of the off-diagonal entries from the product of the diagonal entries.',
   'A 2 by 2 matrix with rows ({a}, {b}) and ({c}, {d}) has a determinant of {value}.',
   'A 2[ -](by|x)[ -]2 matrix with rows [(]{a},[ ]*{b}[)] and [(]{c},[ ]*{d}[)] has a determinant of {value}[.]?'),
  ('science-ph-scale','health_science','ph-scale',
   'https://openstax.org/books/chemistry/pages/14-2-ph-and-poh',
   'In the textbook pH calculation, each unit decrease in pH corresponds to ten times the hydronium ion concentration.',
   'A pH {a} solution has {value} times the hydronium ion concentration of a pH {b} solution.',
   'A pH[ ]*{a} solution has {value} times the hydronium( ion)? concentration of a pH[ ]*{b} solution[.]?'),
  ('science-microscope-lenses','health_science','microscope-lenses',
   'https://openstax.org/books/microbiology/pages/2-3-instruments-of-microscopy',
   'For a compound microscope, multiply the eyepiece magnification by the objective magnification.',
   'A microscope with a {a}x eyepiece and a {b}x objective has a total magnification of {value}x.',
   'A (compound )?microscope with a {a}[x×] (eyepiece|ocular lens) and a {b}[x×] objective( lens)? has (a )?total magnification of {value}[x×][.]?'),
  ('art-music-tempo','art_stuff','music-tempo',
   'https://musictheory.pugetsound.edu/mt21c/meter.html',
   'The quarter note is the beat in ordinary 4/4. Divide the beat count by beats per minute and multiply by 60 to get seconds.',
   'In 4/4 at {a} beats per minute, {b} quarter notes last {value} seconds.',
   'In 4/4 at {a} (beats per minute|BPM),? {b} quarter notes last {value} seconds[.]?'),
  ('art-photo-exposure','art_stuff','photo-exposure',
   'https://www.adobe.com/creativecloud/photography/discover/shutter-priority-mode.html',
   'For the same scene and aperture, changing shutter time changes the amount of light collected in the same proportion.',
   'With the same scene and aperture, a {b}-second exposure collects {value} times as much light as a {a}-second exposure.',
   'With the same scene and aperture,? a {b}[- ]second exposure (collects|captures) {value} times as much light as a {a}[- ]second exposure[.]?'),
  ('art-print-scale','art_stuff','print-scale',
   'https://openstax.org/books/elementary-algebra-2e/pages/8-7-solve-proportion-and-similar-figure-applications',
   'Evaluate only the supplied numerical print-width example. Rule for checking it: new width = original width times scale percentage divided by 100. Preserve the example numbers.',
   'A print {a} centimeters wide scaled to {b}% of its original size is {value} centimeters wide.',
   '(A print {a} (centimeters|cm) wide|A {a}[- ](centimeter|cm)[- ]wide print) (scaled|enlarged) to {b}% of its original size (is|would be) {value} (centimeters|cm) wide[.]?')
) as topics(id,team_id,generator,source_url,evidence,wording,pattern);

-- The catalog identifies the UTRGV course. The topic source verifies the
-- answer, without implying that the exercise came from an instructor's quiz.
update sp_quiz.generation_topics topic
set rules=topic.rules||jsonb_build_object(
  'course_code',course.code,
  'course_title',course.title,
  'course_url','https://utrgv.smartcatalogiq.com/en/2026-2027/undergraduate-catalog/courses/'||course.path)
from (values
  ('math-binary','CSCI 2333','Computer Organization and Assembly Language','csci-computer-science/2000/csci-2333'),
  ('math-linear-equation','MATH 1314','College Algebra','math-math/1000/math-1314'),
  ('math-series-resistors','PHYS 2426','Physics for Scientists and Engineers II','phys-physics/2000/phys-2426'),
  ('math-net-force','PHYS 2425','Physics for Scientists and Engineers I','phys-physics/2000/phys-2425'),
  ('math-matrix-determinant','MATH 2318','Linear Algebra','math-math/2000/math-2318'),
  ('science-enzymes','BIOL 1406','General Biology I','biol-biology/1000/biol-1406'),
  ('science-osmosis-cell','BIOL 1406','General Biology I','biol-biology/1000/biol-1406'),
  ('science-adult-skeleton','BIOL 2401','Anatomy and Physiology I','biol-biology/2000/biol-2401'),
  ('science-artery-direction','BIOL 2402','Anatomy and Physiology II','biol-biology/2000/biol-2402'),
  ('science-diaphragm','BIOL 2402','Anatomy and Physiology II','biol-biology/2000/biol-2402'),
  ('science-alveoli-oxygen','BIOL 2402','Anatomy and Physiology II','biol-biology/2000/biol-2402'),
  ('science-ph-scale','CHEM 1312','General Chemistry II','chem-chemistry/1000/chem-1312'),
  ('science-microscope-lenses','BIOL 3401','General Microbiology','biol-biology/3000/biol-3401'),
  ('art-treble-clef','MUSI 1301','Fundamentals of Music','musi-music/1000/musi-1301'),
  ('art-relief-print','ARTS 2333','Printmaking I','arts-arts/2000/arts-2333'),
  ('art-carving-stone','ARTS 2326','Sculpture I','arts-arts/2000/arts-2326'),
  ('art-compound-meter','MUSI 1211','Music Theory I','musi-music/1000/musi-1211'),
  ('art-music-tempo','MUSI 1301','Fundamentals of Music','musi-music/1000/musi-1301'),
  ('art-one-point','ARTS 1316','Drawing I','arts-arts/1000/arts-1316'),
  ('art-photo-exposure','ARTS 2356','Photography I','arts-arts/2000/arts-2356'),
  ('art-print-scale','ARTS 2313','Design Communications I','arts-arts/2000/arts-2313')
) as course(topic_id,code,title,path)
where topic.id=course.topic_id and topic.kind='classroom';

create function sp_quiz.exercise_rules(rules jsonb, attempt_id uuid) returns jsonb
language plpgsql immutable strict set search_path='' as $$
declare
  first_seed integer:=(hashtextextended(attempt_id::text,1) & 2147483647)::integer;
  second_seed integer:=(hashtextextended(attempt_id::text,2) & 2147483647)::integer;
  third_seed integer:=(hashtextextended(attempt_id::text,3) & 2147483647)::integer;
  fourth_seed integer:=(hashtextextended(attempt_id::text,4) & 2147483647)::integer;
  a integer:=2+first_seed%8;
  b integer:=3+second_seed%11;
  c integer:=1+third_seed%8;
  d integer:=2+fourth_seed%10;
  correct integer;
  decoy integer;
  wording text:=rules->>'wording';
  pattern text:=rules->>'pattern';
begin
  if rules->>'form'<>'exercise' then return rules; end if;
  case rules->>'generator'
    when 'linear-equation' then
      correct:=2+third_seed%12;
      c:=a*correct+b;
      decoy:=correct+d;
    when 'series-resistors' then
      a:=3+first_seed%21;
      b:=3+second_seed%21;
      correct:=a+b;
      decoy:=a*b;
    when 'net-force' then
      a:=3+first_seed%24;
      correct:=a*b;
      decoy:=a+b;
    when 'matrix-determinant' then
      correct:=a*d-b*c;
      decoy:=a*d+b*c;
    when 'ph-scale' then
      a:=2+first_seed%6;
      c:=1+second_seed%5;
      b:=a+c;
      correct:=power(10,c)::integer;
      decoy:=power(10,c-1)::integer;
    when 'microscope-lenses' then
      a:=(array[5,10,15,20,25])[1+first_seed%5];
      b:=(array[4,10,20,40,60,100])[1+second_seed%6];
      correct:=a*b;
      decoy:=a+b;
    when 'music-tempo' then
      a:=(array[60,72,84,96,108,120,144,180])[1+first_seed%8];
      correct:=5*(1+second_seed%12);
      b:=a*correct/60;
      decoy:=correct+5;
    when 'photo-exposure' then
      a:=1+first_seed%10;
      correct:=2+second_seed%7;
      b:=a*correct;
      decoy:=correct+1;
    when 'print-scale' then
      a:=4*(2+first_seed%23);
      b:=(array[125,150,175,200,225,250,275,300])[1+second_seed%8];
      correct:=a*b/100;
      decoy:=correct+4;
    else
      raise exception 'Unsupported quiz exercise generator.';
  end case;
  return rules||jsonb_build_object(
    'form','fact','correct',correct::text,'decoy',decoy::text,
    'wording',replace(replace(replace(replace(wording,'{a}',a::text),'{b}',b::text),'{c}',c::text),'{d}',d::text),
    'pattern',replace(replace(replace(replace(pattern,'{a}',a::text),'{b}',b::text),'{c}',c::text),'{d}',d::text));
end $$;

revoke all on function sp_quiz.exercise_rules(jsonb,uuid) from public,anon,authenticated;

create or replace function public.sp_quiz_generation_claim() returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  a sp_quiz.attempts;
  t sp_quiz.generation_topics;
  preferred_kind text;
  recent_topics text[];
begin
  if not exists (select 1 from sp_quiz.generation_settings where singleton and enabled) then
    return null;
  end if;
  select * into a from sp_quiz.attempts
  where status='generating' and (worker_deadline is null or worker_deadline<=clock_timestamp())
  order by created_at for update skip locked limit 1;
  if a.id is null then return null; end if;

  -- Every new pick is random, with a classroom preference while both are available.
  preferred_kind:=case when random()<0.7 then 'classroom' else 'campus' end;
  select coalesce(array_agg(recent.id order by recent.created_at desc,recent.attempt_id desc),'{}')
  into recent_topics
  from (
    select past.generation_topic as id,past.created_at,past.id as attempt_id
    from sp_quiz.attempts past
    where past.user_id=a.user_id and past.team_id=a.team_id and past.prompt is not null
      and past.generation_topic is not null and past.id<>a.id
    order by past.created_at desc,past.id desc
    limit 4
  ) recent;

  select candidate.* into t
  from sp_quiz.generation_topics candidate
  cross join lateral (
    select count(*) as shown, count(distinct previous.answer) as truth_values
    from sp_quiz.attempts previous
    where previous.user_id=a.user_id and previous.generation_topic=candidate.id
      and previous.id<>a.id and previous.prompt is not null
  ) history
  where candidate.team_id=a.team_id and candidate.enabled
    and not (candidate.id=any(a.generation_rejected_topics))
    and (candidate.rules->>'form'<>'fact' or history.truth_values<2)
  order by (a.worker_deadline is not null and candidate.id=a.generation_topic) desc nulls last,
    coalesce(candidate.id=recent_topics[1],false),
    (candidate.kind=preferred_kind) desc,
    -- Randomize among eligible topics with lower odds for recent or frequent topics.
    -ln(1.0-random()) * (case when candidate.id=any(recent_topics) then 3.0 else 1.0 end)
      * (1.0+least(history.shown,8))
  limit 1;

  update sp_quiz.attempts
  set generation_topic=t.id,worker_token=gen_random_uuid(),
    worker_deadline=clock_timestamp()+interval '12 seconds'
  where id=a.id returning * into a;
  return jsonb_build_object('id',a.id,'token',a.worker_token,'team_id',a.team_id,
    'topic',case when t.id is null then null
      else to_jsonb(t)||jsonb_build_object('rules',sp_quiz.exercise_rules(t.rules,a.id)) end);
end $$;

commit;
