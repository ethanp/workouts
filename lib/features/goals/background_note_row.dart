import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/goals/goals_actions_sheet.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/goals/note_form_sheet.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/theme/note_category_palette.dart';

class const BackgroundNoteRow({
  required final BackgroundNote note,
  required final List<FitnessGoal> allGoals,
  final bool isArchived = false,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final linkedGoal = note.goalId != null
        ? allGoals.where((goal) => goal.id == note.goalId).firstOrNull
        : null;
    final categoryColor = note.category.color;

    return Padding(
      padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
      child: GestureDetector(
        onTap: () => _showActions(context, ref, linkedGoal),
        child: Dismissible(
          key: ValueKey(note.id),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => _confirmDelete(context),
          onDismissed: (_) => ref
              .read(backgroundNotesControllerProvider.notifier)
              .deleteNote(note.id),
          background: _deleteBackground(),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: ELayout.spaceMd,
              vertical: ELayout.spaceSm,
            ),
            decoration: BoxDecoration(
              color: EColors.backgroundLift,
              borderRadius: BorderRadius.circular(ELayout.radiusSm),
              border: Border.all(
                color: isArchived
                    ? EColors.border.withValues(alpha: 0.4)
                    : EColors.border,
              ),
            ),
            child: Row(
              children: [
                Text(note.category.icon, style: EText.body.large.copyWith()),
                ELayout.hSpace.md,
                Expanded(child: _noteContent(linkedGoal, categoryColor)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context) => context.confirm(
    title: 'Delete Note?',
    message: 'This background note will be permanently deleted.',
    actionLabel: 'Delete',
    isDestructive: true,
  );

  Widget _deleteBackground() => Container(
    decoration: BoxDecoration(
      color: EColors.danger,
      borderRadius: BorderRadius.circular(ELayout.radiusSm),
    ),
    alignment: Alignment.centerRight,
    padding: const EdgeInsets.only(right: ELayout.spaceLg),
    child: const Icon(Icons.delete, color: Colors.white, size: 22),
  );

  Widget _noteContent(FitnessGoal? linkedGoal, Color categoryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _contentText(),
        const SizedBox(height: 3),
        _noteMeta(linkedGoal, categoryColor),
      ],
    );
  }

  Widget _contentText() => Text(
    note.content,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: EText.body.small.copyWith(
      color: isArchived ? EColors.textTertiary : EColors.textSecondary,
    ),
  );

  Widget _noteMeta(FitnessGoal? linkedGoal, Color categoryColor) {
    return Row(
      children: [
        _categoryTag(categoryColor),
        if (linkedGoal != null) ..._linkedGoalIndicator(linkedGoal),
      ],
    );
  }

  Widget _categoryTag(Color categoryColor) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceXs + 2,
        vertical: 1,
      ),
      decoration: BoxDecoration(
        color: categoryColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        note.category.displayName,
        style: EText.body.tiny.copyWith(
          color: categoryColor,
          fontWeight: EText.emphasisWeight,
        ),
      ),
    );
  }

  List<Widget> _linkedGoalIndicator(FitnessGoal linkedGoal) => [
    ELayout.hSpace.sm,
    const Icon(Icons.link, size: 11, color: EColors.textMuted),
    const SizedBox(width: 2),
    Flexible(
      child: Text(
        linkedGoal.title,
        style: EText.label.small.copyWith(color: EColors.textMuted),
        overflow: TextOverflow.ellipsis,
      ),
    ),
  ];

  void _showActions(
    BuildContext context,
    WidgetRef ref,
    FitnessGoal? linkedGoal,
  ) {
    final notesNotifier = ref.read(backgroundNotesControllerProvider.notifier);
    GoalsActionsSheet.show(
      context,
      fullText: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ELayout.spaceSm,
        children: [
          _noteMeta(linkedGoal, note.category.color),
          Text(note.content, style: EText.body.medium),
        ],
      ),
      actions: [
        GoalsSheetAction(
          label: 'Edit',
          icon: Icons.edit_outlined,
          onSelected: () => _showEditSheet(context, ref),
        ),
        if (note.isActive)
          GoalsSheetAction(
            label: 'Archive',
            icon: Icons.archive_outlined,
            onSelected: () => notesNotifier.archiveNote(note.id),
          )
        else
          GoalsSheetAction(
            label: 'Reactivate',
            icon: Icons.unarchive_outlined,
            onSelected: () => notesNotifier.activateNote(note.id),
          ),
        GoalsSheetAction(
          label: 'Delete',
          icon: Icons.delete_outline,
          isDestructive: true,
          onSelected: () => notesNotifier.deleteNote(note.id),
        ),
      ],
    );
  }

  void _showEditSheet(BuildContext context, WidgetRef ref) {
    final notesNotifier = ref.read(backgroundNotesControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => NoteFormSheet(
        availableGoals: allGoals,
        initialNote: note,
        onSave: (content, category, goalId) {
          notesNotifier.updateNote(
            note.copyWith(content: content, category: category, goalId: goalId),
          );
          Navigator.of(context).pop();
        },
      ),
    );
  }
}
