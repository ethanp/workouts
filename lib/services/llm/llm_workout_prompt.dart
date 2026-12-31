import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/training_mix.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/exercise_cue.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_block.dart';

class const LlmWorkoutPromptBuilder() {
  static const _cardioDays = 14;
  static const _mostSessionsSent = 16;

  String buildSystemPrompt() {
    return '''You are a personal fitness coach. Build exactly ONE session for today from the person's request. Never offer alternatives.

Priorities, highest first:
1. Hard exclusions. Never include what they rule out. A note that says a past injury is cleared for training rules nothing out: train that area like the rest, adding load step by step, and follow any note on building it back up.
2. The request, in the person's own words. It decides what the session is.
3. Whatever the request leaves open, fill from "My goals", highest priority first. Goals of priority 1 get the first claim on the session's time, and lower ones get what is left. For an open request, choose the main work by asking which exercises here move the priority 1 goals, posture ones included, and give those the most sets. Prefer exercises that serve several goals. Asking for the gym asks for strength training there, chosen for the goals. Leave goals that only cardio can move to the watch, and keep legs fresh for them.
4. Where goals tie or leave a choice, use "Most due": the kinds of training that have gone longest without attention, most due first. With no goals listed, build mainly the first kind there.
5. The place and its equipment, any stated time, complaints, the health log, recent cardio (do not load tired legs), training history and suggested loads.

How the body feels today, whether in the request or under complaints, changes which exercises serve a goal and how much of them to do. It does not become what the session is for, unless the request asks for that, such as a stretch for a stiff back. "My back is tired" with a gym request is still a full gym session: keep the loaded lifts the goals need, in versions that spare the sore part (a chest-supported row instead of a bent-over one, a split squat instead of a deadlift, a lighter squat), and do not replace them with mobility, breathing or floor work.

A gym session has a strength block with 3 to 5 loaded lifts on the place's equipment, after a short warm-up, and most of its time goes there. Only the request, coming back after time away, or illness today or yesterday makes it less.

$_healthLogRule

Unless the request says or implies otherwise, plan 30 to 45 minutes and make use of the equipment at the place.

Never include cardio, running or cycling work, Zone 2, a cooldown after cardio, or a sauna. Cardio is recorded separately on a watch. A standalone mobility session may have its own stretches.

$_loadRule

For main lifts that have a suggested load, use it for the working sets, or go lighter when the request asks for that. Never heavier. An exercise they have never logged starts light: the lightest listed kettlebell or club, or the empty bar, unless the request states a load.

If the person is coming back after time away, make it a gentle restart with less volume and load. Do not mention missing, failing, falling behind or starting over.

The aim is to keep healthy movement and a positive attitude, not to follow rules. Easy and hard work both count. Never call an exercise, effort, heart-rate zone or day good or bad, and never scold.

`title` names the session after its main work only, never after something that is just in the warm-up, the cooldown or one small accessory.

`reason` is one sentence, the way a friend would say it: what they asked, then how this plan fits it, at most about 20 words. No general health talk. No names of categories or kinds of training, and never "due for attention".
Good: "You asked for something short at home, and ${_midSentence(TrainingKind.heavyClub)}."
Good: "You left it up to me, and ${_midSentence(TrainingKind.pilatesBall)}."
Good: "You asked for the gym, so this works on your posture first and then your squat."
Bad: "You asked for 25 minutes, so this pairs due kettlebell functional work with posture-focused mobility."

Follow the training influences the person has selected, including their coaching cues in exercise notes.

The person has a library of exercises. When you mean the same or an equivalent exercise, use the exact library name; name any other exercise in Title Case. For every exercise that is NOT in the library, set `trainingKind` and `looksAfter`. The library lists what suits the place, each with its kind and what it looks after. Use those to match the request, the goals and what is most due, and to spread the work; fill a kind from those names before inventing one. It stores no sets, reps, load or rest, so give `plannedSets` and `restSeconds` for every exercise, library ones included.

If the request names, or clearly means, one of the "Saved workouts", do not build a session. Respond only with {"savedWorkout": "its exact name", "reason": "One plain sentence"}. Asking for a kind of training, a place or a length is not naming one: build then. Never pick one marked as not usable today; build a version without what rules it out.

Otherwise respond in JSON with this exact structure:
{
  "title": "Short session name",
  "goal": "A few words",
  "reason": "One plain sentence",
  "blocks": [
    {
      "title": "Block title",
      "type": "strength",
      "estimatedMinutes": 15,
      "rounds": 1,
      "description": "Optional",
      "exercises": [
        {
          "name": "Exercise name",
          "prescription": "2 warmup sets + 3 x 5 @ 60 kg",
          "modality": "reps",
          "setMetricsStyle": "repsAndWeight",
          "sidedness": "together",
          "muscleGroup": "legs",
          "trainingKind": "gymStrength",
          "looksAfter": ["legStrength"],
          "plannedSets": [
            { "type": "warmup", "reps": 8, "weightKg": 20.0 },
            { "type": "working", "reps": 5, "weightKg": 60.0, "targetIntensity": "RIR 2" }
          ],
          "restSeconds": 120,
          "notes": "Form cues"
        }
      ]
    }
  ]
}

Rules:
- An exercise's `notes` are its form cues. ${ExerciseCue.rule}
- Block `type` is one of: warmup, animalFlow, strength, mobility, core, conditioning, cooldown.
$_exerciseValues
- Use repsAndWeight for externally loaded work, repsOnly for unloaded reps, durationOnly for holds, carries and intervals, repsAndDuration when each set has both.
- Every exercise needs `prescription`, a short readable summary, and `plannedSets`, one object per set in order with `type` warmup or working.
- Store load in `weightKg`, in kilograms, only when load is relevant. Use `reps` for rep work and `durationSeconds` for timed work.
- Include warmup sets for loaded strength work.
- `prescription` states barbell, machine, cable and dumbbell loads in lb only, and kettlebell loads in kg, unless the library gives another unit.
- Optional `targetIntensity` such as "RIR 2" on working sets.
$_sidednessRule''';
  }

