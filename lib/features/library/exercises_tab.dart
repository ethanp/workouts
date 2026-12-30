import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/features/library/exercise_why.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';
import 'package:workouts/theme/exercise_modality_palette.dart';

class const ExercisesTab() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(allExercisesProvider)
        .when(
          data: (exercises) => _ExercisesBody(exercises: exercises),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text(
              'Error: $error',
              style: EText.body.medium.copyWith(color: EColors.danger),
            ),
          ),
        );
  }
}

class const _ExercisesBody({required final List<WorkoutExercise> exercises})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return EPageSliverScrollView(
      slivers: [
        _exerciseCountHeader(),
        if (exercises.isEmpty) _emptyLibrary() else _exerciseRows(exercises),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }

  Widget _exerciseCountHeader() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ELayout.spaceLg,
          ELayout.spaceMd,
          ELayout.spaceLg,
          ELayout.spaceSm,
        ),
        child: Text(
          '${exercises.length} exercises',
          style: EText.caption.copyWith(color: EColors.textMuted),
        ),
      ),
    );
  }

  Widget _emptyLibrary() {
    return SliverFillRemaining(
      child: Center(
        child: Text(
          'No exercises yet',
          style: EText.caption.copyWith(color: EColors.textMuted),
        ),
      ),
    );
  }

  Widget _exerciseRows(List<WorkoutExercise> filteredExercises) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceLg,
        vertical: ELayout.spaceSm,
      ),
      sliver: SliverList.separated(
        itemCount: filteredExercises.length,
        separatorBuilder: (_, _) => Container(
          height: 1,
          margin: const EdgeInsets.only(left: 48),
          color: EColors.border,
        ),
        itemBuilder: (context, exerciseIndex) =>
            _ExerciseRow(exercise: filteredExercises[exerciseIndex]),
      ),
    );
  }
}

class const _ExerciseRow({required final WorkoutExercise exercise})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return InkWell(onTap: () => _showWhy(context), child: _rowContent());
  }

  Widget _rowContent() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceMd),
      color: Colors.transparent,
      child: Row(
        children: [
          _ModalityIcon(modality: exercise.modality),
          ELayout.hSpace.md,
          Expanded(child: _exerciseDetails()),
        ],
      ),
    );
  }

  Widget _exerciseDetails() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          exercise.name,
          style: EText.body.medium.copyWith(color: EColors.textPrimary),
        ),
        const SizedBox(height: 2),
        _exerciseMeta(),
      ],
    );
  }

  Widget _exerciseMeta() {
    return Wrap(
      spacing: ELayout.spaceSm,
      runSpacing: ELayout.spaceXs,
      children: [
        _ModalityPill(modality: exercise.modality),
        _SetMetricsPill(label: exercise.setMetrics.label),
        _MuscleGroupPicker(exercise: exercise),
        _SidednessPicker(exercise: exercise),
      ],
    );
  }

  void _showWhy(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: EColors.backgroundLift,
    builder: (_) => ExerciseWhySheet(exercise: exercise),
  );
}

/// Shows the stored muscle group and lets it be corrected in place. It decides
/// which exercises the replace screen offers first.
class const _MuscleGroupPicker({required final WorkoutExercise exercise})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MuscleGroup? muscleGroup = exercise.muscleGroup;
    return PopupMenuButton<MuscleGroup>(
      tooltip: 'Muscle group',
      initialValue: muscleGroup,
      padding: EdgeInsets.zero,
      onSelected: (selected) => _save(ref, selected),
      itemBuilder: (_) => [
        for (final group in MuscleGroup.values)
          PopupMenuItem(value: group, height: 36, child: Text(group.label)),
      ],
      child: Text(
        muscleGroup?.label ?? 'Set muscle group',
        style: EText.label.small.copyWith(
          color: muscleGroup == null ? EColors.warning : EColors.accentGlow,
        ),
      ),
    );
  }

  Future<void> _save(WidgetRef ref, MuscleGroup muscleGroup) async {
    final powerSync = await ref.read(powerSyncDatabaseProvider.future);
    await LibraryExerciseStore(powerSync)
        .upsert(exercise.copyWith(muscleGroup: muscleGroup));
  }
}

/// Shows how the sides are worked and lets it be corrected in place.
class const _SidednessPicker({required final WorkoutExercise exercise})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<Sidedness>(
      tooltip: 'Sides',
      initialValue: exercise.sidedness,
      padding: EdgeInsets.zero,
      onSelected: (selected) => _save(ref, selected),
      itemBuilder: (_) => [
        for (final sidedness in Sidedness.values)
          PopupMenuItem(
            value: sidedness,
            height: 36,
            child: Text(sidedness.label),
          ),
      ],
      child: Text(
        exercise.sidedness.label,
        style: EText.label.small.copyWith(
          color: exercise.sidedness == Sidedness.together
              ? EColors.textTertiary
              : EColors.accentGlow,
        ),
      ),
    );
  }

  Future<void> _save(WidgetRef ref, Sidedness sidedness) async {
    final powerSync = await ref.read(powerSyncDatabaseProvider.future);
    await LibraryExerciseStore(powerSync)
        .upsert(exercise.copyWith(sidedness: sidedness));
  }
}

class const _SetMetricsPill({required final String label})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: EColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: EText.body.tiny.copyWith(
          color: EColors.accent,
          fontWeight: EText.emphasisWeight,
        ),
      ),
    );
  }
}

class const _ModalityIcon({required final ExerciseModality modality})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: modality.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
      ),
      child: Icon(_icon, size: 16, color: modality.color),
    );
  }

  IconData get _icon => switch (modality) {
    ExerciseModality.reps => Icons.repeat,
    ExerciseModality.timed => Icons.timer,
    ExerciseModality.hold => Icons.pause_circle_outline,
    ExerciseModality.mobility => Icons.sync,
    ExerciseModality.breath => Icons.air,
  };
}

class const _ModalityPill({required final ExerciseModality modality})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: EColors.surfaceRaised,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        modality.name,
        style: EText.body.tiny.copyWith(
          color: EColors.textTertiary,
          fontWeight: EText.emphasisWeight,
        ),
      ),
    );
  }
}
