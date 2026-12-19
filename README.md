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

## Today’s Workout

Add the stdio MCP server to your agent client. For Codex, run this from the
Workouts checkout.

```sh
codex mcp add workouts -- "$(command -v node)" "$PWD/scripts/workouts_mcp.mjs"
```

`set_todays_workout` accepts a workout name and ordered blocks with exercise
doses. The tool declares the full JSON schema. Each exercise takes either
`reps` or `durationSeconds` per set, with optional `sets`, `eachSide`,
`restSeconds`, `weightKg` for rep-based exercises, `equipment`, and `cues`.
`get_todays_workout` reads the current draft.

The server can queue a workout while the app is closed. It uses the Mac’s
local date and replaces the current draft with each different submission.
Open **Library → Today’s Workout** to review it. **Start workout** saves it
as a template and opens a regular workout session.

## Features

- **History**: Review past workout sessions and cardio
- **Library**: Heart-rate zones, workout templates, goals, and other training context
- **Settings**: Sync, Apple Health, and app configuration
