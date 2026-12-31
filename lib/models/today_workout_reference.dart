import 'package:clock/clock.dart';
import 'package:ethan_utils/ethan_utils.dart';

/// Which template is today's workout, and why: the single synced
/// `todays_workout` row. It is only today's once [dayKey] is today's date.
class const TodayWorkoutReference({
  required final String dayKey,
  required final String templateId,

  /// The person's words; empty on a choice made before requests existed.
  required final String request,

  /// The one sentence shown with the session; may be empty.
  required final String reason,
}) {
  static const rowId = 'today';

  factory forToday(
    String templateId, {
    required String request,
    required String reason,
  }) => TodayWorkoutReference(
    dayKey: clock.now().dayKey,
    templateId: templateId,
    request: request,
    reason: reason,
  );

  factory fromRow(Map<String, Object?> row) => TodayWorkoutReference(
    dayKey: row['day']! as String,
    templateId: row['template_id']! as String,
    request: row['request'] as String? ?? '',
    reason: row['reason'] as String? ?? '',
  );

  bool get isForToday => dayKey == clock.now().dayKey;
}
