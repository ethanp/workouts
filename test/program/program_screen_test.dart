import 'dart:async';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/app/workouts_home.dart';
import 'package:workouts/features/library/exercise_why.dart';
import 'package:workouts/features/library/hr_zones_reference_tile.dart';
import 'package:workouts/features/program/program_screen.dart';
import 'package:workouts/features/program/program_section.dart';
import 'package:workouts/features/settings/settings_screen.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';

import '../support/fake_health_kit_bridge.dart';
import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';
import 'program_test_app.dart';

final _screens = {
  'phone': EScreenFixture.ethansIphone,
  'mac': EScreenFixture.macWindow(width: 1100, height: 800),
};

/// Text that only the section's own list shows.
const _listedOnlyInSection = {
  ProgramSection.goals: '225x5 squat set',
  ProgramSection.templates: 'Full gym session',
  ProgramSection.exercises: 'Mystery Carry',
  ProgramSection.background: 'Prefers mornings.',
  ProgramSection.influences: 'A made-up coach',
  ProgramSection.locations: 'Barbell, rack, cables',
};

class _IdleHostHealth() extends HostHealthController {
  @override
  Future<HostHealthState> probe() async => state;
}

class _NoSync() extends Fake implements SyncEnsure {
  @override
  Future<void> ensureConnected() async {}
}

/// What Settings reads, with nothing to connect to.
final _settingsRecords = [
  syncConfigProvider.overrideWithValue(
    SyncConfig(
      hostResolution: const HostResolutionSettings(
        candidates: ['localhost'],
        probePort: 1,
      ),
      ports: const SyncPorts(powersync: 1, postgrest: 2, llmProxy: 3),
      jwtCredentials: const PowerSyncJwtCredentials(
        secret: 'made-up',
        keyId: 'made-up',
      ),
      schema: schema,
      databasePath: () async => '',
      upload: UploadSettings(
        strategy: TieredBatchUploadStrategy(dependencies: {}),
      ),
    ),
  ),
  powerSyncDatabaseManagerProvider.overrideWith(
    (ref) => Completer<PowerSyncDatabaseManager>().future,
  ),
  hostHealthProvider.overrideWith(_IdleHostHealth.new),
  syncEnsureProvider.overrideWithValue(_NoSync()),
  pendingUploadCountProvider.overrideWith((ref) => Stream.value(0)),
  healthKitBridgeProvider.overrideWithValue(FakeHealthKitBridge()),
];

Future<void> _open(
  WidgetTester tester,
  RenderedScreen rendered,
  Finder target,
) async {
  await tester.ensureVisible(target);
  await rendered.settle();
  await tester.tap(target);
  await rendered.settle();
}

Future<void> _goBack(WidgetTester tester, RenderedScreen rendered) =>
    _open(tester, rendered, find.byTooltip('Back').last);

Finder _tab(String label) =>
    find.descendant(of: find.byType(ETabBar), matching: find.text(label));

Finder _programRow(ProgramSection section) => find.descendant(
  of: find.byType(ProgramScreen),
  matching: find.widgetWithText(ListTile, section.label),
);

/// Nothing on screen makes a workout.
void _expectNoWayToMakeAWorkout() {
  expect(find.textContaining('Generate workout'), findsNothing);
  expect(find.byTooltip('Generate workout'), findsNothing);
  expect(find.textContaining('Today’s Workout'), findsNothing);
}