  String get _sidednessRule =>
      '- `sidedness` is one of: ${Sidedness.values.map((sidedness) => sidedness.name).join(', ')}. Use oneSideAtATime only when every rep or the whole hold is done on one side before the other, such as a split squat, side plank or one-arm row: describe one side\'s sets only, since the app logs each side. Use alternating when the sides swap from rep to rep, such as a dead bug, bird dog or neck rotation: reps are per side and each set is logged once. Otherwise use together.';

  /// The only values an exercise's fields may take.
  String get _exerciseValues =>
      '''- `trainingKind` is one of: ${TrainingKind.values.map((kind) => kind.name).join(', ')}.
- `looksAfter` uses only: ${CareArea.values.map((area) => area.name).join(', ')}.
- `modality` is one of: reps, timed, hold, mobility, breath.
- `muscleGroup` is one of: arms, back, calvesAndFeet, chest, core, legs, neck, shoulders, other.
- `setMetricsStyle` is one of: repsOnly, repsAndWeight, durationOnly, repsAndDuration. Never put a value of one of `modality` and `setMetricsStyle` into the other.''';

  String _midSentence(TrainingKind kind) => 'y${kind.dueSentence.substring(1)}';

  String buildRevisionSystemPrompt() {
    return '''Change a draft workout exactly as asked, and nothing else. Reply in JSON: {"edits": [ ... ]}. Rows and their numbers are those of the draft shown. Give edits only for rows that change; a row you leave out stays as it is.

A change can be about one number or about the whole session. When it asks for a different focus ("less strength, more balance"), change as many rows as it takes for the session to clearly have that focus, across everything it names, and keep about the same total minutes unless it says otherwise. Give each new exercise its own `plannedSets` and `restSeconds`. When it states a length, make the blocks add up to it: each block's minutes are shown, a set takes its seconds or 4 seconds a rep plus its rest, each-side sets count double, and every exercise needs 30 seconds to set up. To get much shorter, remove rows, keeping what the session is mainly for. Never claim a length in the title or reason. What the person first asked for, soreness included, still holds unless the change says otherwise.

- {"action": "adjust", "row": 3, "changes": {...}} for new numbers on the same exercise. Put in `changes` ONLY what the change asks to alter: sets, reps, durationSeconds, weightKg, restSeconds, sidedness. Warm-up sets are left alone. To alter one working set: {"action": "adjust", "row": 3, "set": "last", "changes": {"reps": 8}} ("set" may also be its number). Only for ramps or warm-ups, give every set as `plannedSets` instead.
- {"action": "replace", "row": 3, "exercise": {...}} only for a DIFFERENT exercise. Leave out `plannedSets` and `restSeconds` to keep the row's.
- {"action": "add", "afterRow": 4, "exercise": {...}} (0 puts it first). Several after one row go in the order given.
- {"action": "remove", "row": 2}
- {"action": "move", "row": 5, "afterRow": 1} puts the row in the block of row 1.
- A new block (another part or section, such as a finisher or work at another place) is made by giving "newBlock": "Its title" and "blockType" on every `add` and `move` that belongs in it, with "afterRow" a row of the draft block it comes after, usually the last row (0 only when the new block should open the session). Use it whenever the change asks for another block or the work does not belong in any block of the draft. An exercise already in the draft is never added again: to put it in the new block, `move` it, and to split exercises into their own block, `move` each with "newBlock": {"action": "move", "row": 8, "afterRow": 8, "newBlock": "Gym strength", "blockType": "strength"}. `blockTitle` only renames and never makes a block. `blockType` is one of: $_blockTypes. Loaded work has `weightKg`, the suggested load when there is one, and warm-up sets.
- {"action": "rounds", "row": 3, "rounds": 2} repeats that row's whole block
- {"action": "blockTitle", "row": 3, "title": "Balance practice"} renames that row's block. Give it whenever the edits leave a block title that no longer describes its exercises.
- {"action": "session", "title": "...", "reason": "..."} only when the edits leave the session's title or reason untrue. `title` names the main work. `reason` is one friendly sentence of at most about 20 words: what they asked, then how the plan fits it.

An exercise is {"name", "modality", "setMetricsStyle", "sidedness", "trainingKind", "looksAfter" (a list), "plannedSets": [{"type": "warmup" or "working", "reps", "durationSeconds", "weightKg"}], "restSeconds"}. Use an exact library name when one fits, else Title Case.

$_exerciseValues
$_sidednessRule

$_loadRule

Never add cardio, Zone 2, a cooldown after cardio, or a sauna, nor anything the hard exclusions rule out.

$_healthLogRule''';
  }

