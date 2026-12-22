# Workouts redesign

The shared spec for everyone building this. One file per concern, one owner
per file. Read all of it before you start.

## Why

I want to live long in a body that is comfortable and capable, and have the
peace of mind that I am taking care of it: good posture, a healthy spine, no
achiness, a strong core, balance and agility, and still running fairly easily
when I am old. No single kind of training covers that. Working out the right
mix is the app's job, not mine.

Test for every decision: after using this, do I know what to do next without
thinking about the plan, and can I tell whether it is working?

The why narrows as the day does. Overall it is being healthy. Once I have said
what I am after today, the why is to focus that down to today's exact plan. So
after a request, everything on the screen serves settling the plan: what
exactly will I do, and is each part right for me today?

- Hide the balancing. One session and one plain sentence about why.
- Start with today. Results, not attendance. No streaks, no scolding.
- Make coming back after weeks away easy.
- The app runs the session; the Watch records cardio. Neither duplicates the other.
- Beyond logging sets, ask only for a few words before a session and one tap after.

## Rules that must never break

1. **Today's workout is never created without a free-text request from the
   person.** Not on launch, not by a default, not by a button that skips the
   text. A blank or whitespace request creates nothing, in the UI, in the
   repository and in the agent API.
2. **Nothing deletes saved sessions, exercises or library templates.** There is
   no automatic reset. The phone still runs an older build that erases all
   workout data when it syncs a template whose id starts with
   `seed-template-` and is not `seed-template-full-gym-session-0001`, or a seed
   block exercise whose `planned_sets` lacks `weightKg`. So never create another
   `seed-template-` id anywhere, and never rename that one.
3. A cardio workout is counted once and is never part of a session. No Zone 2,
   post-cardio cooldown or sauna block in any template or generated session.
   A standalone mobility session may have its own stretches. Old sessions that
   contain such blocks are left as they are; those blocks count toward no kind.
4. Zone minutes come from recorded heart rate. Missing heart rate is shown as
   missing, never as zero.
5. A suggested weight always shows the past sets it came from and never edits a
   template by itself.
6. How the body feels sits beside training. Never claim one caused the other.
7. Too little history says so instead of showing a trend.
8. The repo is public. No medical details, no real names, no real personal
   numbers in code, tests, docs or screenshots. Test people are made up.

## Vocabulary

Session, block, exercise, set. **Request**: the free text the person types.
**Reason**: the one sentence shown with the session. **Mix**: the five
`TrainingKind`s. **Looks after**: an exercise's `CareArea`s. **Check-in**:
an answer to "Anything bothering you?" (`BodyCheckIn`). **Self-check**: the
occasional movement test (`MovementSelfCheck`). **Answer**: Comfort, Strength,
Stamina or Movement reading better, steady, worse or not enough yet.

Shared types already exist: `lib/models/training_kind.dart`, `care_area.dart`,
`body_check_in.dart`, `movement_self_check.dart`, and
`WorkoutExercise.trainingKind` / `looksAfter`. Do not rename them.

## Good week

Two gym sessions, one home session with kettlebells and clubs, short chi gong,
Pilates or balance ball work on other days (they rotate; none is owed weekly),
cardio building toward 150 Zone 2 minutes.

## Storage (migration 023)

- `exercises.training_kind TEXT NULL`, `exercises.looks_after TEXT` (JSON names).
- `workout_templates.request TEXT NULL`: the request a session was built for.
  Null means a library template. The library hides templates with a request;
  past sessions still find them.
- `todays_workout.request TEXT NOT NULL DEFAULT ''`, `todays_workout.reason TEXT NOT NULL DEFAULT ''`.
- `body_check_ins` (id, recorded_at, session_id NULL, complaints TEXT JSON, created_at, updated_at).
- `movement_self_checks` (id, recorded_at, left_leg_balance_seconds,
  right_leg_balance_seconds, deep_squat, left_shoulder_rotation,
  right_shoulder_rotation, created_at, updated_at).

`session_id` has no foreign key, so a discarded session never blocks an upload.

## Destinations

Today, Progress, Program. Settings is a gear in each header.

