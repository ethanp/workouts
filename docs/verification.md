# Workouts verification

All paths below are relative to Flutter/workouts. The product guide describes current behavior. README supplies the purpose and product constraints. The earlier designs in cursor-design-docs describe proposals. The current tab destinations, native integrations and reachable controls take precedence. The pending library choices come from plans/positivity.md.

## Observed

Ran these commands in the Workouts checkout. The first passed 63 checks. The second passed 10 render tests.

```sh
flutter test --no-pub test/balance/balance_boundaries_test.dart test/today/draft_review_test.dart test/session_ending/left_open_sessions_test.dart test/cardio/heart_rate_zones_test.dart test/active_session/set_marked_on_watch_test.dart
RENDER_DIR=/tmp/workouts-guide flutter test --no-pub --update-goldens test/program/readme_screenshots_test.dart test/progress/progress_rendered_screens_test.dart
```

The tested outcomes include a library copy surviving Today edits, queued edits and cancellation, late replies after start, the day 20/21 change in load, the four-week boundary, missing cardio readings, the 30-second gap cap, recovery of old sessions with logs, delayed Watch marks and undo. Watch checks exercised the receiving code with simulated input.

The README renderer wrote today, progress, program and session-ending directly to screenshots using person A from test/support/made_up_people.dart at 390 × 844 logical pixels. The second renderer supplied the following additional complete views. Copy the PNGs from the render directory into screenshots using these names.

| Render | Guide file |
| --- | --- |
| phone_none.png | empty-progress.png |
| phone_runs_and_gaps.png | cardio-gaps.png |
| mac_a_strength.png | strength-mac.png |

Reviewed the original eight images, including the Mac window at 1100 × 800 logical pixels. Checked the block actions and fixed Start row, blank-history import prompt, missing-data legend, 60% goal and 140 lb suggestion against the captions. Dates can move when rerendered.

## Physical freedom

The whole suite passed on December 24, 2026, 393 tests, with the two README capture tests skipped as designed. `flutter analyze` was clean.

| Behavior | Check |
| --- | --- |
| One question a day, mixed days apart, five-minute minimum, skip is not evidence, four-week boundary, overnight pairs, hiding | progress/physical_freedom_test.dart, on phone and Mac sizes |
| Recent walks and runs are added without asking for access or deleting, a deleted walk stays deleted, failures are silent, a failed full sync can be retried, a full sync waits for the refresh | cardio/recent_outings_refresh_test.dart, with a stand-in for Apple Health. Undoing the retry fix or the seen-outings memory makes its test fail. |
| Every posture and mobility measure has one guide that explains exactly the answers offered, and one guide opens at a time | progress/physical_freedom_test.dart |
| A correction leaves the baseline alone | progress/body_records_repository_test.dart |
| Stored walks fall on local days | real_data/stored_records_real_data_test.dart |

Source: balance/physical_freedom.dart, features/progress/physical_freedom_screen.dart, features/progress/ankle_question.dart, features/cardio/recent_outings.dart, features/cardio/cardio_import_controller.dart.

On the server, `freedom_observations` exists with the app role's write access and is published. The deployed sync configuration matches db/powersync.yaml. No answer has yet travelled between two devices.

The guide setups follow common wall, seated and weight-bearing lunge tests. The 45° landmark is a coaching convention, not a clinical cutoff.

Rerender with `RENDER_DIR=<dir> flutter test test/progress`. Copy phone_follow_up.png to ankle-question.png, phone_freedom.png to physical-freedom.png and "phone_none_physical freedom.png" to mobility-checks.png. phone_none.png, phone_runs_and_gaps.png and mac_a_strength.png were refreshed at the same time.

## Running

| Behavior | Check |
| --- | --- |
| Which step comes next, the day limits, reasons against running | balance/run_plan_test.dart, and real_data/stored_records_real_data_test.dart on stored runs |
| The card in each state of Today | today/today_screen_test.dart |
| What is offered to Apple's Workout app, once per plan, and the card for each answer about access | running/run_in_apple_workout_test.dart, with a stand-in for the iPhone |
| The permission prompt, and the run staying scheduled across launches without being added twice | By hand in the iPhone Simulator, from the AppleWorkoutApp log |
| The run appearing on the Watch, its alerts and the recorded run | Not yet tried on a wrist |

Source: balance/run_plan.dart, features/today/run_plan_card.dart, features/running/run_in_apple_workout.dart, services/apple_workout_app.dart, repo ios/Runner/AppleWorkoutApp.swift.

## Source map and additional checks

