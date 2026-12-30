import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/providers/health_kit_provider.dart';

import 'cardio_browse_providers.dart';
import 'cardio_detail_card.dart';

/// Stands where the heart rate line would be, saying why there is none and
/// offering whatever can fix it.
class const HeartRateNotShownCard({
  required final CardioWorkout workout,

  /// Null when Apple Health answered, but with no heart rate.
  final Object? error,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CardioDetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Heart rate', style: EText.sectionTitle),
          ELayout.vSpace.xs,
          Text(_reason, style: EText.caption),
          ..._fix(ref),
        ],
      ),
    );
  }

  String get _reason => switch (error) {
    AppleHealthUnreadable.phoneLocked =>
      AppleHealthUnreadable.phoneLocked.message,
    AppleHealthUnreadable.accessNotAsked =>
      'The heart rate line comes from Apple Health on this iPhone, and this '
          'install of Workouts has not been given access yet.',
    AppleHealthUnreadable.notOnThisDevice =>
      'The heart rate line comes from Apple Health. Open this workout on '
          'your iPhone to see it.',
    null when workout.hasRecordedHeartRate =>
      'Apple Health returned no heart rate for this workout, though some was '
          'recorded. To turn on access, open the Health app, tap your picture, '
          'then Apps, then Workouts.',
    null => 'No heart rate was recorded for this workout.',
    _ => 'Apple Health could not be read: $error',
  };

  List<Widget> _fix(WidgetRef ref) => switch (error) {
    null || AppleHealthUnreadable.notOnThisDevice => const [],
    AppleHealthUnreadable.accessNotAsked => [
      ELayout.vSpace.sm,
      FilledButton(
        onPressed: ref
            .read(healthKitPermissionProvider.notifier)
            .requestAuthorization,
        child: const Text('Allow Apple Health'),
      ),
    ],
    _ => [
      ELayout.vSpace.sm,
      FilledButton(
        onPressed: () =>
            ref.invalidate(cardioHeartRateSamplesProvider(workout.id)),
        child: const Text('Try again'),
      ),
    ],
  };
}
