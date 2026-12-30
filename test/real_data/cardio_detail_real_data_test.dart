import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/cardio/cardio_browse_providers.dart';
import 'package:workouts/features/cardio/cardio_detail_screen.dart';
import 'package:workouts/features/cardio/stamina_by_workout_chart.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';

import '../progress/progress_test_app.dart';
import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

void main() {
  final RealDataSnapshot snapshot = RealDataSnapshot.ofPackageUnderTest();
  final bool isNotExported = snapshot.skipReasonUntilExported != null;
  late List<CardioWorkout> workouts;

  setUpAll(() async {
    if (isNotExported) return;
    final database = await snapshot.openWith(schema);
    workouts = await CardioRepositoryPowerSync(database)
        .watchCardioWorkouts()
        .first;
    await database.close();
  });

  for (final type in CardioType.values) {
    testWidgets('the latest ${type.displayName} lays out with its neighbors', (
      tester,
    ) async {
      final latest = workouts
          .where((workout) => workout.activityType == type)
          .firstOrNull;
      if (latest == null) return;
      await RenderedScreen.show(
        tester,
        home: EMainTabScreen(
          tabs: [
            EMainTab(
              icon: Icons.insights,
              label: 'Progress',
              screen: CardioDetailScreen(workout: latest),
            ),
            const EMainTab(
              icon: Icons.map_outlined,
              label: 'Program',
              screen: SizedBox(),
            ),
          ],
        ),
        overrides: [
          ...recordsOf(
            MadeUpPerson(cardioWorkouts: workouts),
            now: snapshot.exportedAt,
          ),
          cardioHeartRateSamplesProvider(
            latest.id,
          ).overrideWith((ref) => throw AppleHealthUnreadable.accessNotAsked),
          cardioRoutePointsProvider(latest.id)
              .overrideWith((ref) async => const []),
          cardioWorkoutEventsProvider(latest.id)
              .overrideWith((ref) => Stream.value(const [])),
        ],
        body: (rendered) async {
          await rendered.capture('real_${type.name}');
          await tester.scrollUntilVisible(
            find.byType(StaminaByWorkoutChart),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await rendered.settle();
          await rendered.capture('real_${type.name}_compare_recent');
        },
      );
    }, skip: isNotExported);
  }
}
