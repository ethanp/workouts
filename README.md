# Workouts

## Why

I want to live long in a body that is comfortable and capable, and have the
peace of mind that I am taking care of it: good posture, a healthy spine, no
achiness, a strong core, balance and agility, and still running fairly easily
when I am old. No single kind of training covers that, and working out the
right mix is the app's job, not mine.

So the app should always answer two things without my thinking about the plan:
what to do next, and whether it is working. It hides the balancing, starts
from today, counts results rather than attendance, and makes coming back after
weeks away easy.

## Three destinations

Settings is the gear in each of their headers.

- **Today**: what should I do now? Type what you are looking for and get one
  session with a plain sentence about why.
- **Progress**: is it working? Comfort, Strength, Stamina and Movement each
  read better, steady, worse or not enough yet, followed by the charts,
  calendar and history behind them.
- **Program**: how does the plan work? The mix of training kinds, what each
  looks after, then goals, templates, exercises (each
  with why you do it), and the context the coach works from.

**Today never makes a workout on its own.** There is no default, no schedule
and no button that skips the question; a blank request creates nothing. The
app fills in only what your words leave open. You can still open one of your
own templates under Program and start it.

**Cardio is recorded on the Watch.** The Watch already records heart rate, pace
and route well, so the app runs strength and movement sessions and reads cardio
from Apple Health. A cardio workout is counted once and is never a block of a
session.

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

To see Apple Watch heart rate on the Mac, start the workout on the Mac and open
Workouts on the paired iPhone, where the same session appears in a banner above
the tabs; open it from there. Open Workouts on the Watch so it can receive the start command.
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
- `workout_templates.request`: the request a session was built for. Null means
  a library template; the library hides the rest.
- `todays_workout.request` and `todays_workout.reason`: what was asked and the
  sentence shown with the session.
- `body_check_ins`: answers to "Anything bothering you?".
- `movement_self_checks`: the occasional movement test.
