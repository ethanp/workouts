# Positivity: what is left

A new agent can resume from this file alone. Tick an item only once it is
checked. Delete this file when everything is done, after moving anything
lasting into README.md.

## How to work here

- Open `~/code/my-code/Active` and read `AGENTS.md`. The app is `Flutter/workouts`.
- Leave work uncommitted. Never deploy to the phone, or ask about it.
- This repo is public: no health details, real numbers or real names.
- Generate code with `flutter pub run build_runner build`. Check with
  `flutter analyze` and `flutter test`. Render screens to PNG with
  `flutter test <file> --dart-define=RENDER_DIR=<folder outside the app>`,
  using the made-up people in `test/support/made_up_people.dart`.
- Then refresh the open apps:
  `../workbench/scripts/workbench run restart workouts --macos` and `--meSim`.

## 1. The tone (stopped partway; look for half-edited files first)

The why is keeping healthy movement and a positive attitude. Not dogmatic. No
zone is good or bad: easy and hard effort both count for something. Say what
was done and what it gives, never what was missed.

- [x] Check `git diff` for half-finished edits, and finish or fix them
- [x] README "Why" says this
- [x] Elliptical (cardio session) screen
- [x] Progress
- [x] Program
- [x] AI coach prompts (`lib/services/llm/`, `lib/services/context_builder.dart`)
- [x] Zone 2 counts the past 7 days and is labelled "past 7 days", not "this week"
- [x] Look at phone and Mac renders
- [x] Analyze, full tests, refresh both running apps
- [x] Fairer wording for easy efforts
- [x] Dates such as "Last Friday" in Workouts and Books
- [x] Days ahead read "Tomorrow", then "This Tuesday" for the next 7 days
      (`relativeDayOrDate` in `ethan_utils`)

## 2. Comfort check-in

- [x] Progress > Comfort asks "Anything bothering you?" on the page it opens,
      and the empty card says what to do

## 3. Follow-ups

- [x] Workbench installs over an app instead of uninstalling it first
      (`deploy.rb`, `devicectl`). Tested against a fake phone only; the next
      real install is the proof, including that Apple Health access survives
- [x] An exercise added by hand comes with its sets, reps, weight and rest
      from last time (`LibraryExerciseStore.withUsualSets`), so nothing new is
      stored
- [x] "Polarization" and "Aerobic load" are in plain words everywhere
- [x] Tapping Finish over an hour after the last set ends the session at that
      set (`LeftOpenSessions.endWhenFinishedAt`)
- [x] Workbench: 13 failing tests. Stocks: 3. All were old: screenshots from
      before the gradient theme, and a check for names that large text drops
- [x] Trim the Today tests: read through, nothing cut. Each checks something
      different
- [x] The simulator runs a build made after the error-report change
- [ ] Drop the empty `exercises.benefits` column. Blocked: only after the phone
      has the new version, because the old one still writes it

## 4. Waiting on Ethan (do not act)

- Allow Apple Health on the phone: Settings > "Sync from Apple Health"
- Whether to delete the empty template "At-home Warmup + Barbell Legs + Gym
  Strength + Zone 2"
- Whether to remove two pulling lifts from the library (asked in the project chat)

## Notes for whoever picks this up

(newest first)

- Tone edits are in: `ZoneTwoWeek.endingOn`, `StaminaContribution`, the verdict
  "Worse" now reads "Down", and `PolarizationWeek` (which told people to
  minimize a "gray zone") is deleted.