The full suite ran for Physical freedom. The first pass ran only the commands under Observed. Other tests here are pointers for focused follow-up. Paths under test are relative to test/. Paths under lib are relative to lib/.

| Topic | Source under lib unless noted | Behavioral check |
| --- | --- | --- |
| Purpose, destinations and empty states | app/workouts_home.dart, features/program/program_section.dart, features/progress/progress_screen.dart | program/program_screen_test.dart, progress/progress_screen_test.dart |
| Requests and return to Today | features/today/today_state.dart, features/workout_generation/workout_generation_provider.dart, services/context_builder.dart, services/llm/llm_workout_prompt.dart | today/today_screen_test.dart, today/session_build_test.dart, today/session_limits_test.dart |
| Health log sent to the coach | features/workout_generation/symptom_log.dart, services/llm/llm_workout_prompt.dart | coach/symptom_log_test.dart. The coach's use of it was not exercised live. |
| Coach-judged run suggestion | features/running/run_plan_provider.dart, services/llm/llm_run_prompt.dart, balance/run_plan.dart | running/run_coach_test.dart, balance/run_plan_test.dart. The live coach's answers were not exercised. |
| Edits, identity and replacement | features/today/session_draft.dart, features/today/draft_review_provider.dart, services/repositories/templates/template_repository_powersync.dart | today/session_draft_test.dart, today/draft_review_test.dart, templates/template_storage_test.dart |
| Library and agent | features/library, features/goals, services/repositories/library_exercise_store.dart, agent_api, repo scripts/workouts_mcp.mjs | exercise_library/agent_api_exercise_routes_test.dart, today/coach_briefing_test.dart, program/agent_api_background_note_routes_test.dart, exercise_library/exercise_usual_sets_test.dart, templates/workout_template_edit_test.dart, templates/template_deletion_test.dart |
| Sets, rounds, rest and cues | features/active_session/exercise, services/repositories/session/session_exercise_store.dart, models/warmup_sets.dart | active_session/planned_sets_test.dart, active_session/exercise_interval_timer_test.dart, active_session/exercise_chat_cues_test.dart, active_session/swap_exercise_test.dart. Swap in round two and inspect round one for log removal. |
| Swapping a block of the open session | agent_api/agent_api_session_routes.dart, services/repositories/session/session_block_swap.dart, repo scripts/workouts_mcp.mjs | active_session/session_block_swap_test.dart |
| Automatic iPhone installs wait for an open workout | repo scripts/wait_for_open_workout.sh, called for by the Workbench feedback session prompt | Run by hand against an open workout, a finished one and an unreachable server |
| Handoff and recovery | features/active_session/active_session_provider.dart, features/active_session/current_exercise.dart, services/repositories/session/session_repository_powersync.dart, repo ios/WorkoutsWatch Watch App/WorkoutManager.swift | active_session/active_session_sync_test.dart, active_session/set_marked_on_watch_test.dart, session_ending/left_open_sessions_test.dart |
| Training mix, loads and verdicts | balance, models/equipment_weights.dart, features/body_check_in, features/progress | balance/balance_boundaries_test.dart, balance/made_up_people_answers_test.dart, progress/body_records_repository_test.dart |
| History, chart windows and efforts | features/history/charts, features/history/activity_list, features/active_session/session_detail, models/hr_zone_time.dart, models/cardio_session_verdict.dart | progress/trailing_seven_day_totals_test.dart, progress/outdoor_run_trends_test.dart, cardio/heart_rate_zones_test.dart, cardio/same_type_comparison_test.dart |
| Import, settings and recovery | features/cardio/cardio_import_controller.dart, features/cardio/cardio_metrics_backfill.dart, services/repositories/cardio_import.dart, features/settings, repo ios/Runner/HealthKitBridge.swift | cardio/cardio_import_payload_test.dart, cardio/cardio_workout_fingerprint_test.dart. Compare an empty listing with a nonempty listing missing a stored ID. |

## Remaining gaps

Source tracing supports the platform paths and unexercised branches. On 2026-12-29 the coach's instructions were tried live with six requests (gym, gym with a tired back, open at home, kettlebells at home, a stretch for a stiff back): gym requests kept loaded lifts in every sample. That is a sample, not a guarantee. In the earlier pass no real Health data, live coach, running agent server, paired Watch, notification delivery, offline replay across devices or destructive reset was exercised. In particular, check whether Health retains a Watch recording after discard on paired hardware, and verify which Health controls function on Mac. The captures are widget renders. Active logging, Settings, native permission prompts and Watch pages were reviewed in source only.
