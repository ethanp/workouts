import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/models/quick_do_mark.dart';

/// The iPhone's Lock Screen quick-dos. `QuickDoNotifications.swift` sends them
/// and takes Done and Another without a Flutter engine, holding each Done
/// until the app saves it.
class const QuickDoNotifications() {
  static const _channel = MethodChannel('com.workouts/quick_dos');

  /// iOS keeps 64 pending notifications per app, so two weeks stays under it.
  static const _daysAhead = 14;

  Future<QuickDoNotificationStatus> status() async =>
      QuickDoNotificationStatus.fromChannel(
        (await _channel.invokeMapMethod<String, Object?>('status'))!,
      );

  Future<void> setEnabled(bool enabled) =>
      _channel.invokeMethod<void>('setEnabled', enabled);

  Future<List<QuickDoMark>> doneAnswers() async {
    final answers =
        await _channel.invokeListMethod<Map<Object?, Object?>>('doneAnswers') ??
        const [];
    return [
      for (final answer in answers)
        ?QuickDoMark.tryFromRow(answer.cast<String, Object?>()),
    ];
  }

  Future<void> forgetDoneAnswers(List<QuickDoMark> saved) => _channel
      .invokeMethod<void>('forgetDoneAnswers', [
        for (final mark in saved) mark.id,
      ]);

  /// Replaces every pending quick-do with the ones still to come and not done.
  Future<void> schedule({
    required DateTime now,
    required List<BodyCheckIn> checkIns,
    required List<QuickDoMark> marks,
  }) => _channel.invokeMethod<void>(
    'schedule',
    payload(now: now, checkIns: checkIns, marks: marks),
  );

  static Map<String, Object?> payload({
    required DateTime now,
    required List<BodyCheckIn> checkIns,
    required List<QuickDoMark> marks,
  }) {
    final days = [
      for (var daysFromToday = 0; daysFromToday < _daysAhead; daysFromToday++)
        QuickDoDay(
          day: now.startOfDay.shiftedByDays(daysFromToday),
          checkIns: checkIns,
          marks: marks,
        ),
    ];
    return {
      'reminders': [
        for (final day in days)
          for (final quickDo in day.quickDos)
            if (!quickDo.isDone && quickDo.at.isAfter(now))
              {
                'id': quickDo.id,
                'year': quickDo.at.year,
                'month': quickDo.at.month,
                'day': quickDo.at.day,
                'hour': quickDo.at.hour,
                'minute': quickDo.at.minute,
                ..._move(quickDo.move),
                'subtitle':
                    quickDo.reason ??
                    '1 minute for your ${quickDo.move.purpose.toLowerCase()}',
                'doneThatDay': day.doneCount,
              },
      ],
      // What Another steps through.
      'moves': [
        for (final move in QuickDo.rotation)
          {
            ..._move(move),
            'subtitle': '1 minute for your ${move.purpose.toLowerCase()}',
          },
      ],
    };
  }

  static Map<String, Object?> _move(QuickDo move) => {
    'move': move.name,
    'title': move.title,
    'how': move.how,
  };
}

class const QuickDoNotificationStatus({
  required final bool enabled,
  required final bool notificationsDenied,
}) {
  factory fromChannel(Map<String, Object?> status) => QuickDoNotificationStatus(
    enabled: status['enabled']! as bool,
    notificationsDenied: status['notificationsDenied']! as bool,
  );
}

final quickDoNotificationsProvider = Provider<QuickDoNotifications>(
  (ref) => const QuickDoNotifications(),
);
