# Progress

## Bring in Apple Health

Record cardio separately on the Watch. On iPhone tap **Sync Health** at the top of Progress, choose **Sync from Apple Health** in Settings, or start from an empty activity list. Holding **Sync Health** explains what it does and what happens without it. Grant access to the measurements you want to see. The Mac can show synced records. Use the phone for Health access even where the shared Settings page shows the same controls.

The import starts with April 14, 2026, by local start date. It covers running, walking, cycling, elliptical, stairs, rowing and functional strength training. Indoor and outdoor runs, walks and rides are separate types. The companion's traditional strength recording is outside that list.

| Choice or event | Effect |
| --- | --- |
| Opening the iPhone app | Adds only walks and runs from yesterday and today that this phone has not seen. [Details](FREEDOM.md#what-happens-on-its-own). |
| Ordinary sync | Skips matching Apple Health IDs with the same start and end seconds and rounded duration. New or changed entries are written individually. A nonempty listing removes previously imported workouts absent from it. An empty listing does not clear history. |
| Pull all workouts | Rereads even matching workouts. Use after a correction that leaves the identifying times unchanged. The date and type limits still apply. |
| Car ride left recording | iPhone ends a walk, run or ride where it first stays faster than 7, 15 or 30 mph for half a minute, past its first two minutes. Time, distance, energy, steps, heart rate, route, points and best efforts count only what came before, and the workout says when the car ride began. Climb, METs, recovery and similar whole-workout figures are cleared. Apple Health keeps the full recording, because only the app that saved a workout can change it. Each outdoor workout is checked once, earlier ones included. |
| Missing metrics | iPhone fills missing zone and point data when the database is ready and import is idle. Sync also computes zones before reporting completion. |
| Missing routes | Sync tries to store missing routes. Retry the route action in Settings. A workout without GPS may never have a map. |
| Failure or interrupted import | Check the progress and error in Settings, verify Health access and retry. Earlier writes can already be present. Missing readings cannot be inferred from duration. |

Health data inventory inspects the last five workouts. Copy JSON puts details on the clipboard. Email JSON opens a report dialog. Review the contents before sharing. For sync problems inspect Connection, import diagnostics, counts and the debug log. Try reconnecting first. **Reset local sync data loses pending offline edits.**

## Cardio points

The last seven days include today and six earlier local days. On Monday, last Tuesday still counts and last Monday has dropped out. Workouts belong to their start day. A workout with readings contributes according to the actual heart rate, even within a single zone.

| Zone | Beats per minute | Points per minute at the midpoint |
| --- | --- | --- |
| 1 | 93–114 | 0.5 at 103.5 |
| 2 | 115–145 | 1 at 130 |
| 3 | 146–162 | 1.25 at 154 |
| 4 | 163–175 | 1.5 at 169 |
| 5 | 176 and above | 2 at 180.5 |

Below 93 earns zero. From 93 through the first midpoint the rate is 0.5. Interpolate linearly between midpoints and cap at 2. Each reading governs the interval until the next, up to 30 seconds. The final reading has no following interval. Round weighted seconds per workout, add them and divide by 60, then round the displayed total. Older zone-only records use midpoint rates.

With continuous readings, 10 minutes at 130 and 8 at 154 earn 10 + 10 = **20p**. Only the first **10m** are Zone 2. Two minutes at 92 earn nothing, while two at 93 earn one point. A 90-second gap after a 130 reading supplies just 30 weighted seconds.

No workouts gives zero. If every workout lacks heart rate, Today's points are unknown. When some are missing, read the measured subtotal alongside the missing count. In Progress the trend is dashed only where the missing readings would likely raise the smoothed line by 15p or more, a tenth of the full goal. Each workout without readings is estimated from its length and the median points per minute of your recorded workouts of the same type, else of all of them, else 1p. A short walk without heart rate leaves the line solid. The estimate is never added to any total: the selected day still says **at least** whenever its seven days miss a reading.

## Choose the chart

Swipe between charts or select a label. Use the range control to narrow the dates, inspect a point and reset zoom to return.

- **Cardio** compares rolling points with 90 and 150. The smoothed line softens spikes. Read the unsmoothed value for the actual total.
- **Zone Distribution** groups recorded zone time from sessions and cardio by Monday-starting week. A session can therefore appear here without adding cardio points.
- **Activity** counts days with any session or cardio in seven days. Two workouts on one day count once. The reference is four days.
- **Run Distance** and **Run Trends** appear with outdoor running. Weekly distance uses miles with a 0.5-mile reference. Inspect duration, heart rate, distance and running ease (meters per heartbeat, absent without heart rate). Best-effort trends need two results at a distance (400 m, half a mile, one mile, 5 km or five miles). A short run cannot supply a longer effort.

## Read the answers

Open Strength for the deep squat path, where your sets went, best sets and next weights. Open [Physical freedom](FREEDOM.md) for walking, running, next-day ankles, posture and mobility.

In Comfort, Today outside draft review, or Session saved, answer **Anything bothering you?** in your own words. The coach reads them into one complaint for each thing, with a score from 1 to 10 and your notes, and shows what it read. **Change** edits your words and replaces that check-in. With nothing typed the button reads **All good**. Leaving without saving changes nothing, and if the coach cannot be reached nothing is saved. The latest answer can change [future sessions](RULES.md#what-is-due) and today's [quick-dos](RULES.md#quick-dos) before there is enough evidence for a [trend](RULES.md#progress-verdicts).

## Inspect or correct history

Choose a calendar day for its activity. Recent activity shows a scrolling list. A cardio filter appears with multiple cardio types or a mix of cardio and sessions. Filtering that list preserves the charts.

- **Session** shows blocks, work, notes and available heart rate. Edit duration to a different positive time up to 9 h 59 m 59 s. Saving changes duration alone. Start, finish, logs and samples keep their times. Each exercise charts its top set and volume. Unless both sides work together, volume is for each side: 10 reps on each side is 10, not 20. A side logged alone counts in full.
- **Cardio** shows the measurements available for that activity, including routes for outdoor runs, walks and rides, flights or steps for stairs and recorded intervals where present. The effort description prioritizes hard work if zones 4–5 make up at least 20% or either dominates. Otherwise at least 60% in zones 1–2 or either dominating gives easy work. Other measured distributions give steady work. No zone time leaves effort unknown.
- Compare with up to ten other workouts of the same type, five on each side when possible, filling gaps from the other side. The contribution for a workout within the past seven days uses today's window. Older workouts use seven days ending on their own date.
- **Swipe left and confirm** to delete. Cancelling preserves the record. Session deletion is irreversible and can change later comparisons. Deleting imported cardio leaves Apple Health intact, so the workout can return on another sync. The automatic check for recent walks and runs leaves it deleted.
