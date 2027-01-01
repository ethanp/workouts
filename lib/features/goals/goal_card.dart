import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/goals/goals_actions_sheet.dart';
import 'package:workouts/features/goals/goal_category_style.dart';
import 'package:workouts/features/goals/goal_form_sheet.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/models/fitness_goal.dart';

class const GoalCard({
  required final FitnessGoal goal,
  required final List<FitnessGoal> allGoals,
  final bool isArchived = false,
  final bool showCategoryPill = true,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryStyle = GoalCategoryStyle(goal.category);

    return Padding(
      padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
      child: GestureDetector(
        onTap: () => _showActions(context, ref),
        child: Dismissible(
          key: ValueKey(goal.id),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => _confirmDelete(context),
          onDismissed: (_) =>
              ref.read(goalsControllerProvider.notifier).deleteGoal(goal.id),
          background: _deleteBackground(),
          child: Container(
            padding: const EdgeInsets.all(ELayout.spaceMd),
            decoration: BoxDecoration(
              color: EColors.backgroundLift,
              borderRadius: BorderRadius.circular(ELayout.radiusMd),
              border: Border.all(
                color: isArchived
                    ? EColors.border.withValues(alpha: 0.5)
                    : EColors.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _cardContent(categoryStyle)),
                const Icon(
                  Icons.chevron_right,
                  size: 14,
                  color: EColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context) => context.confirm(
    title: 'Delete Goal?',
    message: '"${goal.title}" will be permanently deleted.',
    actionLabel: 'Delete',
    isDestructive: true,
  );

  Widget _deleteBackground() => Container(
    decoration: BoxDecoration(
      color: EColors.danger,
      borderRadius: BorderRadius.circular(ELayout.radiusMd),
    ),
    alignment: Alignment.centerRight,
    padding: const EdgeInsets.only(right: ELayout.spaceLg),
    child: const Icon(Icons.delete, color: Colors.white, size: 22),
  );

  Widget _cardContent(GoalCategoryStyle categoryStyle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          goal.title,
          style: EText.body.medium.copyWith(
            fontWeight: FontWeight.w600,
            color: isArchived ? EColors.textTertiary : EColors.textSecondary,
          ),
        ),
        if (_showsStatusRow) ...[
          ELayout.vSpace.xs,
          _statusRow(categoryStyle, showPill: showCategoryPill),
        ],
        if (goal.description.isNotEmpty) ...[
          ELayout.vSpace.xs,
          _descriptionText(),
        ],
      ],
    );
  }

  bool get _showsStatusRow {
    return showCategoryPill || !goal.isActive;
  }

  Widget _statusRow(GoalCategoryStyle categoryStyle, {required bool showPill}) {
    return Row(
      children: [
        if (showPill)
          _CategoryPill(
            label: categoryStyle.label,
            color: categoryStyle.color,
            isArchived: isArchived,
          ),
        if (goal.isAchieved) ..._achievedBadge(),
        if (goal.isPaused) ..._pausedBadge(),
      ],
    );
  }

  List<Widget> _achievedBadge() => [
    ELayout.hSpace.sm,
    const Icon(Icons.verified, size: 13, color: EColors.success),
    const SizedBox(width: 3),
    Text('Achieved', style: EText.label.small.copyWith(color: EColors.success)),
  ];

  List<Widget> _pausedBadge() => [
    ELayout.hSpace.sm,
    const Icon(Icons.pause_circle_outline, size: 13, color: EColors.textMuted),
    const SizedBox(width: 3),
    Text(
      'Archived',
      style: EText.label.small.copyWith(color: EColors.textMuted),
    ),
  ];

  Widget _descriptionText() => Text(
    goal.description,
    style: EText.caption.copyWith(color: EColors.textMuted),
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  );

  void _showActions(BuildContext context, WidgetRef ref) {
    final goalsNotifier = ref.read(goalsControllerProvider.notifier);
    GoalsActionsSheet.show(
      context,
      fullText: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ELayout.spaceSm,
        children: [
          Text(goal.title, style: EText.sectionTitle),
          _statusRow(GoalCategoryStyle(goal.category), showPill: true),
          if (goal.description.isNotEmpty)
            Text(goal.description, style: EText.body.medium),
        ],
      ),
      actions: [
        GoalsSheetAction(
          label: 'Edit',
          icon: Icons.edit_outlined,
          onSelected: () => _showEditSheet(context, ref),
        ),
        if (goal.isActive) ...[
          GoalsSheetAction(
            label: 'Mark as Achieved',
            icon: Icons.verified_outlined,
            onSelected: () =>
                goalsNotifier.setGoalStatus(goal.id, GoalStatus.achieved),
          ),
          GoalsSheetAction(
            label: 'Archive',
            icon: Icons.archive_outlined,
            onSelected: () =>
                goalsNotifier.setGoalStatus(goal.id, GoalStatus.paused),
          ),
        ] else
          GoalsSheetAction(
            label: 'Reactivate',
            icon: Icons.unarchive_outlined,
            onSelected: () =>
                goalsNotifier.setGoalStatus(goal.id, GoalStatus.active),
          ),
        GoalsSheetAction(
          label: 'Delete',
          icon: Icons.delete_outline,
          isDestructive: true,
          onSelected: () => goalsNotifier.deleteGoal(goal.id),
        ),
      ],
    );
  }

  void _showEditSheet(BuildContext context, WidgetRef ref) {
    final goalsNotifier = ref.read(goalsControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => GoalFormSheet(
        initialGoal: goal,
        onSave: (title, category, description, priority) async {
          await goalsNotifier.updateGoal(
            goal.copyWith(
              title: title,
              category: category,
              description: description,
              priority: priority,
              updatedAt: clock.now(),
            ),
          );
        },
      ),
    );
  }
}

class const _CategoryPill({
  required final String label,
  required final Color color,
  final bool isArchived = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final effectiveColor = isArchived ? color.withValues(alpha: 0.4) : color;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceSm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: EText.label.small.copyWith(
          color: effectiveColor,
          fontWeight: EText.emphasisWeight,
        ),
      ),
    );
  }
}