void main() {
  for (final MapEntry(key: window, value: screen) in _screens.entries) {
    testWidgets('three tabs open, each with Settings, on the $window', (
      tester,
    ) async {
      await RenderedScreen.show(
        tester,
        screen: screen,
        home: const WorkoutsHome(),
        overrides: [...appRecordsOf(MadeUpPerson.a()), ..._settingsRecords],
        body: (rendered) async {
          for (final label in ['Today', 'Progress', 'Program']) {
            await _open(tester, rendered, _tab(label));
            await rendered.capture('${window}_tab_${label.toLowerCase()}');
            await _open(
              tester,
              rendered,
              find.byTooltip('Settings').hitTestable(),
            );
            expect(find.byType(SettingsScreen), findsOneWidget);
            await rendered.capture(
              '${window}_settings_from_${label.toLowerCase()}',
            );
            await _goBack(tester, rendered);
            expect(find.byType(SettingsScreen), findsNothing);
          }
          expect(_tab('Library'), findsNothing);
          expect(_tab('Settings'), findsNothing);
        },
      );
    });

    testWidgets('all the Library held is reachable from Program on the '
        '$window, and none of it makes a workout', (tester) async {
      await RenderedScreen.show(
        tester,
        screen: screen,
        home: const WorkoutsHome(),
        overrides: appRecordsOf(MadeUpPerson.a()),
        body: (rendered) async {
          await _open(tester, rendered, _tab('Program'));
          await rendered.captureScrolled('${window}_program_a');
          await tester.scrollUntilVisible(
            find.byType(HrZonesReferenceTile),
            200,
            scrollable: find
                .descendant(
                  of: find.byType(ProgramScreen),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          _expectNoWayToMakeAWorkout();

          for (final section in ProgramSection.values) {
            await _open(tester, rendered, _programRow(section));
            expect(
              find.textContaining(_listedOnlyInSection[section]!),
              findsWidgets,
              reason: section.label,
            );
            expect(
              find.byTooltip('Add'),
              section.canAdd ? findsOneWidget : findsNothing,
            );
            _expectNoWayToMakeAWorkout();
            await rendered.capture('${window}_section_${section.name}');
            if (section == ProgramSection.templates) {
              await _open(tester, rendered, find.text('Full gym session'));
              expect(find.text('Main lift'), findsOneWidget);
              expect(find.text('3 x 5 @ 135lb'), findsOneWidget);
              expect(find.text('3 x 5 reps'), findsOneWidget);
              _expectNoWayToMakeAWorkout();
              expect(
                find.widgetWithText(FilledButton, 'Start workout'),
                findsOneWidget,
              );
              await rendered.capture('${window}_template_detail');
              await _goBack(tester, rendered);
            }
            if (section.canAdd) {
              await _open(tester, rendered, find.byTooltip('Add'));
              expect(find.byType(BottomSheet), findsOneWidget);
              await rendered.capture('${window}_add_${section.name}');
              await tester.tapAt(const Offset(20, 60));
              await rendered.settle();
              expect(find.byType(BottomSheet), findsNothing);
            }
            await _goBack(tester, rendered);
          }
        },
      );
    });

    testWidgets('Program with no history on the $window', (tester) async {
      await RenderedScreen.show(
        tester,
        screen: screen,
        home: const WorkoutsHome(),
        overrides: appRecordsOf(MadeUpPerson()),
        body: (rendered) async {
          await _open(tester, rendered, _tab('Program'));
          expect(find.textContaining('Not done'), findsNothing);
          expect(find.textContaining(' ago'), findsNothing);
          expect(find.textContaining('None is owed.'), findsOneWidget);
          await rendered.captureScrolled('${window}_program_no_history');
        },
      );
    });

    for (final (String name, WorkoutExercise exercise) in [
      ('explained', explainedExercise),
      ('unexplained', unexplainedExercise),
    ]) {
      testWidgets('why, for an $name exercise on the $window', (tester) async {
        await RenderedScreen.show(
          tester,
          screen: screen,
          home: const WorkoutsHome(),
          overrides: appRecordsOf(MadeUpPerson.a()),
          body: (rendered) async {
            await _open(tester, rendered, _tab('Program'));
            await _open(
              tester,
              rendered,
              _programRow(ProgramSection.exercises),
            );
            await _open(tester, rendered, find.text(exercise.name));
            expect(find.byType(ExerciseWhySheet), findsOneWidget);
            final bool explained = exercise == explainedExercise;
            expect(
              find.text('Why am I doing this?'),
              explained ? findsOneWidget : findsNothing,
            );
            expect(
              find.byType(ExerciseWhy),
              explained ? findsOneWidget : findsNothing,
            );
            if (explained) {
              expect(find.text('Gym Strength'), findsOneWidget);
              expect(
                find.text('Looks after leg strength, core and hips.'),
                findsOneWidget,
              );
            }
            await rendered.capture('${window}_exercise_$name');
          },
        );
      });
    }
  }

  testWidgets('the mix says when each kind was last done', (tester) async {
    await RenderedScreen.show(
      tester,
      home: const EScaffoldShell(body: ProgramScreen()),
      overrides: appRecordsOf(MadeUpPerson.c()),
      body: (rendered) async {
        expect(find.text('10 weeks ago'), findsOneWidget);
        expect(find.textContaining('Not done'), findsNothing);
        expect(find.text('Looks after rotation and shoulders'), findsOneWidget);
      },
    );
  });
}
