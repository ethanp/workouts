import 'dart:convert';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/session.dart';

/// What the user has dialed in for sets not logged yet. A draft belongs to one
/// set of one exercise in one block, so logging that set moves past it and
/// undoing the log brings it back.
class const NextSetDrafts([
  final Map<String, SetLogInput> _inputsBySet = const {},
]) {
  /// What logging the next set of [plan] saves. A second side repeats the
  /// first, whatever was drafted. Otherwise its draft, else the default.
  SetLogInput nextSetInput(ExerciseSetPlanContext plan) {
    final SessionSetLog? firstSide = plan.firstSideToRepeat;
    if (firstSide != null) return SetLogInput.repeating(firstSide);
    return draftFor(plan) ?? plan.defaultSetLogInput;
  }

  SetLogInput? draftFor(ExerciseSetPlanContext plan) =>
      _inputsBySet[_keyFor(plan)];

  NextSetDrafts withDraft(ExerciseSetPlanContext plan, SetLogInput input) =>
      NextSetDrafts({..._inputsBySet, _keyFor(plan): input});

  static String _keyFor(ExerciseSetPlanContext plan) =>
      '${plan.block.id}/${plan.exercise.id}/${plan.loggedSetCount}';
}

/// The one copy of the drafts, read by the exercise card, the Watch and
/// whatever logs a set. Kept on disk, since a set marked on the Watch may
/// relaunch the app and must save what the Watch was showing.
class NextSetDraftsNotifier() extends Notifier<NextSetDrafts> {
  static const _prefsKey = 'next_set_drafts';

  SharedPreferences get _preferences => ref.read(sharedPreferencesProvider);

  @override
  NextSetDrafts build() {
    final String? stored = _preferences.getString(_prefsKey);
    if (stored == null) return const NextSetDrafts();
    return NextSetDrafts({
      for (final entry in (jsonDecode(stored) as Map<String, dynamic>).entries)
        entry.key: SetLogInput.fromJson(entry.value as Map<String, dynamic>),
    });
  }

  Future<void> update(ExerciseSetPlanContext plan, SetLogInput input) async {
    state = state.withDraft(plan, input);
    await _preferences.setString(_prefsKey, jsonEncode(state._inputsBySet));
  }

  Future<void> clear() async {
    state = const NextSetDrafts();
    await _preferences.remove(_prefsKey);
  }
}

final nextSetDraftsProvider =
    NotifierProvider<NextSetDraftsNotifier, NextSetDrafts>(
      NextSetDraftsNotifier.new,
    );
