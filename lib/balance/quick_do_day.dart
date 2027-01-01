import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/models/quick_do_mark.dart';

/// One of the day's three quick-dos.
class const PlannedQuickDo({
  /// 0 to 2, in the order of the day.
  required final int slot,

  /// Local time it is sent.
  required final DateTime at,
  required final QuickDo move,

  /// The rotation's move and why it gave way; both null when it did not.
  final QuickDo? insteadOf,
  final String? reason,
  final DateTime? doneAt,
}) {
  String get id =>
      '${at.year}-${at.month.toString().padLeft(2, '0')}-'
      '${at.day.toString().padLeft(2, '0')}-$slot';

  bool get isDone => doneAt != null;
}

/// The quick-dos of one day. Today's screen and the phone's notifications both
/// read this, so they cannot disagree.
class QuickDoDay({
  required final DateTime day,

  /// Any order; only those of [day] count.
  final List<QuickDoSwapRound> swapRounds = const [],
  final List<QuickDoMark> marks = const [],
}) {
  static const timesOfDay = [(10, 30), (14, 0), (17, 30)];

  late final List<PlannedQuickDo> quickDos = [
    for (final (slot, (hour, minute)) in timesOfDay.indexed)
      _planned(slot, DateTime(day.year, day.month, day.day, hour, minute)),
  ];

  /// The one to do now: the last sent and not done, else the next to come.
  PlannedQuickDo? toDoAt(DateTime now) {
    final notDone = quickDos.where((quickDo) => !quickDo.isDone);
    return notDone.lastWhereOrNull((quickDo) => !quickDo.at.isAfter(now)) ??
        notDone.firstOrNull;
  }

  int get doneCount => quickDos.where((quickDo) => quickDo.isDone).length;

  PlannedQuickDo _planned(int slot, DateTime at) {
    final usual = _rotationMove(slot);
    final unmarked = PlannedQuickDo(slot: slot, at: at, move: usual);
    final mark = marks.firstWhereOrNull((mark) => mark.id == unmarked.id);
    // The latest round decided before the slot's time decides it, so a later
    // one leaves earlier slots as they were sent.
    final swap = swapRounds
        .where(
          (round) =>
              round.decidedAt.startOfDay == day.startOfDay &&
              round.decidedAt.isBefore(at),
        )
        .sortedBy((round) => round.decidedAt)
        .lastOrNull
        ?.swaps
        .firstWhereOrNull((swap) => swap.slot == slot);
    final move = mark?.move ?? swap?.move ?? usual;
    final isSwapped = swap != null && swap.move == move && move != usual;
    return PlannedQuickDo(
      slot: slot,
      at: at,
      move: move,
      insteadOf: isSwapped ? usual : null,
      reason: isSwapped ? swap.reason : null,
      doneAt: mark?.doneAt,
    );
  }

  /// Counts on from a fixed day, so the rotation never restarts.
  QuickDo _rotationMove(int slot) {
    final dayNumber = DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(2026)).inDays;
    return QuickDo.rotation[(dayNumber * timesOfDay.length + slot) %
        QuickDo.rotation.length];
  }
}
