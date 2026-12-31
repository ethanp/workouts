import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/models/quick_do_mark.dart';
import 'package:workouts/services/llm/llm_body_check_in_prompt.dart';
import 'package:workouts/services/quick_do_notifications.dart';

void main() {
  final DateTime day = DateTime(2026, 3, 10);
  final usual = QuickDoDay(day: day).quickDos;

  BodyCheckIn checkIn(
    DateTime recordedAt, {
    List<QuickDoSwap> swaps = const [],
  }) => BodyCheckIn(
    id: recordedAt.toIso8601String(),
    recordedAt: recordedAt,
    complaints: const [],
    quickDoSwaps: swaps,
  );

  const neckAt2 = QuickDoSwap(
    slot: 1,
    move: QuickDo.neckSideStretch,
    reason: 'For your neck',
  );
  const neckAt1030 = QuickDoSwap(
    slot: 0,
    move: QuickDo.neckSideStretch,
    reason: 'For your neck',
  );

  List<QuickDo> moves(QuickDoDay planned) => [
    for (final quickDo in planned.quickDos) quickDo.move,
  ];

  test('a check-in changes only the slots still to come that day', () {
    final planned = QuickDoDay(
      day: day,
      checkIns: [
        checkIn(DateTime(2026, 3, 10, 11), swaps: [neckAt1030, neckAt2]),
      ],
    );

    expect(moves(planned), [
      usual[0].move,
      QuickDo.neckSideStretch,
      usual[2].move,
    ]);
    expect(planned.quickDos[1].insteadOf, usual[1].move);
  });

  test('yesterday’s check-in changes nothing today', () {
    final planned = QuickDoDay(
      day: day,
      checkIns: [
        checkIn(DateTime(2026, 3, 9, 8), swaps: [neckAt2]),
      ],
    );

    expect(moves(planned), moves(QuickDoDay(day: day)));
  });

  test('a later all-good leaves the slot already sent as it was', () {
    final planned = QuickDoDay(
      day: day,
      checkIns: [
        checkIn(DateTime(2026, 3, 10, 12)),
        checkIn(DateTime(2026, 3, 10, 8), swaps: [neckAt1030, neckAt2]),
      ],
    );

    expect(moves(planned), [
      QuickDo.neckSideStretch,
      usual[1].move,
      usual[2].move,
    ]);
  });

  test('a done slot keeps the move that was done', () {
    final planned = QuickDoDay(
      day: day,
      checkIns: [
        checkIn(DateTime(2026, 3, 10, 8), swaps: [neckAt2]),
      ],
      marks: [
        QuickDoMark(
          id: usual[1].id,
          move: QuickDo.wallSlides,
          doneAt: DateTime(2026, 3, 10, 9),
        ),
      ],
    );

    expect(planned.quickDos[1].move, QuickDo.wallSlides);
    expect(planned.quickDos[1].reason, isNull);
    expect(planned.doneCount, 1);
  });

  test('the phone is sent only what is ahead and not done', () {
    final payload = QuickDoNotifications.payload(
      now: DateTime(2026, 3, 10, 11),
      checkIns: const [],
      marks: [
        QuickDoMark(
          id: usual[1].id,
          move: usual[1].move,
          doneAt: DateTime(2026, 3, 10, 11),
        ),
      ],
    );
    final reminders = payload['reminders']! as List<Map<String, Object?>>;

    expect(reminders.first['id'], usual[2].id);
    expect(reminders.first['doneThatDay'], 1);
    // Today's last slot and thirteen more days of three.
    expect(reminders, hasLength(1 + 13 * 3));
  });

  test('the one to do is the last sent and not done, else the next', () {
    final planned = QuickDoDay(day: day);

    expect(planned.toDoAt(DateTime(2026, 3, 10, 8))?.slot, 0);
    expect(planned.toDoAt(DateTime(2026, 3, 10, 15))?.slot, 1);

    final afterTheFirst = QuickDoDay(
      day: day,
      marks: [
        QuickDoMark(
          id: usual[0].id,
          move: usual[0].move,
          doneAt: DateTime(2026, 3, 10, 10, 31),
        ),
      ],
    );
    expect(afterTheFirst.toDoAt(DateTime(2026, 3, 10, 11))?.slot, 1);
  });

  test('a reply keeps only swaps for slots and moves it was offered', () {
    final reading =
        LlmBodyCheckInPrompt(
          words: 'neck',
          quickDosToCome: [usual[1]],
        ).readReply(
          '{"complaints":[{"major_component":"Neck","severity_level":14}],'
          '"quick_do_swaps":['
          '{"slot":1,"move":"chinTucks","reason":"For your neck"},'
          '{"slot":0,"move":"chinTucks","reason":"For your neck"},'
          '{"slot":1,"move":"backflip","reason":"For your neck"}]}',
        );

    expect(reading.complaints.single.severityLevel, 10);
    expect(reading.quickDoSwaps.map((swap) => swap.slot), [1]);
  });
}
