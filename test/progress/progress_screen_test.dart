import 'package:ethan_ui/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/history/apple_health_sync_button.dart';
import 'package:workouts/features/progress/answer_card.dart';
import 'package:workouts/features/progress/answer_trends.dart';
import 'package:workouts/features/progress/physical_freedom_screen.dart';
import 'package:workouts/models/cardio_type.dart';

import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/services/repositories/movement_self_checks_repository.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';
import 'progress_test_app.dart';

Finder _card(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(AnswerCard));

Finder _onCard(String title, String text) =>
    find.descendant(of: _card(title), matching: find.textContaining(text));

Future<void> _showProgress(
  WidgetTester tester,
  MadeUpPerson person,
  Future<void> Function(ERenderedScreen rendered) body, {
  MovementSelfChecksRepository? selfChecks,
  List<TrainingLocation> locations = const [],
}) => showWorkoutsScreen(
  tester,
  home: progressInTabs(),
  overrides: recordsOf(person, selfChecks: selfChecks, locations: locations),
  body: (rendered) async {
    await openProgressTab(rendered, tester);
    await body(rendered);
  },
);

Future<void> _scrollTo(WidgetTester tester, Finder target) => tester
    .scrollUntilVisible(target, 300, scrollable: find.byType(Scrollable).first);

void main() {
  testWidgets('the iPhone header offers the Apple Health sync and explains it '
      'on a long press', (tester) async {
    await _showProgress(tester, MadeUpPerson.a(), (rendered) async {
      await rendered.capture('progress_sync_button');
      await tester.longPress(find.text('Sync Health'));
      await rendered.settle();
      expect(find.text(AppleHealthSyncButton.explanation), findsOneWidget);
      await rendered.capture('progress_sync_explained');
    });
  });

  testWidgets('with the same attendance, A reads better than B', (
    tester,
  ) async {
    expect(MadeUpPerson.a().sessions.length, MadeUpPerson.b().sessions.length);
    await _showProgress(tester, MadeUpPerson.a(), (_) async {
      expect(_onCard('Strength', 'Better'), findsOneWidget);
      // The caption and the sentence compare the same two sets.
      expect(_onCard('Strength', '115 lb x 5 → 135 lb x 5'), findsOneWidget);
      expect(
        _onCard('Strength', '135 lb x 5, from 115 lb x 5'),
        findsOneWidget,
      );
    });
  });

  testWidgets(
    'the cardio points chart leads, then Strength and Physical freedom',
    (tester) async {
      await _showProgress(tester, MadeUpPerson.a(), (_) async {
        expect(
          tester
              .widgetList<AnswerCard>(
                find.byType(AnswerCard, skipOffstage: false),
              )
              .map((card) => card.answer.title),
          ['Strength'],
        );
        expect(
          tester.getTopLeft(find.byType(AnswerCard)).dy,
          lessThan(
            tester.getTopLeft(find.byType(FreedomCard, skipOffstage: false)).dy,
          ),
        );
        expect(
          tester.getTopLeft(find.text('Cardio points')).dy,
          lessThan(tester.getTopLeft(find.byType(AnswerCard)).dy),
        );
      });
    },
  );

  testWidgets('B reads steady in strength', (tester) async {
    await _showProgress(tester, MadeUpPerson.b(), (_) async {
      expect(_onCard('Strength', 'Steady'), findsOneWidget);
      expect(_onCard('Strength', '95 lb x 5 → 95 lb x 5'), findsOneWidget);
      expect(_onCard('Strength', 'Next time: try 100 lb'), findsOneWidget);
    });
  });

  testWidgetsAtScreenshotMoment(
    'after a long gap the last session is named once',
    (tester) async {
      await _showProgress(tester, MadeUpPerson.c(), (_) async {
        expect(find.text('Last session Jan 7, 10 weeks ago.'), findsOneWidget);
      });
    },
  );

  testWidgets('a kettlebell steps to the next bell that exists', (
    tester,
  ) async {
    final swing = MadeUpPerson.weightedExercise(
      name: 'Kettlebell Swing',
      kind: TrainingKind.kettlebellFunctional,
      weight: Weight.kilograms(16),
    );
    final person = MadeUpPerson(
      sessions: [
        for (var weeksBack = 7; weeksBack >= 0; weeksBack--)
          MadeUpPerson.session(daysAgo: 7 * weeksBack + 1, exercises: [swing]),
      ],
    );
    const home = TrainingLocation(
      id: 'made-up-home',
      name: 'Home',
      equipment: 'Kettlebells 12, 16, 24 kg',
    );
    await _showProgress(tester, person, locations: const [home], (_) async {
      expect(_onCard('Strength', 'Next time: try 24 kg'), findsOneWidget);
    });
  });

  testWidgets('no history reads as not enough yet', (tester) async {
    await _showProgress(tester, MadeUpPerson(), (rendered) async {
      expect(_onCard('Strength', 'Not enough yet'), findsWidgets);
      expect(find.byType(AnswerTrend), findsNothing);
      await _scrollTo(tester, find.text('No activity yet'));
      expect(find.text('Cardio'), findsNothing);
    });
  });

  testWidgets('no running charts without an outdoor run', (tester) async {
    await _showProgress(tester, MadeUpPerson.a(), (_) async {
      await _scrollTo(tester, find.text('Zone Distribution'));
      expect(find.text('Run Distance'), findsNothing);
      expect(find.text('Run Trends'), findsNothing);
    });
  });

  testWidgets('running charts appear once there is an outdoor run', (
    tester,
  ) async {
    final person = MadeUpPerson(
      cardioWorkouts: [
        MadeUpPerson.cardio(
          daysAgo: 3,
          zoneTwoMinutes: 30,
          type: CardioType.outdoorRun,
        ),
      ],
    );
    await _showProgress(tester, person, (_) async {
      await _scrollTo(tester, find.text('Zone Distribution'));
      expect(find.text('Run Distance'), findsOneWidget);
      expect(find.text('Run Trends'), findsOneWidget);
    });
  });

  testWidgets('old checks remain readable without a new test', (tester) async {
    await _showProgress(tester, MadeUpPerson.a(), (rendered) async {
      await _scrollTo(tester, find.text('Physical freedom'));
      await tester.tap(find.text('Physical freedom'));
      await rendered.settle();
      final archive = find.text('Earlier movement checks');
      await tester.ensureVisible(archive);
      await rendered.settle();
      await tester.tap(archive);
      await rendered.settle();
      expect(find.textContaining('Balance L/R'), findsWidgets);
    });
  });
}
