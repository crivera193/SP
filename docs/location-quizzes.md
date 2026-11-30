# Location quizzes — November 17, 2026

Destination: `crivera193/SP`, based on main
`1640f576d3c52625905d658ae15f09410b5f20cf`.
Adapted reference: GOTest main `025d0255ec366a3f021a320f086f278eb619f416`.
GOTest's existing files and unfinished Bluetooth work were preserved.
The owner authorized committing and pushing this checked work to SP main using
crivera193 on November 17.

## Capture badges and trainer cards

The winning player earns a permanent animated landmark badge the first time they take a stop. Recapturing updates the stop’s player credit. Earlier recorded captures qualify, including when another team now owns the stop. Each stop card links the credited trainer’s current handle to a read-only profile showing their team-colored hat, editable academic major, trainer level and collected location badges. A player who has yet to choose a username appears under a generated handle. Public trainer cards are available to signed-in players and omit account email, private stats and edit controls.

## Football quizzes and trainer profiles · November 29, 2026

All enabled stops use shared Supabase health. With the standard configuration, each starts at 100 HP. Each of four correct kicks removes 6.25 HP. Wrong answers, misses and 15-second timeouts deal zero damage. Partial damage carries across attackers. The final damaging kick captures the stop for the attacker’s permanent team, restores full health and ends that attack. Players cannot attack their own stop. Supabase snapshots the rules when the attack starts and enforces a ten-minute cooldown per player and stop from the final question or an earlier capture. Closing the app retains both the result and the cooldown. The result card shows the goal letter and selected answer on separate lines.

New football-capable clients request four labeled goals. The existing Ollama worker generates its vetted statement using the player's topic. SP snapshots the exact claimed rules, turns the answer into a blank and shuffles four distinct choices. The correct goal stays private. Existing binary attempts retain their original format. Configure extra text distractors in `sp_quiz.choice_distractors`; numerical exercises use distinct numeric alternatives.

Each stop offers four generated questions per round. Supabase snapshots the length from `sp_quiz.progression_settings.questions_per_round` at entry. An answered kick unlocks **Next question** immediately, including after a miss. The last result starts a ten-minute cooldown for that player at that stop. Reopening an unfinished round resumes its current question or result. Advancement requires the same player, an answered predecessor, the current stop revision and a fresh in-range fix. Retries return the same successor. The updated app retires an unanswered binary question when entering that stop, preserving historical records and scores. The round endpoint is added by `20261129020000_sp_football_rounds.sql`.

Opening an eligible football attempt freezes its wind, wet mass, kick level and XP rates. The higher of the trainer's XP level and existing nearby-friend level sets kick difficulty. Level 1 is calm and dry. The default weather ceiling at level 20 is 11 m/s crosswind and 12% added mass. Read the wind arrow, choose a letter, then swipe from the ball. A longer upward swipe supplies baseline power. Forward motion over the final 120 ms adds a capped flick boost. Pausing at the tip removes that boost. A hook ending to the right or left bends the ball in that direction. The signed area between the stroke and its chord determines bend, with a dead zone for finger jitter. The client sends the resulting bounded two-axis impulse; its curved flight arrives at exactly the crossing computed by SP’s existing kick RPC. The meter and dotted guide use the same gesture calculation as release. Each released legal kick commits one answer, including a miss. The server recalculates the trajectory and returns the saved result on an identical retry.

Football XP starts with the first football attempt. Historical True/False receipts keep their original team awards. SP retains its proximity gate and team scoreboard. Shared stop health now determines ownership. GOTest's trainer defaults give 25 XP for a correct kick and another 100 XP when that kick changes ownership to the player's team, including an initial claim. Each question has its own receipt and XP award. Twenty XP thresholds start at `100 × (level − 1)²`. The profile provides a revision-checked username, display name, bio, six preset avatars, ranks and milestones. Settings, thresholds and reward records are in SP's private quiz schema. The additive rollout migration is `20261129010000_sp_football_quiz.sql`.

