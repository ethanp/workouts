import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/models/quick_do_mark.dart';
import 'package:workouts/services/llm/llm_quick_do_swap_prompt.dart';
import 'package:workouts/services/quick_do_notifications.dart';

void main() {
  final DateTime day = DateTime(2026, 3, 10);
  final usual = QuickDoDay(day: day).quickDos;

  QuickDoSwapRound round(
    DateTime decidedAt, {
    List<QuickDoSwap> swaps = const [],
  }) => QuickDoSwapRound(
    decidedAt: decidedAt,
    symptomsAnswered: '',
    swaps: swaps,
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

  test('a swap round changes only the slots still to come that day', () {
    final planned = QuickDoDay(
      day: day,
      swapRounds: [
        round(DateTime(2026, 3, 10, 11), swaps: [neckAt1030, neckAt2]),
      ],
    );

    expect(moves(planned), [
      usual[0].move,
      QuickDo.neckSideStretch,
      usual[2].move,
    ]);
    expect(planned.quickDos[1].insteadOf, usual[1].move);
  });

  test('yesterday’s swaps change nothing today', () {
    final planned = QuickDoDay(
      day: day,
      swapRounds: [
        round(DateTime(2026, 3, 9, 8), swaps: [neckAt2]),
      ],
    );

    expect(moves(planned), moves(QuickDoDay(day: day)));
  });

  test(
    'a later round without swaps leaves the slot already sent as it was',
    () {
      final planned = QuickDoDay(
        day: day,
        swapRounds: [
          round(DateTime(2026, 3, 10, 12)),
          round(DateTime(2026, 3, 10, 8), swaps: [neckAt1030, neckAt2]),
        ],
      );

      expect(moves(planned), [
        QuickDo.neckSideStretch,
        usual[1].move,
        usual[2].move,
      ]);
    },
  );

  test('a done slot keeps the move that was done', () {
    final planned = QuickDoDay(
      day: day,
      swapRounds: [
        round(DateTime(2026, 3, 10, 8), swaps: [neckAt2]),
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
      swapRounds: const [],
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
    final swaps =
        LlmQuickDoSwapPrompt(
          symptomLines: const ['- neck: 4/10 today'],
          quickDosToCome: [usual[1]],
        ).readReply(
          '{"quick_do_swaps":['
          '{"slot":1,"move":"chinTucks","reason":"For your neck"},'
          '{"slot":0,"move":"chinTucks","reason":"For your neck"},'
          '{"slot":1,"move":"backflip","reason":"For your neck"}]}',
        );

    expect(swaps.map((swap) => swap.slot), [1]);
  });
}
