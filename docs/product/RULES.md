# How Workouts decides

## What is due

A session contributes once to each kind with a logged exercise. Unclassified and unlogged movements contribute nothing. Logged warm-up and cooldown blocks count only in the absence of logged main work. Today’s unfinished work does not become last time. Older unfinished sessions with logs can count.

1. Longest ago first, including never tried ahead of previously trained. Break ties by fewer sessions in eight weeks, then gym strength, kettlebell functional, heavy club, chi gong and mobility, Pilates and balance ball.
2. A tapped place wins over a place named in the original request. A place named in a later change wins over both. Blank equipment leaves all kinds eligible. Otherwise gym work looks for gym gear, kettlebells and clubs for their respective equipment. Mobility and Pilates remain options.
3. Explicit minutes filter suggestions. At 9 minutes no kind qualifies, at 10 all except gym strength can qualify, at 30 gym strength joins. Half an hour counts as 30 and one hour as 60. “Short” sets no numerical cutoff. This ranks suggestions, without guaranteeing a duration or preventing a specific request.
4. An ankle complaint in the latest check-in filters recognized jumping, running and demanding balance exercises from coach plans until another check-in has no ankle complaint. This is a name-based filter. It does not revise existing plans or police every manual choice.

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

Generated work can stay lighter than suggested. Above-limit sets are scaled to fit, with non-explicit barbell loads fitted to 5 lb increments. A recognized weight in the request can override the usual suggestion. During a return the lighter limit wins. A saved template shows suggestions alongside its own weights.

## Progress verdicts

Strength and Comfort compare days 0–27 (today is 0) with days 28–55. Each side needs at least three qualifying observations. Day 28 belongs to the earlier period. Day 56 drops out.

**Strength.** Use the best weighted working set per movement per day. Skip Pilates and mobility. One rep scores the weight itself. Otherwise multiply weight by 1 + min(reps, 12) / 30. Compare each period's best estimate. Changes smaller than 2.5% are Steady. More improving than declining lifts gives Better, the reverse gives Down, and a tie gives Steady. No comparable lift gives Not enough yet.

For example, 100 lb × 6 scores 120 and 105 lb × 6 scores 126, up 5%. Two qualifying days in either period still give no verdict. Three sets on a single day supply one observation.

An active title like “225 lb x 5 back squat” can match a lift. Reps must be 1–20. Without a unit the amount must be at least 20 and uses the lift's unit. The best estimate in eight weeks divided by the target estimate gives progress, capped at 100%. At 135 lb × 5 the display reads 60%. Reaching the goal requires a qualifying set meeting both weight and reps. A high estimate alone cannot do it.

**Comfort.** Sum mild (1), moderate (2) and bad (3) complaints within each check-in. All good contributes zero. Compare the period averages per check-in. A change must reach both 0.25 and 25% of the earlier average. A fall from 2 to 1.75 is Steady, to 1.5 is Better. A qualifying rise is Down.

[Physical freedom](FREEDOM.md) shows counts and distances without a verdict.

For the seven-day calculation see [cardio points](PROGRESS.md#cardio-points).
