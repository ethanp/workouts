import 'dart:math' as math;

import 'package:ethan_sync/ethan_sync.dart';
import 'package:collection/collection.dart';
import 'package:workouts/balance/lift_suggestion.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/balance/training_mix.dart';
import 'package:workouts/features/workout_generation/location_equipment.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/training_influence.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';

/// What the person typed, plus the one-tap place beside the text box.
class const SessionRequest({
  required final String words,
  final TrainingLocation? location,

  /// Places already worked out, which stand instead of [location] and of the
  /// ones [words] name.
  final List<TrainingLocation> settledPlaces = const [],
}) {
  bool get isBlank => words.trim().isEmpty;
}

class const WeightedLift({
  required final String exerciseName,
  required final LiftSuggestion suggestion,
});

/// Everything one session is built from, and the limits its reply is held to.
class WorkoutContext({
  required final SessionRequest request,
  required final TrainingHistory history,

  /// Today's run suggestion, null when it was not worked out.
  final RunPlan? runPlan,
  final List<BackgroundNote> backgroundNotes = const [],
  final List<TrainingInfluence> influences = const [],
  final List<WorkoutExercise> library = const [],
  final List<TrainingLocation> locations = const [],
  final List<WorkoutTemplate> templates = const [],
}) {
  static const _mostLiftsSent = 15;
  static const _longestQuotedRequest = 60;

  /// Where the session happens, empty when nothing says. A session whose words
  /// name several saved places goes to all of them, "the gym" included; else
  /// the tapped place wins over a named one.
  late final List<TrainingLocation> places = _placesAsked();

  List<TrainingLocation> _placesAsked() {
    if (request.settledPlaces.isNotEmpty) return request.settledPlaces;
    final tapped = request.location;
    final named = locations
        .where((saved) => _says(RegExp.escape(saved.name.trim())))
        .toList();
    if (_says('gym') &&
        !named.any((place) => place.isGym) &&
        tapped?.isGym != true) {
      final gym = locations.firstWhereOrNull((place) => place.isGym);
      if (gym != null) named.add(gym);
    }
    if (named.length > 1) return {?tapped, ...named}.toList();
    if (tapped == null) return named;
    // "Home, then the gym" with Home tapped still goes to the gym.
    final addsGym = _says('gym') && !tapped.isGym && named.any((p) => p.isGym);
    return [tapped, if (addsGym) ...named];
  }

  bool _says(String pattern) =>
      RegExp('\\b$pattern\\b', caseSensitive: false).hasMatch(request.words);

  /// Whether any of [places] can do [kind]; true when the place is unknown.
  bool _placesAllow(TrainingKind kind) =>
      places.isEmpty || places.any((place) => place.allows(kind));

  /// [places], or every saved one when the session names none.
  List<TrainingLocation> get _placesOrAll =>
      places.isEmpty ? locations : places;

  /// Minutes the words state outright; null for "short" and the like.
  late final int? statedMinutes = _minutesIn(request.words.toLowerCase());

  static final _cardioNamed = RegExp(
    r'elliptical|treadmill|cardio|\bbik(e|ing)\b|cycling|\brow(er|ing machine)\b|'
    r'\brun(ning)?\b|\bjog|stair ?(master|climber)|\bswim|sauna|zone ?2',
  );

  /// A length given to cardio is not the session's: that is recorded apart.
  static int? _minutesIn(String allWords) {
    final words = allWords
        .split(_clauseBreak)
        .where((clause) => !_cardioNamed.hasMatch(clause))
        .join(', ');
    final minutes = RegExp(r'(\d+)[\s-]*min').firstMatch(words);
    if (minutes != null) return int.parse(minutes.group(1)!);
    if (words.contains('half an hour') || words.contains('half hour')) {
      return 30;
    }
    if (RegExp(r'\b(an|one|1)[\s-]+hour\b').hasMatch(words)) return 60;
    return null;
  }

  /// Most due first, without what the place or the stated time rules out.
  late final List<TrainingKind> dueKinds = [
    for (final attention in history.mix.mostDueFirst)
      if (_fits(attention.kind)) attention.kind,
  ];

  bool _fits(TrainingKind kind) {
    if (!_placesAllow(kind)) return false;
    final minutes = statedMinutes;
    if (minutes == null) return true;
    return minutes >= (kind == TrainingKind.gymStrength ? 30 : 10);
  }

  /// Library exercises of a kind the place can do, sore ankles respected.
  /// Unclassified ones are kept.
  late final List<WorkoutExercise> offeredLibrary = [
    for (final exercise in library)
      if (allowsExercise(exercise.name))
        if (exercise.trainingKind == null ||
            _placesAllow(exercise.trainingKind!))
          exercise,
  ];

  /// The templates a request can name: not the ones built for a request.
  late final List<WorkoutTemplate> savedWorkouts = templates
      .where((template) => !template.isFromRequest)
      .toList();

  /// Exercises of [template] that today's hard exclusions rule out.
  List<String> ruledOutIn(WorkoutTemplate template) => [
    for (final block in template.blocks)
      for (final exercise in block.exercises)
        if (!allowsExercise(exercise.name)) exercise.name,
  ];

  /// The saved workout [proposed] picks. Null when it picks none, when no
  /// single template has that exact name (case aside), or when the template
  /// holds something ruled out today.
  WorkoutTemplate? savedWorkoutPickedBy(LlmWorkoutSession proposed) {
    final name = proposed.savedWorkout.trim().toLowerCase();
    final named = savedWorkouts
        .where((template) => template.name.trim().toLowerCase() == name)
        .toList();
    if (named.length != 1 || ruledOutIn(named.single).isNotEmpty) return null;
    return named.single;
  }

  /// Why a picked saved workout: the reply's sentence, else the request.
  String reasonForSavedWorkout(LlmWorkoutSession proposed) =>
      proposed.reason.trim().isEmpty ? _quotedRequest : proposed.reason.trim();

  List<BodyComplaint> get soreAnkles => history.soreAnkles;

  bool allowsExercise(String exerciseName) =>
      !history.hasSoreAnkle ||
      !LlmExercise.isRuledOutByASoreAnkle(exerciseName);

  /// Weighted lifts, most recently done first.
  late final List<WeightedLift> weightedLifts = [
    for (final performances
        in history.performancesByExercise.values
            .sortedBy((performances) => performances.last.performedAt)
            .reversed)
      if (allowsExercise(performances.last.exercise.name))
        if (suggestionFor(performances.last.exercise) case final suggestion?)
          if (suggestion.lastWeight != null)
            WeightedLift(
              exerciseName: performances.last.exercise.name,
              suggestion: suggestion,
            ),
  ].take(_mostLiftsSent).toList();

  /// Steps kettlebells and clubs through the weights at [places], or at any
  /// saved place when the session names none.
  LiftSuggestion? suggestionFor(WorkoutExercise exercise) =>
      history.liftSuggestion(
        exercise,
        availableWeights: [
          for (final place in _placesOrAll) ...place.weightsFor(exercise),
        ],
      );

  /// [proposed] without what a sore ankle rules out, with kettlebell and club
  /// loads moved to ones the place has, no barbell, kettlebell or club set
  /// heavier than the suggested load (the lightest one there for a first time),
  /// and with a reason. A load typed in the request is kept unless the person
  /// is coming back from a gap.
  ///
  /// Throws [LlmException] when nothing is left to do, or an exercise came
  /// without sets (the library stores none to fall back on).
  LlmWorkoutSession withinLimits(LlmWorkoutSession proposed) {
    final blocks = [
      for (final block in proposed.blocks)
        block.copyWith(
          exercises: [
            for (final exercise in block.exercises)
              if (allowsExercise(exercise.name)) withLimitedLoads(exercise),
          ],
        ),
    ].where((block) => block.exercises.isNotEmpty).toList();
    if (blocks.isEmpty) {
      throw LlmException('The reply had no exercise that can be done today.');
    }
    if (blocks.any(
      (block) =>
          block.exercises.any((exercise) => exercise.plannedSets.isEmpty),
    )) {
      throw LlmException('The reply left out the sets for an exercise.');
    }
    final session = proposed.copyWith(blocks: blocks);
    if (session.reason.trim().isNotEmpty) {
      return session.copyWith(reason: session.reason.trim());
    }
    return session.copyWith(reason: _reasonFromBalance(session));
  }

  /// Kilograms; pounds stored as kilograms differ in the last digits.
  static const _sameLoad = 0.25;

  static final _statedLoad = RegExp(
    r'\s*(?:@|\bat\b|\bwith\b)?\s*\d+(?:\.\d+)?\s*(?:kg|kgs|lbs?|pounds?)\b',
    caseSensitive: false,
  );

  /// Each set's load becomes the heaviest owned one at or below it, else the
  /// lightest.
  LlmExercise _withOwnedLoads(LlmExercise proposed) {
    final known = _inLibrary(proposed.name);
    final gear = [
      proposed.name,
      known?.equipment ?? '',
      if (_kindOf(proposed) == TrainingKind.heavyClub) 'club',
    ].join(' ');
    final owned = [
      for (final place in _placesOrAll) ...place.weightsForGear(gear),
    ].sortedBy<num>((weight) => weight.kilograms);
    if (owned.isEmpty) return proposed;

    final typed = _typedLoad(proposed.name);
    var changed = false;
    final sets = [
      for (final set in proposed.plannedSets)
        if (set.weight case final weight? when !_isSameLoad(weight, typed))
          set.copyWith(
            weight: () {
              final fitted =
                  owned.lastWhereOrNull(
                    // Allows for pounds having been rounded to kilograms.
                    (held) => held.kilograms <= weight.kilograms + _sameLoad,
                  ) ??
                  owned.first;
              if ((fitted.kilograms - weight.kilograms).abs() > _sameLoad) {
                changed = true;
              }
              return fitted;
            }(),
          )
        else
          set,
    ];
    return changed ? _replanned(proposed, sets) : proposed;
  }

  /// The coach turns pounds into rounded kilograms (15.9 kg for 35 lb) and can
  /// name a weight the equipment skips. A load typed in the request stays.
  LlmExercise _withLoadsOnEquipment(LlmExercise proposed) {
    final exercise =
        _inLibrary(proposed.name) ??
        history
            .performancesByExercise[proposed.name.trim().toLowerCase()]
            ?.lastOrNull
            ?.exercise ??
        WorkoutExercise(
          id: '',
          name: proposed.name,
          modality: proposed.modality,
          prescription: '',
          trainingKind: proposed.trainingKind,
        );
    final typed = _typedLoad(proposed.name);
    final fitted = exercise.onEquipment(proposed.plannedSets);
    var changed = false;
    final sets = [
      for (final (index, set) in proposed.plannedSets.indexed)
        if (set.weight case final weight? when !_isSameLoad(weight, typed))
          () {
            final onEquipment = fitted[index];
            if (!_isSameLoad(weight, onEquipment.weight)) changed = true;
            return onEquipment;
          }()
        else
          set,
    ];
    return changed
        ? _replanned(proposed, sets)
        : proposed.copyWith(plannedSets: sets);
  }

  LoadedImplement? _implementOf(LlmExercise proposed) {
    final last = history
        .performancesByExercise[proposed.name.trim().toLowerCase()]
        ?.lastOrNull
        ?.exercise;
    return LoadedImplement.of(
      proposed.name,
      equipment: last?.equipment ?? _inLibrary(proposed.name)?.equipment,
      kind: _kindOf(proposed) ?? last?.trainingKind,
    );
  }

  static bool _isSameLoad(Weight load, Weight? other) =>
      other != null && (load.kilograms - other.kilograms).abs() <= _sameLoad;

  static final _clauseBreak = RegExp(r'[,;]|\.(?!\d)|\band\b|\bthen\b');

  /// A number that is not a time, a count or half of "3x5".
  static final _loadNumber = RegExp(
    r'(?<![\dx.]\s?)\b(\d+(?:\.\d+)?)(?![\d.]*\s*-?\s*(?:min|hour|hr|sec|rep|set|round|week|day|x|%))'
    r'\s*(kg|kilo|lb|pound)?',
  );

  /// The load the request states for this exercise: a number in the same
  /// clause as a word of its name or its implement. Without a unit it is read
  /// as kilograms for kettlebells and pounds otherwise.
  Weight? _typedLoad(String exerciseName) {
    final name = exerciseName.toLowerCase();
    final words = [
      for (final word in name.split(RegExp(r'[^a-z]+')))
        if (word.length >= 4 && word != 'with') word,
      if (name.contains('kettlebell')) 'bell',
    ];
    final stated = <Weight>[];
    for (final clause in request.words.toLowerCase().split(_clauseBreak)) {
      if (!words.any(clause.contains)) continue;
      for (final match in _loadNumber.allMatches(clause)) {
        final number = double.parse(match.group(1)!);
        final unit = match.group(2);
        final kilograms = unit == null
            ? name.contains('kettlebell') ||
                  (_inLibrary(exerciseName)?.trainingKind ==
                      TrainingKind.kettlebellFunctional)
            : unit.startsWith('k');
        stated.add(
          kilograms ? Weight.kilograms(number) : Weight.pounds(number),
        );
      }
    }
    return maxBy(stated, (weight) => weight.kilograms);
  }

  /// Weights at the session's place, or at every saved place when it names none
  /// or that one lists no such implement.
  List<Weight> _ownedFor(String gear) {
    final here = [for (final place in places) ...place.weightsForGear(gear)];
    final owned = here.isNotEmpty
        ? here
        : [for (final place in locations) ...place.weightsForGear(gear)];
    return owned.sortedBy<num>((weight) => weight.kilograms);
  }

  /// The heaviest [proposed] may be planned at: the suggestion for a lift done
  /// before, else the lightest kettlebell or club or the empty bar; a load
  /// typed in the request counts. Null for any other exercise, or when no
  /// weight is known.
  Weight? startingLoadFor(LlmExercise proposed) {
    final implement = _implementOf(proposed);
    if (implement == null) return null;
    final fixed = implement == LoadedImplement.kettlebellOrClub;
    final last = history
        .performancesByExercise[proposed.name.trim().toLowerCase()]
        ?.lastOrNull;
    // A kettlebell or club known only by its training kind is given its
    // equipment, so the weights listed for it are found.
    final equipment =
        last?.exercise.equipment ??
        _inLibrary(proposed.name)?.equipment ??
        (!fixed
            ? 'Barbell'
            : LoadedImplement.of(proposed.name) != null
            ? null
            : _kindOf(proposed) == TrainingKind.heavyClub
            ? 'Club'
            : 'Kettlebell');
    final owned = fixed
        ? _ownedFor('${proposed.name} ${equipment ?? ''}')
        : const <Weight>[];

    Weight? cap = last == null
        ? (fixed ? owned.firstOrNull : Weight.pounds(45))
        : suggestionFor(last.exercise.copyWith(equipment: equipment))
              ?.suggestedWeight;

    final typed = _typedLoad(proposed.name);
    if (typed != null) {
      final comingBack =
          history.returnAfterGap != null ||
          (last != null &&
              history.daysAgo(last.performedAt) >=
                  ReturnAfterGap.shortestGapDays);
      if (!comingBack) {
        cap = last == null || cap == null || typed.kilograms > cap.kilograms
            ? typed
            : cap;
      } else if (cap == null || typed.kilograms < cap.kilograms) {
        cap = typed;
      }
    }
    return cap;
  }

  /// Why [proposed] cannot be brought into the session, in words for the
  /// person; null when it can.
  String? whyLeftOut(LlmExercise proposed) {
    if (!allowsExercise(proposed.name)) {
      return '${proposed.name} is ruled out by a sore ankle';
    }
    if (!hasGearFor(proposed)) {
      return 'no gear for ${proposed.name} at '
          '${places.map((place) => place.name).join(' or ')}';
    }
    return null;
  }

  /// False for new work none of the session's places has gear for, unless the words
  /// name it. Anything goes when the place is unknown.
  bool hasGearFor(LlmExercise proposed) {
    if (places.isEmpty) return true;
    if (request.words.toLowerCase().contains(proposed.name.toLowerCase())) {
      return true;
    }
    final kind = _kindOf(proposed);
    if (kind != null && !_placesAllow(kind)) return false;
    return _implementOf(proposed) != LoadedImplement.barbell ||
        _placesAllow(TrainingKind.gymStrength);
  }

  /// [proposed] with its loads held to what the place has, to the starting
  /// load, and to weights the equipment has, as [withinLimits] does for a whole
  /// session.
  LlmExercise withLimitedLoads(LlmExercise proposed) =>
      _withLoadsOnEquipment(_withinStartingLoad(_withOwnedLoads(proposed)));

  /// This context for a change that concerns [exerciseName] alone, so a load
  /// its words state is read as that exercise's.
  WorkoutContext about(String exerciseName) => WorkoutContext(
    request: SessionRequest(
      words: '$exerciseName ${request.words}',
      location: request.location,
      settledPlaces: request.settledPlaces,
    ),
    history: history,
    backgroundNotes: backgroundNotes,
    influences: influences,
    library: library,
    locations: locations,
    templates: templates,
  );

  LlmExercise _withinStartingLoad(LlmExercise proposed) {
    final limit = startingLoadFor(proposed);
    if (limit == null) return proposed;
    final fixed = _implementOf(proposed) == LoadedImplement.kettlebellOrClub;
    final last = history
        .performancesByExercise[proposed.name.trim().toLowerCase()]
        ?.lastOrNull;
    final typed = _typedLoad(proposed.name);
    final owned = fixed
        ? _ownedFor(
            '${proposed.name} ${_inLibrary(proposed.name)?.equipment ?? ''} '
            '${_kindOf(proposed) == TrainingKind.heavyClub ? 'club' : 'kettlebell'}',
          )
        : const <Weight>[];

    bool passesCap(PlannedSet set) =>
        set.weight != null &&
        set.weight!.kilograms > limit.kilograms + _sameLoad;
    final tooHeavy = proposed.plannedSets.where(passesCap);
    if (tooHeavy.isEmpty) return proposed;

    final share =
        limit.kilograms / tooHeavy.map((set) => set.weight!.kilograms).max;
    final heaviestKeptWarmup = [
      for (final set in proposed.plannedSets)
        if (set.isWarmup && !passesCap(set)) ?set.weight?.kilograms,
    ].maxOrNull;

    Weight warmup(Weight planned) {
      final scaled = Weight.kilograms(planned.kilograms * share);
      final Weight loadable;
      if (owned.isNotEmpty) {
        loadable =
            owned.lastWhereOrNull(
              (held) => held.kilograms <= scaled.kilograms + _sameLoad,
            ) ??
            owned.first;
      } else if (!fixed) {
        loadable = Weight.pounds(((scaled.pounds + 0.01) / 5).floor() * 5);
      } else {
        loadable = Weight.kilograms(
          ((scaled.kilograms + 0.01) / 2.5).floor() * 2.5,
        );
      }
      // Keeps the ramp rising past the warm-ups left as they were.
      final floor = math.min(heaviestKeptWarmup ?? 0, limit.kilograms);
      return Weight.kilograms(loadable.kilograms.clamp(floor, limit.kilograms));
    }

    // Nothing is lighter than the empty bar, so a first time drops the
    // warm-ups that would pass it.
    final onTheEmptyBar = last == null && !fixed && typed == null;
    return _replanned(proposed, [
      for (final set in proposed.plannedSets)
        if (!passesCap(set))
          set
        else if (!set.isWarmup)
          set.copyWith(weight: limit)
        else if (!onTheEmptyBar)
          set.copyWith(weight: warmup(set.weight!)),
    ]);
  }

  /// A prescription that named a load loses it, so the two agree.
  LlmExercise _replanned(LlmExercise proposed, List<PlannedSet> sets) =>
      proposed.copyWith(
        plannedSets: sets,
        prescription: proposed.prescription.replaceAll(_statedLoad, '').trim(),
      );

  WorkoutExercise? _inLibrary(String exerciseName) => library.firstWhereOrNull(
    (exercise) =>
        exercise.name.toLowerCase() == exerciseName.trim().toLowerCase(),
  );

  String get _quotedRequest {
    final asked = request.words
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[.!?]+$'), '');
    return asked.length > _longestQuotedRequest
        ? 'Built from what you asked.'
        : 'You asked: "$asked".';
  }

  String _reasonFromBalance(LlmWorkoutSession session) {
    final opening = _quotedRequest;
    final gap = history.returnAfterGap;
    if (gap != null) return '$opening ${gap.sentence}';

    // As the training mix counts: a warm-up or cooldown beside other work is
    // not training of its kind.
    final mainBlocks = session.blocks.where(
      (block) => block.type != 'warmup' && block.type != 'cooldown',
    );
    final kindsInSession = {
      for (final block in mainBlocks.isEmpty ? session.blocks : mainBlocks)
        for (final exercise in block.exercises) ?_kindOf(exercise),
    };
    final due = dueKinds.firstWhereOrNull(kindsInSession.contains);
    return due == null ? opening : '$opening ${due.dueSentence}.';
  }

  TrainingKind? _kindOf(LlmExercise proposed) =>
      _inLibrary(proposed.name)?.trainingKind ?? proposed.trainingKind;
}
