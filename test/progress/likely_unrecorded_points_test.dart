import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/history/days_missing_heart_rate.dart';
import 'package:workouts/models/cardio_type.dart';

import '../support/made_up_people.dart';

void main() {
  DateTime dayBack(int daysAgo) =>
      MadeUpPerson.daysBeforeNow(daysAgo, hour: 7).startOfDay;

  test('an unrecorded workout is estimated from recorded ones of its kind', () {
    final points = [
      MadeUpPerson.cardio(daysAgo: 9, zoneTwoMinutes: 30),
      MadeUpPerson.cardio(
        daysAgo: 8,
        zoneTwoMinutes: null,
        type: CardioType.indoorCycle,
      ),
      // A kind never recorded borrows from all recorded workouts.
      MadeUpPerson.cardio(
        daysAgo: 7,
        zoneTwoMinutes: null,
        type: CardioType.rowing,
      ),
    ].likelyUnrecordedPointsByDay;

    expect(points, {dayBack(8): 45, dayBack(7): 45});
  });

  test('with nothing recorded a minute counts as Zone 2', () {
    expect(
      [
        MadeUpPerson.cardio(daysAgo: 3, zoneTwoMinutes: null),
      ].likelyUnrecordedPointsByDay,
      {dayBack(3): 45},
    );
  });
}
