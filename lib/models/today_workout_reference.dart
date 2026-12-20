import 'package:ethan_utils/ethan_utils.dart';

/// Which existing template is today's workout: the single synced
/// `todays_workout` row. It is only today's once [dayKey] is today's date.
class const TodayWorkoutReference({
  required final String dayKey,
  required final String templateId,
}) {
  static const rowId = 'today';

  factory forToday(String templateId) => TodayWorkoutReference(
    dayKey: DateTime.now().dayKey,
    templateId: templateId,
  );

  factory fromRow(Map<String, Object?> row) => TodayWorkoutReference(
    dayKey: row['day']! as String,
    templateId: row['template_id']! as String,
  );

  bool get isForToday => dayKey == DateTime.now().dayKey;
}
