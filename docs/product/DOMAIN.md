# What survives an edit?

| Record | What belongs to it | Scope |
| --- | --- | --- |
| Library exercise | Name, muscle group, training kind, what it looks after, equipment, cues and weight settings | Reusable across plans. History groups names after trimming and ignoring case. Different spellings can split a comparison. |
| Template | A named sequence of blocks, each with exercises, optional rounds and planned sets | Library templates can be reused. Plans built for a request stay out of the library. |
| Today | A local calendar date, request, reason and reference to one template | A saved template can be the actual target until the first Today edit makes a separate plan. Clearing the reference leaves the library intact. |
| Session | A start, its own blocks and exercise prescriptions, pauses, logged work, notes and eventual end | Starting copies the plan. A later template edit or deletion preserves the session record. |
| Cardio workout | Apple Health identity, time, activity type and available measurements | Separate from session blocks. A route, heart rate and speed can each be missing independently. |
| Body check-in | A timestamp, what you typed, zero or more complaints and any quick-do swaps | A complaint is a body part or thing, an optional side or spot, a score from 1 to 10 and notes. All good is a record with no complaints. Not answering leaves the previous check-in current. |
| Ankle answer | One answer for a day of walking or running, given the day after | One per day however many outings. Skip is saved without counting as evidence. |
| Mobility check | One check, on one day, before or after stretching | A correction replaces that answer alone. Hiding a check keeps its history. |
| Deep squat path | A mark for each step that feels easy, and each timed hold | Synced. Taking a mark back keeps the holds. |
| Quick-do done | The day and slot, the move done and when | One per slot, synced. An unmarked quick-do is never shown as missed. |
| Earlier movement check | Two balance times and three ratings taken together | Read-only. No new ones are recorded. |

## Read a prescription

Three rounds repeat the block three times. Three sets repeat one exercise within a round. Each exercise works both sides together, alternates them or takes one side at a time, and planned reps and holds are per side unless both work together. Alternating sides, as in a dead bug or bird dog, take one log a set. One side at a time means separate logs, so two such sets across three rounds take 12 logs. One completed side protects that set from warm-up changes but cannot satisfy both sides.

A set can specify repetitions or seconds and a load. Sets in one exercise can differ. Warm-ups occupy places in the plan but stay out of strength comparisons. Rest is in seconds. Loads are stored in kilograms and displayed in the exercise's unit, lb or kg. Kettlebells default to kilograms and a 4 kg step. Other exercises default to pounds. Without an explicit step, other pound displays step by 5 lb and metric displays by 2.5 kg. A display change leaves the underlying load intact.

A muscle group narrows swap choices. A training kind counts toward the [mix](RULES.md#what-is-due). An exercise can have a muscle group without contributing to any kind.