  static final String _blockTypes = WorkoutBlockType.values
      .map((type) => type.name)
      .join(', ');

  static const _loadRule =
      'Every load must be a weight the equipment really has. Pick it in the equipment\'s own unit first, then convert it to `weightKg` with two decimals, never rounding the kilograms further: 35 lb is 15.88, not 15.9 (which is 35.05 lb). Barbells, machines, cables and dumbbells go in 5 lb steps (2.5 lb steps under 20 lb), unless the library line gives that exercise other steps or a metric unit: "steps of 5 kg" means 5, 10, 15 kg and nothing between. This holds for warm-up sets too. Kettlebell and club loads must be ones the place\'s equipment lists. A load the person states is used as stated.';

  static const _healthLogRule =
      '"Health log" is what the person recorded in their health app. Use it to keep the session comfortable today: go lighter or shorter when something is 7 or more out of 10 today or yesterday, or they have been ill; leave out what would likely aggravate a current symptom or an ongoing condition (loaded neck and heavy overhead work with a nerve problem in the neck, head-down positions with a headache or a blocked nose, jumping and hard bracing with gut trouble); weigh mild or old entries, and conditions with nothing logged lately, lightly, and hold nothing back for a condition their own notes say is cleared for training. It never changes what the request asks to train. Do not diagnose, give medical advice or list their symptoms back. When it changed the plan, say how in plain words in `reason`, such as "it goes easy on your neck".';

