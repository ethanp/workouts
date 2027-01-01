import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/quick_dos/quick_do_swaps.dart';
import 'package:workouts/models/quick_do_mark.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';

/// Today's three quick-dos, as the phone will send them.
class const QuickDosCard(final TrainingHistory history, {super.key})
    extends ConsumerWidget {
  static const _timeWidth = 40.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<QuickDoMark>? marks = ref.watch(quickDoMarksProvider).value;
    if (marks == null) return const SizedBox.shrink();
    final today = QuickDoDay(
      day: history.now,
      swapRounds: ref.watch(quickDoSwapRoundsProvider).value ?? const [],
      marks: marks,
    );
    final PlannedQuickDo? toDo = today.toDoAt(history.now);
    return ECard(
      padding: const EdgeInsets.all(ELayout.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Quick-dos today', style: EText.caption)),
              Text('${today.doneCount} done', style: EText.caption),
            ],
          ),
          for (final quickDo in today.quickDos)
            _row(ref, quickDo, showsHow: quickDo.slot == toDo?.slot),
        ],
      ),
    );
  }

  Widget _row(WidgetRef ref, PlannedQuickDo quickDo, {required bool showsHow}) {
    final TextStyle nameStyle = quickDo.isDone
        ? EText.label.medium.copyWith(color: EColors.textMuted)
        : EText.label.medium;
    return Padding(
      padding: const EdgeInsets.only(top: ELayout.spaceSm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: ELayout.typeSize(_timeWidth),
            child: Text(_clock(quickDo.at), style: EText.body.small.muted),
          ),
          ELayout.hSpace.sm,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(quickDo.move.title, style: nameStyle),
                if (quickDo.reason case final reason?)
                  Text(
                    '$reason, in place of ${quickDo.insteadOf!.title}',
                    style: EText.body.small.copyWith(color: EColors.accentGlow),
                  )
                else
                  Text(
                    '${quickDo.move.purpose} · 1 min',
                    style: EText.body.small.muted,
                  ),
                if (showsHow)
                  Text(quickDo.move.how, style: EText.body.small.muted),
              ],
            ),
          ),
          IconButton(
            tooltip: quickDo.isDone ? 'Not done' : 'Done',
            visualDensity: VisualDensity.compact,
            onPressed: () => _toggleDone(ref, quickDo),
            icon: Icon(
              quickDo.isDone
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              color: quickDo.isDone ? EColors.success : EColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  /// "10:30", "2:00".
  String _clock(DateTime at) =>
      '${(at.hour - 1) % 12 + 1}:${at.minute.toString().padLeft(2, '0')}';

  Future<void> _toggleDone(WidgetRef ref, PlannedQuickDo quickDo) async {
    final QuickDoMarksRepository repository = ref.read(
      quickDoMarksRepositoryProvider,
    );
    try {
      if (quickDo.isDone) return await repository.delete(quickDo.id);
      await repository.save(
        QuickDoMark(id: quickDo.id, move: quickDo.move, doneAt: history.now),
      );
    } catch (error, stackTrace) {
      errorBus.add(AppError('Mark quick-do', error, stackTrace));
    }
  }
}