The flight model uses gravity and wind-relative drag linearized at a representative flight speed. A wet ball receives less launch velocity for the same swipe impulse. Wet mass is a game tuning parameter. A mechanical kicking study measured shorter ranges with aerodynamic drag. Water-uptake measurements on association footballs show why construction matters and do not establish an American-football rain coefficient. [Mechanical field-goal study](https://www.physics.unl.edu/~tgay/publications/Pfeifer%20et%20al.%20-%202018%20-%20Investigation%20of%20toppling%20ball%20flight%20in%20American%20.pdf) · [Water-uptake study](https://link.springer.com/article/10.1007/s12283-025-00521-8)

The illustrated dusk stadium is an original generated backdrop. The field, ball, weather and aiming guide are rendered in Flame. Letters match the goals and choices. Wind has a direction and a numerical speed. The aiming guide and power meter give separate feedback while dragging. [EA kicking controls](https://help.ea.com/en/articles/ea-sports-college-football/passing-and-catching/) · [Microsoft gameplay cue guidance](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/103)

## Behavior

November 18 revision (backend applied; phone verification in progress): correct answers award **1 point below
level 10** and **2 points from level 10 onward**, capped at 2. The owner selected
team/location awards. `sp_quiz.scores.points` determines ownership and scoreboard
bars; `correct` preserves the raw correct-answer count. Historical scores start
with points equal to their original counts. Existing answered attempts retain
their original awards; retries return their saved `awarded_points` and
`reward_level`, even after a rule or level changes. New answers use the current
server-confirmed level/settings. Wrong answers award zero. Cooldowns and proximity
checks remain in effect.

`20261118010000_sp_bluetooth_contacts.sql` and
`20261118011000_sp_level_quiz_points.sql` were applied together once to SP2.0 on
November 18, before installing Android 12072. Do not replay them. Live account
reads confirmed the weighted-score catalog contract; old scores/attempt digests
were preserved. Level time comes
only from matched saved-friend contact reports; see
[nearby-players.md](nearby-players.md). Isolated PostgreSQL checks and the two-point
phone-layout widget check passed. The latter uses synthetic data, with its actual
render at `output/quizzes/weighted-score-390x844.png`; it is not a native phone capture.

The following describes the previously deployed one-point quiz behavior.

Locations open **A. True / B. False** quizzes. The current database-authored
placeholder is “Question:True or False”. Correct answers add one to that location's
team total; incorrect answers add nothing. Both owning and opposing teams may
play. Repeat play uses each location's editable cooldown, initially **600 seconds**
after an answer. Ties favor the team that reached that score first. Server locks,
canonical SP membership and idempotent receipts prevent duplicate awards.

`sp_quiz.locations` owns positions, animation types, art offsets, availability,
radii and cooldowns. Questions and immutable dealt answers remain private.
Team presentation comes from SP's existing catalog. The app refreshes locations
on entry, foreground return, quiz return and every five foreground seconds;
backend failure shows an explicit notice rather than invented gameplay data.

The existing raw foreground GPS stream independently switches each location
between a diamond and its horse/plant/cats. Initial settings retain **25 m entry /
40 m exit**, three seconds of distinct provider evidence, at most 15 m reported
uncertainty and at most 10 seconds of fix age. Tapping opens the quiz only after
confirmed proximity entry with a fresh eligible fix, rechecked at tap time.
Outside diamonds cannot open it. Taps do not control revelation.
Departure or unavailable GPS restores diamonds. The owner's
team hue applies to both forms, retaining Lottie shading and dark details.

## Computer Science (EIEAB)

The local EIEAB migration adds a quiz on the mapped pedestrian path north of
the [Interdisciplinary Engineering & Academic Building](https://www.utrgv.edu/cecs/departments/csci/ta-center/index.htm).
It uses the existing placeholder question and the same GPS, tap, scoring and
cooldown rules as other landmarks. The outdoor anchor comes from the bundled
campus map over OpenStreetMap way 1361378090.

The nearby marker uses Richard Sahala Hartanto's
[Walking Duck](https://lottiefiles.com/free-animation/walking-duck-jA9wVMhdgK).
The bundled JSON is the animation from the original dotLottie download. Its
Lottie Simple License is in `assets/animations/animals/walking-duck.LICENSE.txt`.
The catalog uses the app's advertised animations to keep the original markers
available to older builds and send EIEAB to builds that can render the duck.

The migration remains local. Isolated PostgreSQL checks cover both catalogs and
EIEAB's proximity, scoring and cooldown. The 390×844 Flutter widget test
checks the diamond and duck, team tint, taps and departure with synthetic GPS.
The outdoor anchor still needs an on-campus GPS check.

## On-demand questions and the Windows worker

The November 23 migrations add on-demand generation and the initial editable,
source-linked topics. They leave generation disabled until
`sp_quiz.generation_settings.enabled` is enabled in the intended backend.
For local testing, apply them to the SP test database and enable generation
there. The app continues to use SP's original quiz RPCs and server scoring.

Supabase reads the account's saved team and keeps one pending attempt per
eligible quiz. A private Realtime notification wakes the worker. It claims the
attempt with a lease, generates and checks a short True/False statement,
then commits the question and answer. Supabase broadcasts the player payload on
the account's private channel. The existing quiz reads the same saved attempt
if it misses the notification. Scoring and the answer key stay in Supabase.

Publish the worker from the SP root with the .NET SDK.

```powershell
dotnet publish tool/sp-quiz-worker/SpQuizWorker.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o tmp/sp-quiz-worker-service
```

Create `worker.private.json` beside the published executable. Use the
intended Supabase API URL and API key, a server-only service-role JWT,
absolute paths to the standalone Ollama executable and its installed models,
an available loopback port and the Ollama model tag.

```json
{
  "supabase_url": "http://127.0.0.1:54481",
  "supabase_key": "<local API key>",
  "worker_token": "<local service-role JWT>",
  "ollama_executable": "C:/path/to/ollama.exe",
  "ollama_models": "C:/path/to/models",
  "ollama_port": 11659,
  "model": "qwen3:8b"
}
```

Manage the service from an administrator PowerShell at the SP root.

```powershell
& .\tool\sp-quiz-worker\service.ps1 -Action Install -Package .\tmp\sp-quiz-worker-service
sc.exe qc SpQuizWorker
sc.exe qfailure SpQuizWorker
& .\tool\sp-quiz-worker\service.ps1 -Action Uninstall
```

The service starts automatically before sign-in, runs under LocalService and
logs to Event Viewer's Application log as **SP Quiz Worker**. It starts and
supervises a dedicated loopback Ollama instance and keeps the model resident.
Windows restarts the worker after an unexpected exit. A recovered worker can
claim an expired attempt lease, while Supabase accepts a single result.
An Android test build can set `SP_QUIZ_MEASURE=true` to log the interval
from the quiz tap handler to the first Flutter frame containing the question.

The November 23 local test used SP Android build 12091 in Android Studio's
`SP_Walking_Crash_API36_1` emulator. The initial quiz rendered in 456 ms.
After at least 7,205 seconds without a new quiz attempt, the same worker
and resident Ollama process rendered a fresh quiz in 310 ms. The app
submitted False and local Supabase saved a correct answer worth one point.
This run used the published worker executable in a terminal session.

On November 23 the generation schema and nine topics were applied to the
production SP Supabase project, and Android release 12093 was installed on the
Galaxy. The release signals support for pending questions. Production
generation is enabled for every account on a compatible client. Older clients
keep the existing quiz path until updated.

The installed Windows service started before interactive sign-in after the
authorized reboot and reconnected to production. A production QA request was
ready in 854 ms at the API, while the first request took over 22 seconds after a
timeout. A request during a worker-only network interruption recovered on the
same attempt and retained the same question on retry. A separate queued
request recovered on the same attempt after the worker and its Ollama process
were stopped and restarted. The production scoring checks confirmed points
for a correct answer and zero for a wrong answer. The checks rolled back
their score changes. Galaxy build 12093 opened a fresh Art and Stuff campus
question at Bronco Point and recorded an incorrect answer for zero points.
The worker generated and published it in 619 ms. That measurement covers
the worker's processing and publish call. Tap-to-render remains unverified.

The November 23 campus failure exhausted both true and false claims from
the three original Health and Science topics. The production migration
`20261123231500_sp_quiz_rotate_exhausted_topics.sql` skips exhausted facts,
tries a different eligible team topic if generation fails, and adds seven
verified Health and Science topics. The installed worker and app use the
same RPCs. The three previously failed production attempts were retried
in place and each received a new question.

## Friend positions

SP's encrypted offline friend protocol is reused. Only an accepted friend with
a proved, open Bluetooth session may supply a map position. Close or local
removal withdraws it immediately. The legacy online endpoint now checks accepted
friendship too. Offline remote-removal limits remain as documented in
[nearby-players.md](nearby-players.md).

## Applied backend

The owner authorized deployment on November 17. Applied once, through the
authenticated **crivera193** dashboard, to **bsvcnndqvjizxgnxhxkd / SProject_2.0**:

- `20261117010000_sp_location_quizzes.sql`
- `20261117011000_sp_friend_only_positions.sql`

**Do not replay them or previously applied team/friend migrations.** Migration
files retain the originally reviewed text; this record supersedes their initial
pending-status comments. No other backend or signup policy was changed.

Readback found three locations, one placeholder, private question schema and RLS,
authenticated-only quiz RPCs, and the accepted-friend predicate in the legacy GPS
query. The original **13 accounts / 6 memberships** and team-function hash were
unchanged. Actual signed-in REST calls from both existing QA accounts read the
same live scores; anonymous catalog access returned HTTP 401.

## Verification and devices

Flutter 3.47.7: analysis clean; **95 Flutter tests passed**. The local PostgreSQL
checks also passed (`node tool/check_quizzes_sql.mjs` and
`node tool/check_friends_sql.mjs`). A duplicated GPS notice discovered on the
phone was removed and covered by an additional widget test.

Both devices were updated in place to **12063**, with matching signing identity,
retained first-install identity and pulled installed APK bytes matching the fresh
builds. Native package/version/signature overrides reuse the established SP test
build scripts. No source package configuration was left modified.

- Samsung SM-S948U1: release `com.example.campus_app.spverify`, SP Bluetooth Test.
  APK SHA-256: `67d415c9b7b02d8cce29990c07563ff05e5a2dc132e104ded39f55568c87ca4b`.
  The original `com.example.campus_app` remains version 12049. The saved Art and
  Stuff membership and existing friend code were observed after the in-place
  12062 update; final 12063 changes only suppress the duplicate notice. The phone
  locked before final screen readback; no lock/security bypass was attempted.
- SP_Walking_Crash_API36_1: x86_64 debug 12063, 1080×2400.
  APK SHA-256: `46a7c7217f94ca8a8cfbbaa2111d0ccda709cc91198b9889592a618648fc46ce`.
  Fresh **simulated emulator GPS**, never phone GPS, exercised automatic horse
  entry and diamond exit, plant entry, and all three cat instances. Actual native
  views were inspected. At the exact anchor the existing avatar overlaps artwork;
  this pass preserved that existing layering. A later off-anchor inspection could
  not be completed because Android UI inspection intermittently returned an empty
  hierarchy while the emulator was idle. Those attempts are not counted as passes.

The existing QA account loaded the actual live question. One correct Bronco
answer on 12062 saved **one Art and Stuff point**, showed the ten-minute cooldown,
and updated the other client's owner/color. This history was retained. Final
12063 loaded the Kitty Island quiz; False was rejected, awarded zero, and showed
its cooldown. Other locations retain zero scores. Phone GPS was untouched.

Evidence and sanitized readbacks are under ignored `output/quizzes/`:
`backend-live-20261117.json`, `final-device-install.json`, native captures and
`deployment-verification-20261117.json`. The existing Mapbox/Bluetooth Kotlin
Gradle future-compatibility warning remains.

These initial checks used emulator GPS. Physical BLE interoperability and iOS
compilation were subsequently checked below. Outdoor GPS and normal-speed
animation acceptance remain outside the observed coverage.

## Physical-phone follow-up — November 17

The owner unlocked the Android phone, made the iPhone available, and explicitly
authorized temporary simulated campus GPS. Both physical phones used synthetic
public campus coordinates; real location histories were not recorded.

Final builds are Android release **12064** (`com.example.campus_app.spverify`) and
iPhone Xcode Release **11** (`com.example.campusApp`). Both contain native source
fingerprint `883faa62d52118719d939588875b8084d420e2f855648ff6e19569cc0707c950`.
Android APK SHA-256 is
`4f70acbe841473d5c029bff6cda9475cfb2e265e312328e4b25abfca15dc8af3`.
Installed Android bytes match. Existing signatures, installation identity, SP
accounts and data were preserved; the original Android testing app remains 12049.
The iOS team/profile were retained, with profile expiry November 24. Source
Android package files were restored after the existing test-build overrides.

Observed checks:

- Android loaded the live placeholder. True added one point; reopening retained
  the cooldown and saved result. Bronco now has **two Art and Stuff points**.
  False at Monstera awarded zero. On final 12064, playing Monstera again after the
  earlier cooldown expired worked, again awarded zero for False, and started a
  new ten-minute cooldown. Its score remains zero/unclaimed.
- Before opening a verified Bluetooth session, both phones discovered the other
  with zero map positions. After mutual proof, both reported one map position.
  Actual full-map screenshots on final builds show each other's marker. Changing
  the iPhone's synthetic fix moved its Android marker.
- Closing the session on final 12064 withdrew its marker immediately; iPhone 11
  subsequently reported zero map positions. Removing the dedicated test friend
  through normal Friends UI left it detectable but communication locked, with
  zero map positions and no opening control on Android.
- Automatic proximity entry was observed on the physical phone. Removing the
  GPS override restored outside-proximity diamonds without a marker tap.

The first physical run exposed GPS stalls: an outstanding packet ACK blocked
newer position data, and the original six-second GPS lifetime was tight for a
four-second Bluetooth refresh plus transfer/retry. The GPS queue now supersedes
its older pending position with the latest fix or GPS-loss update. The encrypted
proof, packet format, replay checks and reliable close/hello behavior remain.
A regression test failed before the fix and passed after it, including GPS loss
while ACKs are withheld. Analysis is clean and **96 Flutter tests passed**.

SP's existing live `fix_s` setting was tuned to **12 seconds**; heartbeat remains
four seconds and accuracy remains 40 m. Only that settings row changed. Existing
prepared clients load it through normal Friends refresh or account bootstrap.
The setting change alone did not eliminate the stall; the final builds include
the queue correction too. No schema migrations were replayed.

Final map readbacks and screenshots showed sharing in both directions. Screen
inspection intermittently failed on both platforms; these samples are recorded
as unavailable, not passes. This is a focused two-phone check, not uninterrupted
long-duration/range or crowd validation. Wi-Fi/cellular stayed in their existing
states for this pass; the earlier physical offline checks and current no-network
protocol tests are separate evidence. Outdoor walking GPS, same-platform pairs
and fresh physical airplane-mode testing remain unverified.

Cleanup removed both GPS overrides, restored Android's shell mock-location mode
to default, stopped test discovery, and returned the dedicated QA friendship to
its initial removed state. iPhone's normal account bootstrap synchronized that
removal. No accounts, memberships, scores or saves were reset. These checks
completed before the owner authorized Git publication to SP main.

Current evidence is in ignored `output/quizzes/physical-testing-20261117.json`,
`physical-gps-build-install.json`, `physical-gps-steady-12064.json`,
`phone-12064-verified-map.png`, `iphone-11-verified-map.png`,
`phone-12064-quiz-repeat.png`, `phone-12064-nonfriend-blocked.png` and
`gps-freshness-12s.jpg`. Earlier 12063/10 readbacks are retained as historical
evidence, including the failed timing-only attempt.

## Subsequent UI revision

The question and True/False answers now precede a horizontal team-color bar chart.
Bars scale to the highest score; zero scores retain empty colored tracks. The
map GPS status banner and automatic
arrival card are removed; point taps and location eligibility checks remain.
The Bluetooth introductory blurb and the Friends paragraph above the friend code
are removed, as clarified by the owner. The Friends display/copy widget check passed.

Analysis and all 96 Flutter tests passed for publication. Android emulator
build 12065 was installed in place and inspected at 1080×2400 with live SP quiz
data: question first, all three team bars and no arrival popup. The later Bluetooth
wording correction passed the panel's enable/disable widget check. No answers
were submitted during this UI preview. Native
captures are `output/quizzes/quiz-layout-native-12065.png`,
`map-no-gps-popups-12065.png`. The older `bluetooth-wording-12065.png` capture
predates removal of the blurb.
The physical phone apps were not updated in this pass. The owner authorized
committing and pushing all remaining updates to SP main on November 17.

The owner subsequently requested the placeholder text replacement above. It was
applied live to `sp_quiz.questions` on November 17 (question version 2). Unanswered
attempts containing the previous wording were retired so reopening loads the new
text; answered history, cooldowns, scores and ownership were preserved. The quiz
display widget check passed with the updated prompt.

The subsequent proximity-only opening change passed analysis and all seven
location quiz tests, including outside, nearby, lost eligibility and exit taps.
Android emulator build 12066 (1080×2400, synthetic campus GPS) was installed in
place: tapping Kitty Island's outside diamond kept the map open; entering its
proximity and tapping its cat opened the quiz. No answers were submitted.
Captures are `output/quizzes/proximity-outside-12066.png` and
`proximity-inside-quiz-12066.png`; artifact identity and signing checks are in
`output/quizzes/proximity-open-install.json`. Physical phones were not updated.

The owner's subsequent highlighted-text correction removes the tie explanation
and location description from the quiz display. Analysis and all seven quiz
tests passed. Emulator build 12067 was inspected at 1080×2400; screenshots are
`output/quizzes/quiz-cleaned-12067.png` and `bluetooth-modal-12067.png`.