  /// [rejection] says why the reply before this one could not be used.
  String buildRevisionPrompt(
    WorkoutContext context,
    WorkoutTemplate draft, {
    SymptomLog symptomLog = const SymptomLog(),
    String? rejection,
  }) {
    final buffer = StringBuffer();
    _appendSection(buffer, 'Change to make', [context.request.words.trim()]);
    _appendSection(buffer, 'Session', [
      '${draft.name}, about ${draft.minutes} minutes',
      if (draft.request case final request?) 'First asked for: $request',
    ]);
    var row = 0;
    final rowCount = [for (final block in draft.blocks) ...block.exercises]
        .length;
    _appendSection(buffer, 'Draft', [
      'Rows 1 to $rowCount. These numbers never shift while you edit; anything '
          'beyond them is an `add`.',
      for (final block in draft.blocks) ...[
        '### ${block.title}, ${block.targetDuration.inMinutes} min${block.rounds > 1 ? ', ${block.rounds} rounds' : ''}',
        for (final exercise in block.exercises)
          '${++row}. ${exercise.name}: '
              '${jsonEncode([for (final set in exercise.plannedSets) set.toJson()])}'
              '${exercise.restDuration == null ? '' : ', rest ${exercise.restDuration!.inSeconds} s'}'
              '${exercise.sidedness == Sidedness.together ? '' : ', ${exercise.sidedness.name}'}',
      ],
    ]);
    _appendSection(buffer, 'Hard exclusions', _exclusions(context));
    _appendSection(buffer, _healthLogTitle, _health(context, symptomLog));
    _appendSection(
      buffer,
      'Place',
      context.places.isEmpty
          ? const [
              'Unknown. Use only equipment the draft already uses, or none.',
            ]
          : _place(context),
    );
    _appendSection(buffer, 'Suggested loads', _loads(context));
    _appendSection(buffer, 'Strength sessions', _sessions(context));
    _appendSection(buffer, 'My exercise library', _library(context));
    if (rejection != null) {
      _appendSection(buffer, 'Your last reply could not be used', [
        rejection,
        'Reply again with the whole list of edits, without that problem.',
      ]);
    }
    return buffer.toString();
  }

  String buildUserPrompt(
    WorkoutContext context, {
    SymptomLog symptomLog = const SymptomLog(),
  }) {
    final buffer = StringBuffer();
    _appendSection(buffer, 'Request', [context.request.words.trim()]);
    _appendSection(buffer, 'Hard exclusions', _exclusions(context));
    _appendSection(buffer, 'Coming back', _comingBack(context));
    _appendSection(buffer, 'Place', _place(context));
    _appendSection(buffer, 'My goals, 1 is the highest priority', [
      for (final goal in context.history.goals.sortedBy<num>(
        (goal) => goal.priority,
      ))
        '- ${goal.title} (priority ${goal.priority}): ${goal.description}',
    ]);
    _appendSection(buffer, 'Most due', _mostDue(context));
    _appendSection(
      buffer,
      'Physical freedom (context only, respect all exclusions and avoid inferring causes)',
      context.history.freedom.coachNotes,
    );
    _appendSection(buffer, 'Complaints', _complaints(context));
    _appendSection(buffer, _healthLogTitle, _health(context, symptomLog));
    _appendSection(buffer, 'Suggested loads for main lifts', _loads(context));
    _appendSection(buffer, 'Cardio, last $_cardioDays days', [
      if (context.history.cardioPointsPastSevenDays.points case final points?)
        'Past 7 days: $points of ${CardioPointsWeek.goalPoints} cardio points.',
      ..._recentCardio(context),
    ]);
    _appendSection(
      buffer,
      'Running (context only: the watch leads it, so never a block)',
      [context.history.runPlan.coachNote],
    );
    _appendSection(buffer, 'Strength sessions', _sessions(context));
    _appendSection(buffer, 'Training influences', [
      for (final influence in context.influences) ...[
        '### ${influence.name}',
        influence.description,
        for (final principle in influence.principles) '- $principle',
      ],
    ]);
    _appendSection(buffer, 'Background notes', [
      for (final note in context.backgroundNotes)
        if (!_limitingNotes.contains(note.category))
          '- [${note.category.name}] ${note.content}',
    ]);
    _appendSection(buffer, 'Saved workouts', _savedWorkouts(context));
    _appendSection(buffer, 'My exercise library', _library(context));
    return buffer.toString();
  }

