# How Workouts decides

## What fills an open request

Your exclusions come first, then what you ask for. A note saying an old injury is cleared for training lifts its limits, even while Health still lists the condition as ongoing. That area is then trained like the rest, with load added step by step. What the request leaves open, the coach fills from your active goals, highest priority first. Priority 1 goals get the first claim on the time and lower ones get what is left. [What is due](#what-is-due) settles ties, and takes over when there are no goals. Goals that only cardio can move stay with the Watch.

How your body feels changes which exercises serve a goal and how much of them to do. It is not what the session is for unless you ask for that. For example, “my low back is tired” with a posture goal at priority 1 and a squat goal at 3 should give posture work first, then squats in a form that is easy on the back. A gym request keeps its loaded lifts on such a day, in supported or lighter versions. “Stretch my stiff back” gives a stretching session. These are instructions to the coach, not a filter on its answer.

## What is due

A session contributes once to each kind with a logged exercise. Unclassified and unlogged movements contribute nothing. Logged warm-up and cooldown blocks count only in the absence of logged main work. Today’s unfinished work does not become last time. Older unfinished sessions with logs can count.

1. Longest ago first, including never tried ahead of previously trained. Break ties by fewer sessions in eight weeks, then gym strength, kettlebell functional, heavy club, chi gong and mobility, Pilates and balance ball.
2. A request that names several saved places goes to all of them, each with its own blocks. “Gym” means a saved place with a barbell or called a gym. When only one place is named, a tapped place wins over it. A later change that names a place the session does not already go to moves the change there. Blank equipment leaves all kinds eligible. Otherwise gym work looks for gym gear, kettlebells and clubs for their respective equipment. Mobility and Pilates remain options.
3. Explicit minutes filter suggestions, except minutes given to cardio (“10 minutes on the elliptical”). At 9 minutes no kind qualifies, at 10 all except gym strength can qualify, at 30 gym strength joins. Half an hour counts as 30 and one hour as 60. “Short” sets no numerical cutoff. This ranks suggestions, without guaranteeing a duration or preventing a specific request.
4. An ankle complaint in the latest check-in filters recognized jumping, running and demanding balance exercises from coach plans until another check-in has no ankle complaint. This is a name-based filter. It does not revise existing plans or police every manual choice.
5. Each time the coach builds or changes a plan it also gets the [Health app's](#health-log) last 14 days.

Changing a block recalculates its minutes. Allow setup per exercise (default 30 seconds), then work plus rest per set per side, including the final rest. Work uses stated seconds or four seconds per rep (eight reps if unspecified). Multiply by rounds and round the block up to whole minutes. Two sets of five with 30 seconds rest take 30 + 2 × (20 + 30) = 130 seconds, shown as 3 minutes. Two rounds take 260 seconds, shown as 5 minutes.

## Next weight

Look at the most recent performance of this exercise and its heaviest working load. Warm-ups do not decide progression.

| Situation, in priority order | Result |
| --- | --- |
| First recognized barbell or fixed-weight lift | Default to 45 lb on the bar or the lightest listed bell or club where known. |
| At least 21 days since this lift | Reduce the previous load by 10% at 21–41 days, 15% at 42–83, 20% at 84–167 and 25% from 168 days. |
| Missing reps, a missing side, or timed work without a rep target | Repeat the weight. Completing a uniform plan at mixed loads can also prevent progression. |
| Every planned rep done | Barbell goes to the next equipment step, normally 5 lb. Bells and clubs go to the next available heavier weight. With no qualifying increase, stay. |

On return, use the heaviest available fixed weight at or below target, otherwise the lightest below the old weight. If none is lighter, stay. Adjustable loads round down to an equipment step when set, otherwise to multiples of 5 from 20 displayed units up, or 2.5 below that, with at least one step.

For example, after completing 100 lb for every planned rep on a 5 lb barbell progression, day 20 suggests 105 lb. Day 21 suggests 90 lb even with every rep completed. Day 42 suggests 85 lb. The [welcome message](WORKFLOWS.md#choose-a-plan) uses time since any logged session, so a different exercise yesterday can hide that message without removing this reduction.

Generated work can stay lighter than suggested. Above-limit sets are scaled to fit. Unless the request states the weight, a generated load other than a bell or club lands on a weight the equipment has: rounded down to its step when set, otherwise to 5 lb (2.5 lb under 20) or 2.5 kg. A recognized weight in the request can override the usual suggestion. During a return the lighter limit wins. A saved template shows suggestions alongside its own weights.

## Progress verdicts

Strength and Comfort compare days 0–27 (today is 0) with days 28–55. Each side needs at least three qualifying observations. Day 28 belongs to the earlier period. Day 56 drops out.

**Strength.** Use the best weighted working set per movement per day. Skip Pilates and mobility. One rep scores the weight itself. Otherwise multiply weight by 1 + min(reps, 12) / 30. Compare each period's best estimate. Changes smaller than 2.5% are Steady. More improving than declining lifts gives Better, the reverse gives Down, and a tie gives Steady. No comparable lift gives Not enough yet.

For example, 100 lb × 6 scores 120 and 105 lb × 6 scores 126, up 5%. Two qualifying days in either period still give no verdict. Three sets on a single day supply one observation.

**Where the work went.** Count the logged working sets of days 0–27 by each exercise's muscle group, a side of a one-sided exercise being its own set. Warm-ups, today's unfinished session and exercises marked Other are left out. Sets of exercises without a muscle group are counted apart and said so.

**Deep squat path.** Five steps, easiest first. The step being worked on is the first not marked easy. A timed hold counts for that step, and the longest one shows beside it. A mark can be taken back.

## Quick-dos

Three one-minute moves a day, at 10:30, 2:00 and 5:30. They rotate through six moves, upper and lower posture in turn, and the rotation never restarts.

A check-in can swap a move for one that eases a complaint or does not load it, and says why, such as "For your neck". Only slots still to come and not done are offered for swapping. Each slot follows the latest check-in made that day before its time, so a later answer leaves earlier slots as they were sent. Swaps end with the day.

| You answer | 10:30 | 2:00 | 5:30 |
| --- | --- | --- | --- |
| Nothing | Rotation | Rotation | Rotation |
| "Neck is stiff" at 8:00 | May swap | May swap | May swap |
| "Neck is stiff" at 3:00 | Unchanged | Unchanged | May swap |

Today lists all three with what each is for and a done mark you can undo, and says how to do the one to do now: the last sent and not done, else the next to come. On the iPhone, each arrives with **Done** and **Another**. Another steps to the next move of the rotation. Two weeks are scheduled ahead and renewed on each check-in, done mark and return to the app. A check-in typed on the Mac reaches the phone's notifications once the app is next opened there. Settings switches the notifications off.

**Comfort.** Add the scores (1 to 10) of the complaints within each check-in. All good contributes zero. Compare the period averages per check-in. A change must reach both 0.75 and 25% of the earlier average. A fall from 6 to 5 is Steady, to 4.5 is Better. A qualifying rise is Down.

[Physical freedom](FREEDOM.md) shows counts and distances without a verdict.

For the seven-day calculation see [cardio points](PROGRESS.md#cardio-points).

## Health log

The coach reads what Health has synced to the home server: symptoms from the last 14 days (how often, how bad, when last, and what you wrote with them), and the names and dates of ongoing conditions and those resolved in that time. Free notes, condition notes, medications, doses and check-ins are not read. Like the rest of the request, this goes to the coach's AI provider. It also goes there when the coach is asked about [today's run](RUNNING.md#who-decides).

This device keeps a copy of the last log it read. When the home server cannot be reached, that copy is used, so a current symptom is not lost while offline.

It is asked to go lighter or shorter after something rated 7 or more, to leave out what would likely aggravate a current problem, and to weigh mild or old entries lightly. What you ask to train still decides the session. When health changed a new plan, its reason says how. This is the coach's judgment, not a guaranteed filter, and it does not touch manual edits or saved workouts you start yourself. If Health cannot be read, the plan is built without it.
