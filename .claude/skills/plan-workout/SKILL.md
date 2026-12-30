---
name: plan-workout
description: >-
  Plan Ethan's workout from the goals, influences, equipment and history in the
  Workouts app, then create it there through the workouts MCP server. Use every
  time Ethan asks for a workout, what to train today, a change to today's plan,
  or what to do next for their fitness goals, even when the message only
  mentions how their body feels.
---

# Plan a workout

The goals in the app, in priority order, decide what the session is. Its
influences, equipment and history decide how. How the body feels today adjusts
the exercises and the dose; it never becomes the theme. "My back is tired"
means a goal-driven session that is easy on the back, not a back session.

Read all of it fresh each time. Do not plan from memory or from an earlier
conversation: goals, notes and loads change in the app.

## 1. Read

- `get_planning_context` with Ethan's own words: hard exclusions, places and
  equipment, how long ago each kind of training was, body check-in, health log,
  loads with the last sets, cardio, past sessions, goals, influences, saved
  workouts and exercise names. Its order is not a ranking of what matters.
  Without a health log section, use the health MCP server: `list_symptoms`
  since two weeks ago, and `read_records` on `conditions`.
- `list_exercises` for cues, equipment and sides of the ones you may use.
- `get_todays_workout`. If one is set and unstarted, change it with
  `edit_template` unless they want a different session.
- `query_database` only for what is still missing, such as every set of the
  last few sessions or repeated knee-to-wall readings in `freedom_observations`.

If the API is unreachable, open the Mac app: `open -g -a /Applications/workouts.app`.
If `get_planning_context` is missing or fails, read `list_goals` and query
`background_notes`, `training_influences`, `training_locations`,
`session_set_logs`, `body_check_ins` and `cardio_workouts`.

## 2. Decide, in this order

1. **Exclusions.** Avoid, injury and medical notes rule exercises out. Check
   every exercise and every cue against them, stored cues included. Only what
   an active note says counts: a limit they have lifted stays lifted. Train that
   area like the rest, starting light and adding load step by step.
2. **The request.** A place, a length or a kind of training they name stands.
3. **Goals.** For each active goal, highest priority first, note the evidence
   of where it stands and what would move it. Give the priority 1 goals the
   first claim on time. Goals at the same priority: favor the one furthest
   behind or longest untouched. Prefer exercises that serve several goals.
   Lower goals get what is left, not nothing for weeks on end.
4. **The week.** Look at the last 7 to 14 days. Avoid repeating what was just
   trained hard, and bring back a kind of training or movement pattern that has
   gone missing.
5. **Influences.** Let their principles shape selection, loading, order and
   cues. Where two disagree, such as adding weight every session against
   staying submaximal, choose by the goals and recent results, and say which.
6. **Today's body.** Swap or lighten what would aggravate a complaint, and keep
   the goal the exercise served: a split squat for a hinge, a supported row for
   a bent-over one. Stiffness that stretching has not eased is a reason to add
   strength around the joint. An ankle complaint rules out jumping, running and
   hard balance.

**Loads.** Use the suggested load or lighter, never heavier. Repeat a weight
until every planned rep is done. Start a new lift at the empty bar or the
lightest weight. Weights must exist on the equipment.

**Length.** 30 to 50 minutes unless they say otherwise. Set each block's
`targetSeconds` from setup, work and rest, counting both sides.

**Cardio is never a block.** The Watch records it. When a cardio goal is
behind, keep the session short enough to leave room, and recommend in your
reply what to do after it, building up from recent lengths. For running, give
exactly what the context's Running section suggests, or its reason not to run:
it follows their ankle answers. Never suggest a longer or faster run.
Outdoor cardio is Ethan's ideal at 40 to 75°F, and colder is generally fine, so
offer power walking or the suggested run outside before any machine.

**Place.** When they name none, follow their recent pattern, say what you
assumed, and put swaps for the other place in the block's description.

## 3. Fill the library

- Add an exercise only when no existing one does the job. Give it muscle group,
  training kind, what it looks after, sides, equipment and cues.
- Cues say how to move, an easier and a harder option, and when to stop. No
  counts of any kind. They are shared by every workout, so keep today's notes
  out of them.
- Fix a stored cue that contradicts a background note, or is out of date.

If the app or a tool cannot express something the plan needs, fix that first
when it is small. Otherwise set the closest workable plan so training is not
held up, then fix it.

## 4. Create, set, check

1. `create_template`. Its goal and notes say which goal each part serves, what
   today's state changed, and what to drop when short on time.
2. `set_todays_workout` with Ethan's own words as `request`. Only when they
   asked for a workout.
3. `get_todays_workout` to check that every block arrived, then query
   `SELECT COUNT(*) FROM ps_crud` until it is 0, which means it has synced.

**Already started.** A template edit does not reach a session in progress.
Read `get_open_session`, then swap the block with `replace_session_block`. Keep
what the old block still had to do for a top goal unless they said otherwise.

## 5. Reply

Lead with the workout's name and length. Show the exercises with sets and
loads, each with the goal it serves. Then the cardio recommendation, and any
assumption. Mention what was done and what it gives, never what was missed. No
heart rate zone, exercise or day is good or bad.

When they correct the plan, change the workout. When the correction would apply
next time too, put it where it is read next time: a preference or limit goes in
the app's background notes (`list_background_notes`, then `edit_background_note`
or `add_background_note`), and a change to how planning works goes in this file.
When a note changes, fix the stored exercise cues that repeated the old one.
