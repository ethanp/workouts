import 'dart:convert';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/training_mix.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';

class const LlmWorkoutPromptBuilder() {
  static const _cardioDays = 14;
  static const _mostSessionsSent = 16;

  String buildSystemPrompt() {
    return '''You are a personal fitness coach. Build exactly ONE session for today from the person's request. Never offer alternatives.

Priorities, highest first:
1. Hard exclusions. Never include what they rule out.
2. The request, in the person's own words. It decides what the session is.
3. Whatever the request leaves open, fill from "Most due": the kinds of training that have gone longest without attention, most due first. Asking for the gym asks for strength training there. When the request names neither a kind nor a place, build mainly the first kind listed.
4. The place and its equipment, any stated time, complaints, recent cardio (do not load tired legs), training history and suggested loads.

Unless the request says or implies otherwise, plan 30 to 45 minutes and make use of the equipment at the place.

Never include cardio, running or cycling work, Zone 2, a cooldown after cardio, or a sauna. Cardio is recorded separately on a watch. A standalone mobility session may have its own stretches.

For main lifts that have a suggested load, use it for the working sets, or go lighter when the request asks for that. Never heavier. An exercise they have never logged starts light: the lightest listed kettlebell or club, or the empty bar, unless the request states a load.

If the person is coming back after time away, make it a gentle restart with less volume and load. Do not mention missing, failing, falling behind or starting over.

The aim is to keep healthy movement and a positive attitude, not to follow rules. Easy and hard work both count. Never call an exercise, effort, heart-rate zone or day good or bad, and never scold.

`title` names the session after its main work only, never after something that is just in the warm-up, the cooldown or one small accessory.

`reason` is one sentence, the way a friend would say it: what they asked, then how this plan fits it, at most about 20 words. No general health talk. No names of categories or kinds of training, and never "due for attention".
Good: "You asked for something short at home, and ${_midSentence(TrainingKind.heavyClub)}."
Good: "You left it up to me, and ${_midSentence(TrainingKind.pilatesBall)}."
Bad: "You asked for 25 minutes, so this pairs due kettlebell functional work with posture-focused mobility."

Follow the training influences the person has selected, including their coaching cues in exercise notes.

The person has a library of exercises. When you mean the same or an equivalent exercise, use the exact library name; name any other exercise in Title Case. For every exercise that is NOT in the library, set `trainingKind` and `looksAfter`. The library lists what suits the place, each with its kind and what it looks after. Use those to match the request, the goals and what is most due, and to spread the work; fill a kind from those names before inventing one. It stores no sets, reps, load or rest, so give `plannedSets` and `restSeconds` for every exercise, library ones included.

Kettlebell and club loads must be ones the place's equipment lists.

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
          "isUnilateral": false,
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
- Block `type` is one of: warmup, animalFlow, strength, mobility, core, conditioning, cooldown.
$_exerciseValues
- Use repsAndWeight for externally loaded work, repsOnly for unloaded reps, durationOnly for holds, carries and intervals, repsAndDuration when each set has both.
- Every exercise needs `prescription`, a short readable summary, and `plannedSets`, one object per set in order with `type` warmup or working.
- Store load in `weightKg`, in kilograms, only when load is relevant. Use `reps` for rep work and `durationSeconds` for timed work.
- Include warmup sets for loaded strength work.
- Barbell loads are multiples of 5 lb, converted to `weightKg`; `prescription` states them in lb only. Kettlebell loads are stated in kg.
- Optional `targetIntensity` such as "RIR 2" on working sets.
- Set `isUnilateral` true for one-sided exercises and describe one side's sets only; the app doubles them.''';
  }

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

- {"action": "adjust", "row": 3, "changes": {...}} for new numbers on the same exercise. Put in `changes` ONLY what the change asks to alter: sets, reps, durationSeconds, weightKg, restSeconds, eachSide. Warm-up sets are left alone. To alter one working set: {"action": "adjust", "row": 3, "set": "last", "changes": {"reps": 8}} ("set" may also be its number). Only for ramps or warm-ups, give every set as `plannedSets` instead.
- {"action": "replace", "row": 3, "exercise": {...}} only for a DIFFERENT exercise. Leave out `plannedSets` and `restSeconds` to keep the row's.
- {"action": "add", "afterRow": 4, "exercise": {...}} (0 puts it first)
- {"action": "remove", "row": 2}
- {"action": "move", "row": 5, "afterRow": 1}
- {"action": "rounds", "row": 3, "rounds": 2} repeats that row's whole block
- {"action": "blockTitle", "row": 3, "title": "Balance practice"} renames that row's block. Give it whenever the edits leave a block title that no longer describes its exercises.
- {"action": "session", "title": "...", "reason": "..."} only when the edits leave the session's title or reason untrue. `title` names the main work. `reason` is one friendly sentence of at most about 20 words: what they asked, then how the plan fits it.

An exercise is {"name", "modality", "setMetricsStyle", "isUnilateral", "trainingKind", "looksAfter" (a list), "plannedSets": [{"type": "warmup" or "working", "reps", "durationSeconds", "weightKg"}], "restSeconds"}. Use an exact library name when one fits, else Title Case.

$_exerciseValues

Never add cardio, Zone 2, a cooldown after cardio, or a sauna, nor anything the hard exclusions rule out. A load the person states is used as stated.''';
  }

  /// [rejection] says why the reply before this one could not be used.
  String buildRevisionPrompt(
    WorkoutContext context,
    WorkoutTemplate draft, {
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
              '${exercise.isUnilateral ? ', each side' : ''}',
      ],
    ]);
    _appendSection(buffer, 'Hard exclusions', _exclusions(context));
    _appendSection(
      buffer,
      'Place',
      context.location == null
          ? const [
              'Unknown. Use only equipment the draft already uses, or none.',
            ]
          : _place(context),
    );
    _appendSection(buffer, 'Suggested loads', _loads(context));
    _appendSection(buffer, 'My exercise library', _library(context));
    if (rejection != null) {
      _appendSection(buffer, 'Your last reply could not be used', [
        rejection,
        'Reply again with the whole list of edits, without that problem.',
      ]);
    }
    return buffer.toString();
  }

  String buildUserPrompt(WorkoutContext context) {
    final buffer = StringBuffer();
    _appendSection(buffer, 'Request', [context.request.words.trim()]);
    _appendSection(buffer, 'Hard exclusions', _exclusions(context));
    _appendSection(buffer, 'Coming back', _comingBack(context));
    _appendSection(buffer, 'Place', _place(context));
    _appendSection(buffer, 'Most due', _mostDue(context));
    _appendSection(
      buffer,
      'Physical freedom (context only, respect all exclusions and avoid inferring causes)',
      context.history.freedom.coachNotes,
    );
    _appendSection(buffer, 'Complaints', _complaints(context));
    _appendSection(buffer, 'Suggested loads for main lifts', _loads(context));
    _appendSection(
      buffer,
      'Cardio, last $_cardioDays days',
      _recentCardio(context),
    );
    _appendSection(buffer, 'Strength sessions', _sessions(context));
    _appendSection(buffer, 'My goals', [
      for (final goal in context.history.goals)
        '- ${goal.title}${goal.priority == 1 ? ' (primary)' : ''}: '
            '${goal.description}',
    ]);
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
          '${exercise.looksAfter.isEmpty ? '' : ': ${[for (final area in exercise.looksAfter) area.name].join(', ')}'}',
  ];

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
      '- Sore ${ankle.label.toLowerCase()} (${ankle.severity.name}): no '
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
    final location = context.location;
    if (location != null) {
      return ['${location.name}. Equipment: ${location.equipment}'];
    }
    if (context.locations.isEmpty) return const [];
    return [
      'Not chosen. The saved places:',
      for (final saved in context.locations)
        '- ${saved.name}: ${saved.equipment}',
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
        '- ${complaint.label}: ${complaint.severity.name}, '
            '${context.history.daysAgo(checkIn.recordedAt)} days ago',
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
