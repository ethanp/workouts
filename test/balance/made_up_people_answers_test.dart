import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_mix.dart';
import 'package:workouts/models/training_kind.dart';

import '../support/made_up_people.dart';

void main() {
  test('A and B attend alike but differ in Strength and Comfort', () {
    final a = MadeUpPerson.a();
    final b = MadeUpPerson.b();
    expect(a.sessions, hasLength(16));
    expect(b.sessions, hasLength(16));
    for (final person in [a, b]) {
      expect(person.history.stamina.weeklyMinutesInLastFourWeeks, 90);
      expect(person.history.stamina.weeklyMinutesInFourWeeksBefore, 90);
      expect(person.history.stamina.verdict, AnswerVerdict.steady);
    }

    expect(a.history.strength.verdict, AnswerVerdict.better);
    expect(b.history.strength.verdict, AnswerVerdict.steady);
    expect(
      a.history.strength.sentence,
      'Back Squat is up: 135 lb x 5, from 115 lb x 5.',
    );
    expect(a.history.comfort.verdict, AnswerVerdict.better);
    expect(b.history.comfort.verdict, AnswerVerdict.steady);
    expect(a.history.movement.verdict, AnswerVerdict.better);
    expect(b.history.movement.verdict, AnswerVerdict.steady);
  });

  test('ankle complaints are grouped by spot and the goal is tracked', () {
    final history = MadeUpPerson.a().history;

    final spot = history.comfort.ankleSpots.single;
    expect(spot.label, 'Left ankle, outer');
    expect(spot.countInFourWeeksBefore, greaterThan(spot.countInLastFourWeeks));
    expect(history.hasSoreAnkle, isFalse);

    final goal = history.strength.goalProgress.single;
    expect(goal.moveName, 'Back Squat');
    expect(goal.share, closeTo(135 / 225, 0.001));
    expect(goal.reached, isFalse);
  });

  test('C restarts lighter with nothing that reads as failure', () {
    final history = MadeUpPerson.c().history;

    final returning = history.returnAfterGap!;
    expect(returning.weeksAway, 10);
    final suggestion = history.liftSuggestion(
      MadeUpPerson.backSquat(pounds: 135),
    )!;
    expect(suggestion.suggestedWeight!.pounds, closeTo(110, 0.01));
    expect(suggestion.label, '135 lb x 5, three sets. Start back at 110.');

    final copy = [
      returning.sentence,
      suggestion.label,
      suggestion.why,
      for (final answer in history.answers) answer.sentence,
      history.mix.mostDueFirst.first.kind.dueSentence,
    ].join(' ').toLowerCase();
    for (final word in [
      'fail', 'miss', 'lost', 'streak', 'behind', 'skip', 'worse', 'should', //
    ]) {
      expect(copy, isNot(contains(word)));
    }
    expect(history.strength.verdict, AnswerVerdict.notEnoughYet);
    expect(history.stamina.verdict, AnswerVerdict.notEnoughYet);
  });

  test('D is due a home kind', () {
    final history = MadeUpPerson.d().history;

    expect(history.mix.mostDue(), TrainingKind.kettlebellFunctional);
    expect(history.mix.of(TrainingKind.gymStrength).daysSince, 1);
    expect(
      history.mix.mostDue()!.dueSentence,
      'Your core and balance are due some kettlebell work',
    );
    expect(history.returnAfterGap, isNull);
  });
}
