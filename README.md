# Workouts

[Product guide](docs/product/PRODUCT.md) · [Screen walkthrough](docs/product/SCREENS.md)

## Why

To keep moving in healthy ways and stay positive about it, for a long life in
a body that is comfortable and capable: good posture, a healthy spine, a strong
core, balance, agility, and running fairly easily when I am old. Working out
the right mix is the app's job, so I can enjoy the movement.

Nothing here is dogma. Easy and hard efforts both do some good, no heart-rate
zone is the good or the bad one, and a day off is a day off. The app says what
was done and what it gives, never what was missed.

So the app should always answer two things without my thinking about the plan:
what to do next, and whether it is working. It hides the balancing, starts
from today, counts results rather than attendance, and makes coming back after
weeks away easy.

The why narrows as the day does. Overall it is to be healthy. Once I have said
what I am after today, it is to focus that down to today's exact plan, so
everything on Today then serves one question: what exactly will I do, and is
each part right for me today?

## Three destinations

Settings is the gear in each of their headers.

- **Today**: what should I do now? Type what you are looking for and get a
  draft of one session, with a plain sentence about why. Every exercise shows
  its sets, reps or time, weight and rest. Change one directly, or say what to
  change in words; only that part changes, it is marked, and it can be undone.
  While a session is open, running or paused, Today is the way back into it
  instead, on every device and wherever it was started.
- **Progress**: is it working? The charts come first, led by cardio points
  over 7 days, smoothed. Strength and Comfort each read better, steady, down or
  not enough yet. Physical freedom compares walks, runs and mobility with your
  own history. Then the calendar and history.
- **Program**: how does the plan work? The mix of training kinds, what each
  looks after, then goals, templates, exercises (each with why you do it), and
  the context the coach works from.

**Today never makes a workout on its own.** There is no default, no schedule
and no button that skips the question; a blank request creates nothing. The
app fills in only what your words leave open. You can still open one of your
own templates under Program and start it.

**Cardio is recorded on the Watch.** The Watch already records heart rate, pace
and route well, so the app runs strength and movement sessions and reads cardio
from Apple Health. A cardio workout is counted once and is never a block of a
session. For [running](docs/product/RUNNING.md), Today picks a walk-jog from
past runs and how the ankles felt the day after, and
Apple's Workout app on the Watch leads and records it.

**The Watch follows the session.** Swipe from the current set to its exercise,
its block and the whole session. Heart rate and its zone number stay in the
corner of every page. The current exercise is the one whose timer is running,
else the one last logged, else the next unfinished one. Complete a
set, or undo the last one, on the current set page: the iPhone logs the values
the Watch shows, starts the rest, and can stay locked. Out of reach, the set is
kept and logged when the iPhone is back. To log other values, use the iPhone or
Mac. A pause on any device pauses the Watch too, and one made while the
Watch is out of reach takes effect when it is back.

**A good week** is two gym sessions, one home session with kettlebells and
clubs, short chi gong, Pilates or balance ball work on other days, and cardio
building toward 150 cardio points. Nothing in it is owed.

## Rules that must stay true

- Today's workout exists only after a request in the person's own words. This
  holds in the UI, the repository and the agent API.