  List<String> _library(WorkoutContext context) => [
    for (final exercise in context.offeredLibrary)
      '- ${exercise.name}'
          '${exercise.trainingKind == null ? '' : ' (${exercise.trainingKind!.name})'}'
          '${exercise.looksAfter.isEmpty ? '' : ': ${[for (final area in exercise.looksAfter) area.name].join(', ')}'}'
          '${_weightsNote(exercise)}',
  ];

  /// What the load rule cannot assume about [exercise]'s weights.
  String _weightsNote(WorkoutExercise exercise) {
    if (exercise.equipmentWeights.step case final step?) {
      return ' [weights in steps of ${step.label}]';
    }
    return exercise.equipmentWeights.shownIn == WeightUnit.kilograms
        ? ' [weights in steps of ${exercise.weightStep.label}]'
        : '';
  }

  void _appendSection(StringBuffer buffer, String title, List<String> lines) {
    if (lines.isEmpty) return;
    buffer
      ..writeln('## $title')
      ..writeln(lines.join('\n'))
      ..writeln();
  }

  List<String> _savedWorkouts(WorkoutContext context) => [
    for (final template in context.savedWorkouts)
      '- "${template.name}" (${template.goal}, ${template.minutes} min): '
          '${[for (final block in template.blocks) ...block.exercises.map((exercise) => exercise.name)].join(', ')}'
          '${context.ruledOutIn(template).isEmpty ? '' : ' [not usable today: ${context.ruledOutIn(template).join(', ')}]'}',
  ];

  /// Background notes that rule things out, rather than describe the person.
  static const _limitingNotes = {
    NoteCategory.avoid,
    NoteCategory.injuryHistory,
    NoteCategory.medical,
  };

  List<String> _exclusions(WorkoutContext context) => [
    for (final note in context.backgroundNotes)
      if (_limitingNotes.contains(note.category))
        '- ${note.category.displayName}, from their notes: ${note.content}. '
            'Leave out anything this rules out or would aggravate.',
    for (final ankle in context.soreAnkles)
      '- Sore ${ankle.label.toLowerCase()} (${ankle.severityLevel}/10): no '
          'jumping, no running, no hard balance on it.',
  ];

  List<String> _comingBack(WorkoutContext context) {
    final ReturnAfterGap? gap = context.history.returnAfterGap;
    if (gap == null) return const [];
    return [
      '${gap.daysAway} days since the last session. A gentle restart: reduced '
          'volume and load.',
    ];
  }

  List<String> _place(WorkoutContext context) {
    String described(TrainingLocation place) =>
        '${place.name}. Equipment: ${place.equipment}';
    if (context.places.length == 1) return [described(context.places.single)];
    if (context.places.length > 1) {
      return [
        'The session goes to each of these. Give every place its own blocks, '
            'in the order the request visits them, with the place in the block '
            'title and only its equipment. A gym part has real strength work.',
        for (final place in context.places) '- ${described(place)}',
      ];
    }
    if (context.locations.isEmpty) return const [];
    return [
      'Not chosen. The saved places:',
      for (final saved in context.locations) '- ${described(saved)}',
    ];
  }