**Today** (what should I do now?)
- Opens with a text box: "What are you looking for today?". No workout exists
  until it is answered. Below it, this week's Zone 2 minutes against the goal.
- The answer leads. The app fills in what it leaves open with the part of the
  mix that has gone longest without attention, given location, time and the
  latest check-in.
- It produces one session with a one-line reason, such as "You asked for
  something short at home. Your shoulders are due some rotation." Main lifts
  show last time and a suggestion: "45 lb x 5, three sets. Try 50."
- Changing the words builds a different one and removes the unstarted one.
- Offline or a failed generation keeps the typed words and says what happened.
- After finishing, or on a rest day, the screen says so and asks for nothing.
- "Anything bothering you?" can be logged here on days without a session.

**During a session** keep blocks, timers, cues and swaps. The ending: what
improved, "Anything bothering you?" ("All good" is one tap; otherwise back, neck
or ankle, then how bad; ankle also side and part), then a pointer to cardio on
the Watch.

**Progress** (is it working?): four answers, then the existing charts,
calendar and list. Comfort: check-ins over time, ankle spots shown separately.
Strength: best sets on main lifts and kettlebell moves, with any set goal.
Stamina: weekly Zone 2 minutes, and running ease once there are runs.
Movement: the self-check. Tapping one opens the evidence. Outdoor running
charts appear only once there is an outdoor run. Longevity gets no score.

**Program** (how does the plan work?): the mix, goals, templates, exercises
with "why am I doing this?", and coaching context (background, influences,
locations).

## Evidence definitions

- A session counts toward every kind its logged exercises belong to. An
  exercise with no logged set does not count, and a warm-up or cooldown does not
  count beside other work.
- Sore ankle: the latest check-in has an `AnkleComplaint`. It rules out jumping,
  running and hard balance work until a later check-in has none.
- Lift suggestion: every planned working rep done at the last weight, add 5 lb
  to a barbell lift; otherwise repeat. After 3 weeks or more away, drop about
  10 percent, more for longer gaps, and say why. Kettlebells and clubs step
  between weights the location actually has.
- Answers compare the last 4 weeks with the 4 before. Below 3 data points in
  either window: not enough yet.

## The test for the whole redesign

Made-up people in `test/support/made_up_people.dart`:
- **A** and **B**: both 16 sessions in 8 weeks and 90 Zone 2 minutes a week.
  A's squat goes 95 to 135 lb and complaints fall from 5 a week to 2. B's squat
  stays at 95 and complaints stay at 5. Progress must tell them apart at a glance.
- **C** stops for ten weeks. A request on Today must yield a sensible restart
  with no mention of failure.
- **D** has only gym sessions for two weeks. An open-ended request must yield a
  home kind with one plain sentence.
- For all four, Today has no workout until a request is typed.

## Working together

- Work in `Flutter/workouts` directly. Leave changes uncommitted; run no git
  command that changes anything (no stash, checkout, reset, add, commit).
- The tree had other people's uncommitted work when this began. Keep it.
- Touch only the files you own. If you need a change elsewhere, say so in your
  final report instead of making it.
- Others edit at the same time, so `flutter analyze` may show errors in files
  you do not own. Yours must be clean.
- Codegen only through the shared script you are given; it takes turns.
- Never run `flutter run`, `flutter build` or a deploy, never contact the home
  server or its database, never take simulator screenshots, and never call the
  `workouts` MCP tools. The lead does those.
- Read `Active/AGENTS.md` and the rules it lists for the files you touch.
  Material widgets, ethan_ui chrome, dense layout, names over comments, no
  shallow wrappers, no section comments, classes over records.
- UI work is judged on rendered images at `EScreenFixture.ethansIphone` and a
  Mac window. Look at them and fix what is off before you report.

## Decided along the way

- No new library templates for the home kinds for now. Home sessions come from
  a request, built out of the exercise library.
- What a request builds is a **draft to review**, not a finished session. It
  shows the whole plan: every exercise with its sets, reps or time, weight and
  rest. The person can change one exercise directly (numbers, swap, remove,
  order, add), or say what to change in words. A change touches only what was
  asked; everything else stays exactly as it was, and what changed is marked
  and can be undone. "Start over" is separate from changing the draft.
