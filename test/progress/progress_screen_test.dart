import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/progress/answer_card.dart';
import 'package:workouts/features/progress/answer_trends.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/movement_self_check.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';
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
  Future<void> Function(RenderedScreen rendered) body, {
  MovementSelfChecksRepository? selfChecks,
  BodyCheckInsRepository? checkIns,
  List<TrainingLocation> locations = const [],
}) => RenderedScreen.show(
  tester,
  home: progressInTabs(),
  overrides: recordsOf(
    person,
    selfChecks: selfChecks,
    checkIns: checkIns,
    locations: locations,
  ),
  body: (rendered) async {
    await openProgressTab(rendered, tester);
    await body(rendered);
  },
);

Future<void> _scrollTo(WidgetTester tester, Finder target) => tester
    .scrollUntilVisible(target, 300, scrollable: find.byType(Scrollable).first);

void main() {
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
      expect(_onCard('Comfort', 'Better'), findsOneWidget);
    });
  });

  testWidgets('B reads steady in strength and comfort', (tester) async {
    await _showProgress(tester, MadeUpPerson.b(), (_) async {
      expect(_onCard('Strength', 'Steady'), findsOneWidget);
      expect(_onCard('Strength', '95 lb x 5 → 95 lb x 5'), findsOneWidget);
      expect(_onCard('Strength', 'Next time: try 100 lb'), findsOneWidget);
      expect(_onCard('Comfort', 'Steady'), findsOneWidget);
    });
  });

  testWidgets('after a long gap the last session is named once', (
    tester,
  ) async {
    await _showProgress(tester, MadeUpPerson.c(), (_) async {
      expect(find.text('Last session Apr 8, 10 weeks ago.'), findsOneWidget);
    });
  });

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

  testWidgets('no history reads as not enough yet everywhere', (tester) async {
    await _showProgress(tester, MadeUpPerson(), (rendered) async {
      for (final title in ['Comfort', 'Strength', 'Stamina', 'Movement']) {
        await _scrollTo(tester, _card(title));
        expect(_onCard(title, 'Not enough yet'), findsWidgets);
      }
      expect(find.byType(AnswerTrend), findsNothing);
      await _scrollTo(tester, find.text('No activity yet'));
      expect(find.text('Cardio'), findsNothing);
    });
  });

  testWidgets('the first check-in can be made from the Comfort card', (
    tester,
  ) async {
    final checkIns = _CheckInsInMemory();
    addTearDown(checkIns.close);
    await _showProgress(tester, MadeUpPerson(), checkIns: checkIns, (
      rendered,
    ) async {
      await rendered.capture('comfort_card_no_check_ins');
      await tester.tap(_card('Comfort'));
      await rendered.settle();
      await rendered.capture('comfort_no_check_ins');
      await tester.tap(find.text('All good'));
      await rendered.settle();

      expect(checkIns.stored.single.isAllGood, isTrue);
      expect(find.text('All good.'), findsOneWidget);
      expect(find.text('Bothering you, by week'), findsOneWidget);
      expect(find.textContaining('1 check-in so far'), findsOneWidget);
      await rendered.capture('comfort_first_check_in');
    });
  });

  testWidgets('cardio without heart rate shows as missing, not zero', (
    tester,
  ) async {
    final person = MadeUpPerson(
      cardioWorkouts: [
        for (var weeksBack = 1; weeksBack <= 8; weeksBack++)
          MadeUpPerson.cardio(
            daysAgo: 7 * weeksBack,
            zoneTwoMinutes: weeksBack == 2 ? null : 90,
          ),
      ],
    );
    await _showProgress(tester, person, (rendered) async {
      expect(_onCard('Stamina', 'no heart rate'), findsOneWidget);
      await tester.tap(_card('Stamina'));
      await rendered.settle();
      expect(find.text('?'), findsOneWidget);
      expect(
        find.text('Week of 6/1: 1 of 1 workout without heart rate'),
        findsOneWidget,
      );
      expect(find.text('Running ease'), findsNothing);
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

  testWidgets('saving a self-check updates Movement', (tester) async {
    final selfChecks = _SelfChecksInMemory([
      MadeUpPerson.selfCheck(daysAgo: 30, balanceSeconds: 10),
    ]);
    addTearDown(selfChecks.close);
    await _showProgress(tester, MadeUpPerson(), selfChecks: selfChecks, (
      rendered,
    ) async {
      await _scrollTo(tester, _card('Movement'));
      expect(_onCard('Movement', 'Not enough yet'), findsOneWidget);
      await tester.tap(_card('Movement'));
      await rendered.settle();
      await tester.tap(find.text('Do the movement check'));
      await rendered.settle();

      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.widgetWithText(TextField, 'Left leg'), '25');
      await tester.enterText(find.widgetWithText(TextField, 'Right leg'), '24');
      for (final choice in [
        'Easy',
        'Easy',
        'Easy',
      ].indexed.map((entry) => find.text(entry.$2).at(entry.$1))) {
        await tester.ensureVisible(choice);
        await tester.tap(choice);
        await tester.pump();
      }
      await tester.ensureVisible(save);
      await tester.tap(save);
      await rendered.settle();

      expect(find.byType(TextField), findsNothing);
      expect(find.text('Better'), findsWidgets);
      expect(find.text('10 s → 25 s'), findsOneWidget);
    });
  });
}

class _CheckInsInMemory() extends Fake implements BodyCheckInsRepository {
  final List<BodyCheckIn> stored = [];
  final _changes = StreamController<List<BodyCheckIn>>.broadcast();

  @override
  Stream<List<BodyCheckIn>> watchAll() async* {
    yield [...stored];
    yield* _changes.stream;
  }

  @override
  Future<void> save(BodyCheckIn checkIn) async {
    stored.insert(0, checkIn);
    _changes.add([...stored]);
  }

  Future<void> close() => _changes.close();
}

class _SelfChecksInMemory(final List<MovementSelfCheck> _stored)
    implements MovementSelfChecksRepository {
  final _changes = StreamController<List<MovementSelfCheck>>.broadcast();

  @override
  Stream<List<MovementSelfCheck>> watchAll() async* {
    yield [..._stored];
    yield* _changes.stream;
  }

  @override
  Future<void> save(MovementSelfCheck selfCheck) async {
    _stored.insert(0, selfCheck);
    _changes.add([..._stored]);
  }

  Future<void> close() => _changes.close();
}