- Completed sessions, exercises and library templates stay saved until deleted.
  [Left-open sessions](docs/product/SESSION.md#finish-or-come-back-later) have separate recovery rules.
- Editing today's draft never changes the library template it came from.
- "Cardio points" means one thing on every screen: each minute of cardio earns
  points by its exact heart rate, on a straight line between the middles of the
  zones (0.5, 1, 1.25, 1.5 and 2 from Zone 1 to Zone 5). A minute at 130 bpm is
  one point; harder minutes earn more, easier ones less, and under 93 bpm
  nothing. Time spent inside Zone 2 is called Zone 2 time instead. Written
  short, `10m` is minutes and `9p` is cardio points.
- Zone minutes come from recorded heart rate. Missing heart rate reads as
  missing, never as zero.
- A suggested weight shows the past sets it came from.
- How the body feels sits beside training, and the app never claims that one
  caused the other.
- Too little history says so instead of showing a trend. Coming back after
  weeks away is never described as failure. Longevity gets no score.
- The repo is public: no real names, medical details or personal numbers in
  code, tests, docs or screenshots.

## How the app decides

See [Planning and comparison rules](docs/product/RULES.md) for the mix,
weight suggestions and verdicts. Strength and Comfort compare two four-week
periods. [Physical freedom](docs/product/FREEDOM.md) gives counts, no verdict.
[Progress](docs/product/PROGRESS.md) explains cardio points and missing data.

The made-up people in `test/support/made_up_people.dart` hold this to account.
A and B train equally often, but only A gets stronger and more comfortable, and
Progress must tell them apart at a glance. C comes back after ten weeks. D has
done only gym work.

### Screenshots

Made-up data.

| Today | Progress |
| --- | --- |
| ![Today with a session ready](screenshots/today.png) | ![Progress](screenshots/progress.png) |

| Session ending | Program |
| --- | --- |
| ![The end of a session](screenshots/session-ending.png) | ![Program](screenshots/program.png) |

Regenerate them with
`flutter test --update-goldens test/program/readme_screenshots_test.dart`.

## Stack

- **Flutter** with Material and ethan_ui
- **Riverpod** for state management
- **PowerSync** for local-first SQLite with real-time sync
- **Postgres** + **PostgREST** backend (managed in separate `infra` repo)
- **Docker compose** (also in separate `infra` repo)

## Setup

1. Copy `.env.example` to `.env` and fill in real values. Only `.env`
   is loaded at startup (see `main.dart`) and bundled as a Flutter asset.

2. Run `flutter pub get`

3. Run `flutter pub run build_runner build` (for Freezed/Riverpod codegen)

## macOS

After setup, build with `flutter build macos --release` and open
`build/macos/Build/Products/Release/Workouts.app`. The Mac app uses the
existing Workouts sync configuration.

To see Apple Watch heart rate on the Mac, start the workout on the Mac.
On the paired iPhone, open the same session from Today or the banner on
Progress or Program. Open Workouts on the Watch to receive the start command.
The iPhone records samples for that session and syncs them to the Mac.

## Agent API and MCP

While the macOS app is open it serves a loopback HTTP API (shared
`AgentApiServer` from `ethan_sync`; bearer token `AGENT_API_TOKEN` in `.env`)
over the same repositories the UI uses, so writes sync like any edit.
Add the stdio MCP server that proxies it to your agent client. For Codex, run
this from the Workouts checkout.

```sh
codex mcp add workouts -- "$(command -v node)" "$PWD/scripts/workouts_mcp.mjs"
```

The exercise library lives in the database, not in code. `list_exercises`,
`add_exercises`, `edit_exercises` and `delete_exercises` manage all of it: name,
muscle group, training kind, what it looks after, equipment and cues. An exercise
used by a template or a recorded session cannot be deleted.

Template tools: `list_templates`, `get_template`, `create_template`, `update_template`,
`edit_template`, `delete_template`, plus `set_todays_workout` / `get_todays_workout` /
`clear_todays_workout`. Today’s workout is a reference to an existing template,
shown on **Today** with the request it answers and its reason, not a separate
draft. `set_todays_workout` requires the person's own words as `request`, so an
agent cannot create one unasked.

`database_schema` and `query_database` (one read-only `SELECT`) cover everything
else.

A template is blocks of exercises. Every exercise states `restSeconds`, and
takes either `reps` or `durationSeconds` per set with optional `sets`,
`eachSide`, `weightKg`, `muscleGroup`, `equipment` and `cues`. Sets that differ (warmups,
ramping load) are given as `plannedSets`. `get_template` returns exactly what
`update_template` accepts. `edit_template` changes part of a template with
ordered operations (swap, add, move, remove or adjust one exercise or block;
see `WorkoutTemplateEdit`), all or nothing, so a small change never needs the
whole workout resent.

## Data

Schema changes are numbered SQL files in `db/migrations/`. What the balanced
plan stores:

- `exercises.training_kind` and `exercises.looks_after`: which part of the mix
  an exercise belongs to and what it looks after.
- `exercises.weight_step` and `exercises.weight_unit`: how far apart the weights are
  on its equipment (`5 kg` on a metric stack) and whether they are shown in lb or kg.
- `workout_templates.request`: the request a session was built for. Null means
  a library template; the library hides the rest.
- `todays_workout.request` and `todays_workout.reason`: what was asked and the
  sentence shown with the session.
- `body_check_ins`: answers to "Anything bothering you?", as typed, the
  complaints read from them and the quick-do swaps.
- `quick_do_marks`: quick-dos marked done.
- `freedom_observations`: ankle answers and posture and mobility checks, one per
  check, day and phase.
- `movement_self_checks`: results of the retired movement test, read-only.