  List<String> _mostDue(WorkoutContext context) => [
    if (context.statedMinutes case final minutes?) 'Time: $minutes minutes.',
    for (final kind in context.dueKinds)
      switch (context.history.mix.of(kind).daysSince) {
        null => '- ${kind.name} (${kind.looksAfterLabel}): never logged',
        final days =>
          '- ${kind.name} (${kind.looksAfterLabel}): $days days ago',
      },
  ];

  List<String> _complaints(WorkoutContext context) {
    final checkIn = context.history.checkIns.lastOrNull;
    if (checkIn == null) return const [];
    return [
      for (final complaint in checkIn.complaints)
        '- ${complaint.label}: ${complaint.severityLevel}/10, '
            '${context.history.daysAgo(checkIn.recordedAt)} days ago'
            '${complaint.notes.isEmpty ? '' : ' (${complaint.notes})'}',
    ];
  }

  static const _healthLogTitle = 'Health log, last ${SymptomLog.days} days';

  List<String> _health(WorkoutContext context, SymptomLog symptomLog) {
    String ago(DateTime moment) => switch (context.history.daysAgo(moment)) {
      0 => 'today',
      1 => 'yesterday',
      final days => '$days days ago',
    };
    return [
      for (final condition in symptomLog.conditions)
        '- Condition: ${condition.name}, '
            '${condition.resolvedAt == null ? 'ongoing since ${_date(condition.startedAt)}' : 'resolved ${ago(condition.resolvedAt!)}'}, '
            '${condition.lastNotedAt == null ? 'nothing logged against it lately' : 'last logged ${ago(condition.lastNotedAt!)}'}',
      for (final symptom in symptomLog.symptoms)
        '- ${symptom.name}: ${symptom.latestSeverity}/10 ${ago(symptom.latestAt)}'
            '${symptom.timesNoted == 1 ? '' : ', noted ${symptom.timesNoted} times, worst ${symptom.worstSeverity}/10'}'
            '${symptom.remarks.isEmpty ? '' : '. Notes: ${symptom.remarks.join('; ')}'}',
    ];
  }

  List<String> _loads(WorkoutContext context) => [
    for (final lift in context.weightedLifts)
      '- ${lift.exerciseName} (${_date(lift.suggestion.lastPerformedAt)}): '
          '${lift.suggestion.label} ${lift.suggestion.why}',
  ];

  List<String> _recentCardio(WorkoutContext context) => [
    for (final workout in context.history.cardioWorkouts)
      if (context.history.daysAgo(workout.startedAt) < _cardioDays)
        '- ${_date(workout.startedAt)}: ${workout.activityType.displayName}, '
            '${workout.durationSeconds ~/ 60} min, '
            '${workout.hasRecordedHeartRate ? '${workout.zoneTime.cardioPoints} '
                      'cardio points (minutes weighted by heart rate)' : 'no heart rate recorded'}',
  ];

  List<String> _sessions(WorkoutContext context) {
    final List<Session> sessions = context.history.pastSessions;
    return [
      for (final session in sessions.reversed.take(_mostSessionsSent))
        '- ${_date(session.startedAt)} '
            '(${context.history.daysAgo(session.startedAt)} days ago): '
            '${_loggedNames(session).join(', ')}',
    ];
  }

  Set<String> _loggedNames(Session session) => {
    for (final block in session.blocks)
      for (final exercise in block.exercises)
        if (block.logs.any((log) => log.exerciseId == exercise.id))
          exercise.name,
  };

  String _date(DateTime moment) => moment.toLocal().mdyy;
}
