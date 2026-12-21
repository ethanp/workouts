# Workouts

Personal workout tracker with local-first sync.

### Screenshots

![History charts](screenshots/history-charts.png)

![History list](screenshots/history.png)

![History calendar](screenshots/history-calendar.png)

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
the same in-progress workout in **History → List** in Workouts on the paired
iPhone. Open Workouts on the Watch so it can receive the start command.
The iPhone records samples for that session and syncs them to the Mac.

## Agent API and MCP

While the macOS app is open it serves a loopback HTTP API (shared
`AgentApiServer` from `ethan_sync`; bearer token `AGENT_API_TOKEN` in `.env`)
over the same template repository the UI uses, so writes sync like any edit.
Add the stdio MCP server that proxies it to your agent client. For Codex, run
this from the Workouts checkout.

```sh
codex mcp add workouts -- "$(command -v node)" "$PWD/scripts/workouts_mcp.mjs"
```

Tools: `list_templates`, `get_template`, `create_template`, `update_template`,
`edit_template`, `delete_template`, plus `set_todays_workout` / `get_todays_workout` /
`clear_todays_workout`. Today’s Workout is a reference to an existing template,
shown under **Library → Today’s Workout**, not a separate draft.

A template is blocks of exercises. Every exercise states `restSeconds`, and
takes either `reps` or `durationSeconds` per set with optional `sets`,
`eachSide`, `weightKg`, `equipment` and `cues`. Sets that differ (warmups,
ramping load) are given as `plannedSets`. `get_template` returns exactly what
`update_template` accepts. `edit_template` changes part of a template with
ordered operations (swap, add, move, remove or adjust one exercise or block;
see `WorkoutTemplateEdit`), all or nothing, so a small change never needs the
whole workout resent.

## Features

- **History**: Review past workout sessions and cardio
- **Library**: Heart-rate zones, workout templates, goals, and other training context
- **Settings**: Sync, Apple Health, and app configuration
